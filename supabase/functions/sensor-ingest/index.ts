// SEC-06 — Batch-Scoped Trusted Sensor Ingestion Edge Function
//
// ESP32 → this Edge Function → `ingest_sensor_reading` RPC → reading row.
//
// Security model (candidate, not deployed):
//   * Per-device bearer token. The caller sends `X-Device-Token`; this function
//     hashes it with SHA-256 and the database compares the hash with
//     `trusted_devices.hardware_key_hash`. The global HARDWARE_INGEST_KEY is no
//     longer accepted as device identity.
//   * The device must be enabled and linked to the supplied batch through
//     `device_batch_links` (not revoked). The linked batch must still be
//     `Active`; completed/archived batches are rejected inside the same
//     transaction as the nonce and reading writes.
//   * The service_role key is server-side only (Deno secret), never embedded in
//     firmware or transmitted by the ESP32.
//   * Payload is validated here, then the RPC performs device authentication,
//     batch-link authorization, nonce insertion and reading insertion in one
//     database transaction.
//   * Nonce replay is rejected by the durable `ingest_nonces` primary key.
//   * Errors are sanitized: no stack traces, no raw bodies, no credentials.
//
// Device-attribution: device_id comes from the signed X-Device-Id header.
// batch_id comes from the validated payload body and is checked against
// device_batch_links before any INSERT.
//
// Invocation: the ESP32 reaches this function with
//   Authorization: Bearer <SUPABASE_ANON_KEY>     (platform transport only)
//   X-Device-Token: <per-device bearer token>     (application authentication)
//   X-Device-Id: <deviceId>
//   X-Request-Nonce: <hex 8..64>
//   X-Request-Timestamp: <YYYY-MM-DDTHH:mm:ss.sssZ>
// No ordinary user JWT is required. The anon key is used only to reach the
// function; it confers no database INSERT privilege.
//
// FIRMWARE DEPENDENCY: the device must send `X-Device-Token`. Ally's supplied
// ESP32 firmware does not yet send this header; this change makes no firmware
// edit. The raw token is sent only over TLS and is never stored.
//
// measured_at policy:
//   X-Request-Timestamp must be within ±15 min of server time (replay window).
//   measured_at must be a valid ISO-8601 UTC instant no more than 5 min in the
//   future. A maximum accepted age is deliberately NOT enforced here: the
//   server-side `latest_reading` RPC owns the 2-minute freshness classification,
//   so an older valid sample is stored with its measured_at.
//
// Retry behavior (documented; not exactly-once delivery):
//   * A retry keeps the SAME sample_id and canonical content. Only the transport
//     nonce, request timestamp and device token header are regenerated.
//   * Every retry MUST use a fresh nonce and fresh timestamp.
//   * If this function stores the reading but the HTTP response is lost, a
//     client retry with a new nonce and same sample_id returns 200 with the
//     existing row (idempotent for same canonical content; 409 CONFLICT for the
//     same sample_id with different content).
//   * The RPC makes NO exactly-once delivery claim beyond sample_id uniqueness
//     enforced by the database.
//
// NOT deployed by adding this file. Requires explicit hosted-database and
// Edge-Function deployment approval before activation, plus setting the Deno
// secrets SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY. The `ingest_sensor_reading`
// SQL function must be applied in the same approved change.
//
// Tests in index.test.ts are written for Deno and remain NOT RUN until a Deno
// runtime actually executes them.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Test seam: overridden in tests to return a mock supabase client.
// Defaults to the real createClient for production use.
let supabaseClientFactory: typeof createClient = createClient;

// Test seam. Tests cannot reassign an imported ESM binding, so expose an
// explicit setter instead of exporting the mutable variable.
export function setSupabaseClientFactory(
  factory: typeof createClient,
): void {
  supabaseClientFactory = factory;
}

const MAX_BODY_BYTES = 8192;
const REQUEST_SKEW_SECONDS = 15 * 60; // X-Request-Timestamp freshness window
const MEASURED_AT_FUTURE_SKEW_SECONDS = 5 * 60; // measured_at may be up to 5 min in the future
// NOTE: there is intentionally no MEASURED_AT_MAX_AGE_SECONDS here. The 2-minute
// freshness classification lives in the `latest_reading` SQL RPC.
const SUPPORTED_SCHEMA_VERSION = 1;
const RATE_LIMIT_WINDOW_SECONDS = 60;
const RATE_LIMIT_MAX = 60; // max accepted submissions per device per window

const DEVICE_ID_RE = /^[A-Za-z0-9_-]{1,128}$/;
const NONCE_RE = /^[0-9a-fA-F]{8,64}$/;
const DEVICE_TOKEN_RE = /^[^\s]{1,256}$/;
// batch_id is the incubator_sessions.id bigint rendered as decimal text.
const BATCH_ID_RE = /^[1-9][0-9]{0,18}$/;
const MAX_SESSION_ID = 9223372036854775807n;
const SAMPLE_ID_RE = /^[A-Za-z0-9_-]{1,128}$/;
const MAX_FIRMWARE_VERSION_LENGTH = 64;
const STATUS_RE = /^(valid|fault|unavailable)$/;
const CLOCK_STATUS_RE = /^(synced|unsynced|unknown)$/;

interface ReadingPayload {
  schema_version?: unknown;
  batch_id?: unknown;
  sample_id?: unknown;
  temperature_c?: unknown;
  humidity_percent?: unknown;
  temperature_status?: unknown;
  humidity_status?: unknown;
  measured_at?: unknown;
  clock_status?: unknown;
  firmware_version?: unknown;
}

export function isFiniteNumber(v: unknown): v is number {
  return typeof v === 'number' && Number.isFinite(v);
}

export function isIsoUtc(v: unknown): v is string {
  if (typeof v !== 'string') return false;
  const ms = Date.parse(v);
  return Number.isFinite(ms) && new Date(ms).toISOString() === v;
}

export async function sha256Hex(data: string): Promise<string> {
  const buf = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(data),
  );
  return Array.from(new Uint8Array(buf))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

// Read the request body as a stream and enforce the byte limit while reading,
// so a missing or spoofed Content-Length header cannot be used to bypass it.
export async function readBodyBounded(
  req: Request,
  maxBytes: number,
): Promise<{ text: string; truncated: boolean }> {
  const reader = req.body?.getReader();
  if (!reader) {
    // No body is an empty request, not an oversized one; let the caller return
    // 400 for the empty body instead of 413.
    return { text: '', truncated: false };
  }
  const chunks: Uint8Array[] = [];
  let total = 0;
  let truncated = false;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        truncated = true;
        try {
          await reader.cancel();
        } catch (_) {
          // Ignore: the OS may already have released the handle.
        }
        return { text: '', truncated: true };
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  return { text, truncated: false };
}

// Per-device in-memory rate limiter. Reset on cold start; NOT durable or
// shared across function instances.
const deviceTimestamps = new Map<string, number[]>(); // deviceId -> timestamps
function rateLimited(deviceId: string): boolean {
  const now = Date.now();
  const windowStart = now - RATE_LIMIT_WINDOW_SECONDS * 1000;
  let stamps = deviceTimestamps.get(deviceId);
  if (!stamps) {
    stamps = [];
    deviceTimestamps.set(deviceId, stamps);
  }
  const recent = stamps.filter((t) => t > windowStart);
  if (recent.length >= RATE_LIMIT_MAX) {
    deviceTimestamps.set(deviceId, recent);
    return true;
  }
  recent.push(now);
  deviceTimestamps.set(deviceId, recent);
  if (deviceTimestamps.size > 100) {
    const firstDeviceId = deviceTimestamps.keys().next().value;
    if (firstDeviceId !== undefined) deviceTimestamps.delete(firstDeviceId);
  }
  return false;
}

function jsonError(
  code: string,
  message: string,
  status: number,
): Response {
  return new Response(
    JSON.stringify({ api_version: 1, error: { code, message } }),
    {
      status,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
      },
    },
  );
}

function jsonAccepted(
  status: number,
  sampleId: string,
  readingId: unknown,
  alreadyStored: boolean,
): Response {
  return new Response(
    JSON.stringify({
      api_version: 1,
      accepted: true,
      already_stored: alreadyStored,
      sample_id: sampleId,
      reading_id: readingId ?? null,
    }),
    {
      status,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
      },
    },
  );
}

export async function handler(req: Request): Promise<Response> {
  // Only POST.
  if (req.method !== 'POST') {
    return jsonError('INVALID_REQUEST', 'Only POST is allowed.', 405);
  }

  // Reject non-JSON media types before any payload processing.
  const contentType = (req.headers.get('content-type') ?? '').toLowerCase();
  if (!contentType.startsWith('application/json')) {
    return jsonError(
      'UNSUPPORTED_MEDIA_TYPE',
      'Content-Type must be application/json.',
      415,
    );
  }

  // Per-device bearer authentication. The raw token is never logged or stored;
  // only its SHA-256 hash is sent to the database verifier.
  const deviceToken = req.headers.get('x-device-token') ?? '';
  if (!DEVICE_TOKEN_RE.test(deviceToken)) {
    return jsonError(
      'AUTHENTICATION_REQUIRED',
      'Invalid or missing device token.',
      401,
    );
  }

  // Read and bound the body while streaming.
  let bodyText: string;
  try {
    const result = await readBodyBounded(req, MAX_BODY_BYTES);
    if (result.truncated) {
      return jsonError('LIMIT_EXCEEDED', 'Request body too large.', 413);
    }
    bodyText = result.text;
  } catch {
    return jsonError('INVALID_REQUEST', 'Invalid request body.', 400);
  }
  if (!bodyText || bodyText.length === 0) {
    return jsonError('INVALID_REQUEST', 'Empty request body.', 400);
  }

  let body: ReadingPayload;
  try {
    body = JSON.parse(bodyText) as ReadingPayload;
    if (!body || typeof body !== 'object' || Array.isArray(body)) {
      throw new Error('not an object');
    }
  } catch {
    return jsonError('INVALID_REQUEST', 'Invalid JSON body.', 400);
  }

  // Authenticated request identity from headers. device_id is taken from
  // X-Device-Id, never trusted from the body.
  const deviceIdHeader = req.headers.get('x-device-id') ?? '';
  const nonce = req.headers.get('x-request-nonce') ?? '';
  const requestTimestamp = req.headers.get('x-request-timestamp') ?? '';

  if (!DEVICE_ID_RE.test(deviceIdHeader)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Device-Id.', 400);
  }
  if (!NONCE_RE.test(nonce)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Request-Nonce.', 400);
  }
  if (!isIsoUtc(requestTimestamp)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Request-Timestamp.', 400);
  }

  // Request-timestamp freshness (replay window).
  const requestMs = Date.parse(requestTimestamp);
  const nowMs = Date.now();
  if (Math.abs(nowMs - requestMs) > REQUEST_SKEW_SECONDS * 1000) {
    return jsonError(
      'REPLAY_DETECTED',
      'Request timestamp outside allowed window.',
      400,
    );
  }

  // Validate schema version.
  const schemaVersion = body.schema_version;
  if (
    !isFiniteNumber(schemaVersion) ||
    schemaVersion !== SUPPORTED_SCHEMA_VERSION
  ) {
    return jsonError(
      'INVALID_REQUEST',
      `Unsupported schema_version. Expected ${SUPPORTED_SCHEMA_VERSION}.`,
      400,
    );
  }

  // Validate batch_id from payload body. It must be a positive bigint because
  // it is used directly as incubator_sessions.id / device_batch_links.session_id.
  const batchId = body.batch_id;
  if (typeof batchId !== 'string' || !BATCH_ID_RE.test(batchId)) {
    return jsonError('INVALID_REQUEST', 'Invalid batch_id.', 400);
  }
  if (BigInt(batchId) > MAX_SESSION_ID) {
    return jsonError('INVALID_REQUEST', 'Invalid batch_id.', 400);
  }

  // Validate sample_id from payload body.
  const sampleId = body.sample_id;
  if (typeof sampleId !== 'string' || !SAMPLE_ID_RE.test(sampleId)) {
    return jsonError('INVALID_REQUEST', 'Invalid sample_id.', 400);
  }

  // Validate temperature and humidity.
  const temperatureC = body.temperature_c;
  const humidityPercent = body.humidity_percent;

  // A missing channel status is "reason unknown", not a confirmed fault.
  // Default to 'unavailable' (never infer 'fault' from an absent field).
  const temperatureStatus =
    typeof body.temperature_status === 'string'
      ? body.temperature_status
      : 'unavailable';
  const humidityStatus =
    typeof body.humidity_status === 'string'
      ? body.humidity_status
      : 'unavailable';

  if (!STATUS_RE.test(temperatureStatus)) {
    return jsonError('INVALID_REQUEST', 'Invalid temperature_status.', 400);
  }
  if (!STATUS_RE.test(humidityStatus)) {
    return jsonError('INVALID_REQUEST', 'Invalid humidity_status.', 400);
  }

  // Temperature: required if status is 'valid'; must be finite -20..60.
  if (temperatureStatus === 'valid') {
    if (
      !isFiniteNumber(temperatureC) ||
      temperatureC < -20 ||
      temperatureC > 60
    ) {
      return jsonError(
        'INVALID_REQUEST',
        'temperature_c must be -20..60 when status is valid.',
        400,
      );
    }
  } else if (temperatureC !== undefined && temperatureC !== null) {
    // Non-valid status with a numeric value: reject to avoid invented
    // measurements.
    return jsonError(
      'INVALID_REQUEST',
      'temperature_c must not be provided when status is not valid.',
      400,
    );
  }

  // Humidity: required if status is 'valid'; must be finite 0..100.
  if (humidityStatus === 'valid') {
    if (
      !isFiniteNumber(humidityPercent) ||
      humidityPercent < 0 ||
      humidityPercent > 100
    ) {
      return jsonError(
        'INVALID_REQUEST',
        'humidity_percent must be 0..100 when status is valid.',
        400,
      );
    }
  } else if (humidityPercent !== undefined && humidityPercent !== null) {
    return jsonError(
      'INVALID_REQUEST',
      'humidity_percent must not be provided when status is not valid.',
      400,
    );
  }

  // Validate measured_at (optional; nullable if unknown).
  let measuredAt: string | null = null;
  if (body.measured_at !== undefined && body.measured_at !== null) {
    if (!isIsoUtc(body.measured_at)) {
      return jsonError('INVALID_REQUEST', 'measured_at must be ISO-8601 UTC.', 400);
    }
    measuredAt = body.measured_at as string;
    const measuredMs = Date.parse(measuredAt);
    if (measuredMs - nowMs > MEASURED_AT_FUTURE_SKEW_SECONDS * 1000) {
      return jsonError(
        'INVALID_REQUEST',
        'measured_at is in the future.',
        400,
      );
    }
    // No maximum-age rejection: the latest_reading RPC owns freshness.
  }

  // Validate clock_status.
  const clockStatus =
    typeof body.clock_status === 'string' ? body.clock_status : 'unknown';
  if (!CLOCK_STATUS_RE.test(clockStatus)) {
    return jsonError('INVALID_REQUEST', 'Invalid clock_status.', 400);
  }

  // Validate firmware_version (optional bounded string).
  let firmwareVersion: string | null = null;
  if (body.firmware_version !== undefined && body.firmware_version !== null) {
    if (
      typeof body.firmware_version !== 'string' ||
      body.firmware_version.length > MAX_FIRMWARE_VERSION_LENGTH
    ) {
      return jsonError('INVALID_REQUEST', 'Invalid firmware_version.', 400);
    }
    firmwareVersion = body.firmware_version;
  }

  // Only a 'valid' channel carries a measurement. Null is stored otherwise so a
  // fault/unavailable report can never be mistaken for a reading.
  const temperatureValue =
    temperatureStatus === 'valid' ? (temperatureC as number) : null;
  const humidityValue =
    humidityStatus === 'valid' ? (humidityPercent as number) : null;

  // Rate limiting per authenticated device (best-effort).
  if (rateLimited(deviceIdHeader)) {
    return jsonError('RATE_LIMITED', 'Too many requests.', 429);
  }

  // The RPC is server-side only and uses the service_role connection.
  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonError(
      'SERVICE_UNAVAILABLE',
      'Ingestion backend not configured.',
      503,
    );
  }

  try {
    const supabase = supabaseClientFactory(supabaseUrl, serviceRoleKey);
    const tokenHash = await sha256Hex(deviceToken);

    const { data, error } = await supabase.rpc('ingest_sensor_reading', {
      p_device_id: deviceIdHeader,
      p_token_hash: tokenHash,
      p_batch_id: batchId,
      p_sample_id: sampleId,
      p_temperature_c: temperatureValue,
      p_humidity_percent: humidityValue,
      p_temperature_status: temperatureStatus,
      p_humidity_status: humidityStatus,
      p_measured_at: measuredAt,
      p_clock_status: clockStatus,
      p_firmware_version: firmwareVersion,
      p_nonce: nonce,
    });

    if (error) {
      const message = error.message ?? '';
      if (message.includes('AUTHENTICATION_REQUIRED')) {
        return jsonError(
          'AUTHENTICATION_REQUIRED',
          'Unknown, disabled or mis-credentialed device.',
          401,
        );
      }
      if (message.includes('FORBIDDEN')) {
        return jsonError(
          'FORBIDDEN',
          'Device is not authorized to report for this batch.',
          403,
        );
      }
      if (message.includes('SESSION_NOT_ACTIVE')) {
        return jsonError(
          'CONFLICT',
          'Batch is not active.',
          409,
        );
      }
      if (message.includes('REPLAY_DETECTED')) {
        return jsonError(
          'REPLAY_DETECTED',
          'Request nonce already used.',
          400,
        );
      }
      if (message.includes('CONFLICT')) {
        return jsonError(
          'CONFLICT',
          'Sample ID already exists with different content.',
          409,
        );
      }
      if (message.includes('INVALID_REQUEST')) {
        return jsonError('INVALID_REQUEST', 'Invalid ingestion payload.', 400);
      }
      return jsonError('COMMIT_FAILED', 'Reading could not be stored.', 500);
    }

    if (!data || typeof data !== 'object' || Array.isArray(data)) {
      return jsonError(
        'COMMIT_UNKNOWN',
        'Reading could not be confirmed.',
        503,
      );
    }

    const result = data as {
      accepted?: unknown;
      already_stored?: unknown;
      sample_id?: unknown;
      reading_id?: unknown;
    };
    if (result.accepted !== true) {
      return jsonError('COMMIT_UNKNOWN', 'Reading could not be confirmed.', 503);
    }

    return jsonAccepted(
      result.already_stored === true ? 200 : 201,
      typeof result.sample_id === 'string' ? result.sample_id : sampleId,
      result.reading_id,
      result.already_stored === true,
    );
  } catch {
    return jsonError('COMMIT_UNKNOWN', 'Reading could not be stored.', 503);
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}
