// SEC-06 — Batch-Scoped Trusted Sensor Ingestion Edge Function
//
// ESP32 → this Edge Function → service_role INSERT into public.incubation_sensor_readings.
//
// Security model:
//   * Shared-key authentication: the caller proves possession of
//     HARDWARE_INGEST_KEY (Deno secret) and binds the device_id into an
//     HMAC-SHA256 signature over the request metadata and body hash.
//     LIMITATION (open decision, C-03 §4): this is one global key, not a
//     per-device credential. trusted_devices.hardware_key_hash is reserved for
//     a future per-device verifier and is not read here. Until that exists, a
//     party holding the global key can claim any registered device_id.
//   * The service_role key is server-side only (Deno secret), never embedded in
//     firmware or transmitted by the ESP32.
//   * Payload is validated server-side before any database write.
//   * Device-to-batch authorization: device must be enabled in trusted_devices
//     and linked to the supplied batch_id via device_batch_links (not revoked).
//   * Durable nonce dedup via public.ingest_nonces table (replaces in-memory cache).
//   * Errors are sanitized: no stack traces, no raw bodies, no credentials.
//
// Device-attribution: device_id comes from the signed X-Device-Id header.
// batch_id comes from the validated payload body and is checked against
// device_batch_links before any INSERT.
//
// Invocation: the ESP32 reaches this function with
//   Authorization: Bearer <SUPABASE_ANON_KEY>     (platform transport only)
//   X-Hardware-Key: <HARDWARE_INGEST_KEY>         (application authentication)
//   X-Device-Id: <deviceId>
// No ordinary user JWT is required. The anon key is used only to reach the
// function; it confers no database INSERT privilege.
//
// Request signature format (exact, for Ally's firmware):
//
//   signingInput = lengthPrefixed(timestamp) + "|" +
//                  lengthPrefixed(nonce) + "|" +
//                  lengthPrefixed(deviceId) + "|" +
//                  lengthPrefixed(bodySha256Hex)
//
//   lengthPrefixed(s) = utf8ByteLength(s).toString() + ":" + s
//
//   Required timestamp format: ISO-8601 UTC with milliseconds and a "Z"
//   suffix, exactly as produced by JavaScript Date.prototype.toISOString():
//     YYYY-MM-DDTHH:mm:ss.sssZ
//
//   nonce:     hex, 8..64 chars, e.g. "a1b2c3d4e5f6a7b8..."
//   deviceId:  ^[A-Za-z0-9_-]+$, 1..128 chars, e.g. "esp32-001"
//   bodyHash:  lowercase hex sha256 of raw body, 64 chars
//
//   signature = lowercase hex HMAC-SHA256(HARDWARE_INGEST_KEY, signingInput)
//
// Headers:
//   X-Device-Id: <deviceId>
//   X-Request-Nonce: <nonce>
//   X-Request-Timestamp: <ISO-8601 UTC, milliseconds, "Z" suffix>
//   X-Request-Signature: <signature hex>
//   Authorization: Bearer <SUPABASE_ANON_KEY>   (platform transport only)
//   X-Hardware-Key: <HARDWARE_INGEST_KEY>       (application authentication)
//
// measured_at policy:
//   X-Request-Timestamp must be within ±15 min of server time (replay window).
//   measured_at must be a valid ISO-8601 UTC instant no more than 5 min in the
//   future. A maximum accepted age is deliberately NOT enforced here: the
//   proposed 24 h rejection rule has not been agreed, so an older valid sample
//   is stored with its measured_at. Receipt time must not make it current.
//
// Retry behavior (documented; not exactly-once delivery):
//   * A retry keeps the SAME sample_id and canonical content. Only the transport
//     nonce, request timestamp and signature are regenerated.
//   * Every retry MUST use a fresh nonce, fresh timestamp, and fresh signature.
//     Reusing a nonce is rejected as a replay.
//   * If this function records the nonce but the database insert then fails,
//     the original request is unusable: the nonce is consumed but no row was
//     inserted, and a retry with a new nonce is required.
//   * If the insert succeeds but the HTTP response is lost, a client retry
//     with a new nonce and same sample_id returns 200 with the existing row
//     (idempotent for same canonical content; 409 CONFLICT for the same
//     sample_id with different content).
//   * The function makes NO exactly-once delivery claim beyond sample_id
//     uniqueness enforced by the database.
//
// Atomicity limitation (open decision): the authorization read, nonce insert
// and reading insert are separate PostgREST calls, not one database
// transaction. A revocation committed between the link check and the insert can
// still be followed by a stored reading. C-03 §5/§6 asks for an atomic
// server-owned persistence operation; that is not implemented yet.
//
// NOT deployed by adding this file. Requires explicit hosted-database and
// Edge-Function deployment approval before activation, plus setting the Deno
// secrets HARDWARE_INGEST_KEY, SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY.
// Not tested locally: no Deno runtime/test stack is available.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Test seam: overridden in tests to return a mock supabase client.
// Defaults to the real createClient for production use.
let supabaseClientFactory: typeof createClient = createClient;

export { supabaseClientFactory };

const MAX_BODY_BYTES = 8192;
const REQUEST_SKEW_SECONDS = 15 * 60;      // X-Request-Timestamp freshness window
const MEASURED_AT_FUTURE_SKEW_SECONDS = 5 * 60;   // measured_at may be up to 5 min in the future
// NOTE: there is intentionally no MEASURED_AT_MAX_AGE_SECONDS yet. The proposed
// 24 h limit remains an open policy question; do not add a hidden rejection rule.
const SUPPORTED_SCHEMA_VERSION = 1;
const RATE_LIMIT_WINDOW_SECONDS = 60;
const RATE_LIMIT_MAX = 60; // max accepted submissions per device per window

const DEVICE_ID_RE = /^[A-Za-z0-9_-]{1,128}$/;
const NONCE_RE = /^[0-9a-fA-F]{8,64}$/;
const SIGNATURE_RE = /^[0-9a-fA-F]{64}$/;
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
  return (
    Number.isFinite(ms) &&
    new Date(ms).toISOString() === v
  );
}

// Length-then-XOR comparison. It avoids naive early-return on the first
// differing byte, but it is NOT a formally verified constant-time primitive.
export function timingReducedEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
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

export async function hmacSha256Hex(key: string, data: string): Promise<string> {
  const keyBytes = new TextEncoder().encode(key);
  const dataBytes = new TextEncoder().encode(data);
  const cryptoKey = await crypto.subtle.importKey(
    'raw',
    keyBytes,
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('HMAC', cryptoKey, dataBytes);
  return Array.from(new Uint8Array(sig))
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
    return { text: '', truncated: true };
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

// Canonical content comparison for a duplicate (device_id, sample_id) insert.
// Returns true only when the retried payload matches the stored row. Receiver
// generated fields (received_at/id) are excluded by design.
interface StoredReading {
  id: unknown;
  session_id: unknown;
  temperature_c: unknown;
  humidity_percent: unknown;
  temperature_status: unknown;
  humidity_status: unknown;
  measured_at: unknown;
  clock_status: unknown;
  firmware_version: unknown;
}

interface CanonicalReading {
  batchId: string;
  temperatureC: number | null;
  humidityPercent: number | null;
  temperatureStatus: string;
  humidityStatus: string;
  measuredAt: string | null;
  clockStatus: string;
  firmwareVersion: string | null;
}

export function nullableNumberMatches(stored: unknown, incoming: number | null): boolean {
  if (stored === null || stored === undefined) return incoming === null;
  if (incoming === null) return false;
  const asNumber = typeof stored === 'number' ? stored : Number(stored);
  return Number.isFinite(asNumber) && asNumber === incoming;
}

export function nullableInstantMatches(stored: unknown, incoming: string | null): boolean {
  if (stored === null || stored === undefined) return incoming === null;
  if (incoming === null || typeof stored !== 'string') return false;
  return Date.parse(stored) === Date.parse(incoming);
}

export function sameStoredReading(
  stored: StoredReading,
  incoming: CanonicalReading,
): boolean {
  return (
    String(stored.session_id) === incoming.batchId &&
    nullableNumberMatches(stored.temperature_c, incoming.temperatureC) &&
    nullableNumberMatches(stored.humidity_percent, incoming.humidityPercent) &&
    stored.temperature_status === incoming.temperatureStatus &&
    stored.humidity_status === incoming.humidityStatus &&
    nullableInstantMatches(stored.measured_at, incoming.measuredAt) &&
    stored.clock_status === incoming.clockStatus &&
    (stored.firmware_version ?? null) === incoming.firmwareVersion
  );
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

  // Hardware authentication: dedicated shared key, never the anon key.
  const expectedKey = Deno.env.get('HARDWARE_INGEST_KEY');
  if (!expectedKey) {
    return jsonError('SERVICE_UNAVAILABLE', 'Ingestion not configured.', 503);
  }
  const hardwareKey = req.headers.get('x-hardware-key') ?? '';
  if (!timingReducedEqual(hardwareKey, expectedKey)) {
    return jsonError('AUTHENTICATION_REQUIRED', 'Invalid hardware key.', 401);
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

  // Authenticated request identity from signed headers. device_id is taken
  // from X-Device-Id (bound into the signature), never trusted from the body.
  const deviceIdHeader = req.headers.get('x-device-id') ?? '';
  const nonce = req.headers.get('x-request-nonce') ?? '';
  const requestTimestamp = req.headers.get('x-request-timestamp') ?? '';
  const providedSignature = req.headers.get('x-request-signature') ?? '';

  if (!DEVICE_ID_RE.test(deviceIdHeader)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Device-Id.', 400);
  }
  if (!NONCE_RE.test(nonce)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Request-Nonce.', 400);
  }
  if (!isIsoUtc(requestTimestamp)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Request-Timestamp.', 400);
  }
  if (!SIGNATURE_RE.test(providedSignature)) {
    return jsonError('INVALID_REQUEST', 'Invalid X-Request-Signature.', 400);
  }

  // Request-timestamp freshness (replay window).
  const requestMs = Date.parse(requestTimestamp);
  const nowMs = Date.now();
  if (Math.abs(nowMs - requestMs) > REQUEST_SKEW_SECONDS * 1000) {
    return jsonError('REPLAY_DETECTED', 'Request timestamp outside allowed window.', 400);
  }

  // Verify the HMAC signature BEFORE recording or reserving the nonce.
  const bodyHash = await sha256Hex(bodyText);
  const signingInput =
    `${requestTimestamp.length}:${requestTimestamp}|` +
    `${nonce.length}:${nonce}|` +
    `${deviceIdHeader.length}:${deviceIdHeader}|` +
    `${bodyHash.length}:${bodyHash}`;
  const expectedSignature = await hmacSha256Hex(expectedKey, signingInput);
  if (!timingReducedEqual(providedSignature, expectedSignature)) {
    return jsonError('AUTHENTICATION_REQUIRED', 'Invalid request signature.', 401);
  }

  // Validate schema version.
  const schemaVersion = body.schema_version;
  if (!isFiniteNumber(schemaVersion) || schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
    return jsonError('INVALID_REQUEST', `Unsupported schema_version. Expected ${SUPPORTED_SCHEMA_VERSION}.`, 400);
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
  const temperatureStatus = typeof body.temperature_status === 'string'
    ? body.temperature_status
    : 'unavailable';
  const humidityStatus = typeof body.humidity_status === 'string'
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
    if (!isFiniteNumber(temperatureC) || temperatureC < -20 || temperatureC > 60) {
      return jsonError('INVALID_REQUEST', 'temperature_c must be -20..60 when status is valid.', 400);
    }
  } else if (temperatureC !== undefined && temperatureC !== null) {
    // Non-valid status with a numeric value: reject to avoid invented measurements.
    return jsonError('INVALID_REQUEST', 'temperature_c must not be provided when status is not valid.', 400);
  }

  // Humidity: required if status is 'valid'; must be finite 0..100.
  if (humidityStatus === 'valid') {
    if (!isFiniteNumber(humidityPercent) || humidityPercent < 0 || humidityPercent > 100) {
      return jsonError('INVALID_REQUEST', 'humidity_percent must be 0..100 when status is valid.', 400);
    }
  } else if (humidityPercent !== undefined && humidityPercent !== null) {
    return jsonError('INVALID_REQUEST', 'humidity_percent must not be provided when status is not valid.', 400);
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
      return jsonError('INVALID_REQUEST', 'measured_at is in the future.', 400);
    }
    // No maximum-age rejection: the proposed 24 h rule is still unagreed.
    // Older samples keep their measured_at so the reader can distinguish
    // acquisition time from a recent upload.
  }

  // Validate clock_status.
  const clockStatus = typeof body.clock_status === 'string'
    ? body.clock_status
    : 'unknown';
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
  const temperatureValue = temperatureStatus === 'valid'
    ? (temperatureC as number)
    : null;
  const humidityValue = humidityStatus === 'valid'
    ? (humidityPercent as number)
    : null;

  // Rate limiting per authenticated device (best-effort).
  if (rateLimited(deviceIdHeader)) {
    return jsonError('RATE_LIMITED', 'Too many requests.', 429);
  }

  // Insert via service_role (server-side secret only).
  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonError('SERVICE_UNAVAILABLE', 'Ingestion backend not configured.', 503);
  }

  try {
    const supabase = supabaseClientFactory(supabaseUrl, serviceRoleKey);

    // Step 1: Look up the trusted device by device_id.
    const { data: device, error: deviceError } = await supabase
      .from('trusted_devices')
      .select('id, enabled')
      .eq('device_id', deviceIdHeader)
      .single();

    if (deviceError) {
      // PGRST116 = zero rows from .single(); anything else is an infrastructure
      // failure and must not be reported as an authentication failure.
      if (deviceError.code === 'PGRST116') {
        return jsonError('AUTHENTICATION_REQUIRED', 'Unknown or unregistered device.', 401);
      }
      return jsonError('SERVICE_UNAVAILABLE', 'Device lookup unavailable.', 503);
    }
    if (!device) {
      return jsonError('AUTHENTICATION_REQUIRED', 'Unknown or unregistered device.', 401);
    }

    if (!(device as { enabled: boolean }).enabled) {
      return jsonError('AUTHENTICATION_REQUIRED', 'Device is disabled.', 403);
    }

    const deviceUuid = (device as { id: string }).id;

    // Step 2: Validate device-to-batch link (active, not revoked).
    const { data: link, error: linkError } = await supabase
      .from('device_batch_links')
      .select('id')
      .eq('device_id', deviceUuid)
      .eq('session_id', batchId)  // batch_id maps to incubator_sessions.id
      .is('revoked_at', null)
      .single();

    if (linkError) {
      if (linkError.code === 'PGRST116') {
        return jsonError('FORBIDDEN', 'Device is not authorized to report for this batch.', 403);
      }
      return jsonError('SERVICE_UNAVAILABLE', 'Batch authorization lookup unavailable.', 503);
    }
    if (!link) {
      return jsonError('FORBIDDEN', 'Device is not authorized to report for this batch.', 403);
    }

    // Step 3: Record nonce durably via the ingest_nonces table.
    // This replaces the in-memory nonce cache for durability across restarts.
    const { error: nonceError } = await supabase
      .from('ingest_nonces')
      .insert({ device_id: deviceUuid, nonce });

    if (nonceError) {
      // Unique violation on (device_id, nonce) means replay; any other failure
      // is infrastructure and must not be mislabelled as a replay.
      if (nonceError.code === '23505') {
        return jsonError('REPLAY_DETECTED', 'Request nonce already used.', 400);
      }
      return jsonError('SERVICE_UNAVAILABLE', 'Nonce store unavailable.', 503);
    }

    // Step 4: Insert the reading into incubation_sensor_readings.
    // received_at is server-set (now()), not accepted from the client.
    // UNIQUE (device_id, sample_id) enforces idempotency at the DB level.
    const { error: insertError, data: inserted } = await supabase
      .from('incubation_sensor_readings')
      .insert({
        session_id: batchId,
        device_id: deviceUuid,
        sample_id: sampleId,
        temperature_c: temperatureValue,
        humidity_percent: humidityValue,
        temperature_status: temperatureStatus,
        humidity_status: humidityStatus,
        measured_at: measuredAt,
        clock_status: clockStatus,
        firmware_version: firmwareVersion,
      })
      .select('id');

    if (insertError) {
      // Unique violation on (device_id, sample_id) = duplicate sample_id.
      // Re-read the stored row and compare canonical content: identical retry
      // is 200 (already_stored), changed content is 409 (conflict).
      if (insertError.code === '23505') {
        const { data: existing, error: existingError } = await supabase
          .from('incubation_sensor_readings')
          .select(
            'id, session_id, temperature_c, humidity_percent, temperature_status, humidity_status, measured_at, clock_status, firmware_version',
          )
          .eq('device_id', deviceUuid)
          .eq('sample_id', sampleId)
          .maybeSingle();

        if (existingError || !existing) {
          return jsonError(
            'SERVICE_UNAVAILABLE',
            'Duplicate sample could not be verified.',
            503,
          );
        }

        if (
          sameStoredReading(existing as StoredReading, {
            batchId,
            temperatureC: temperatureValue,
            humidityPercent: humidityValue,
            temperatureStatus,
            humidityStatus,
            measuredAt,
            clockStatus,
            firmwareVersion,
          })
        ) {
          return new Response(
            JSON.stringify({
              api_version: 1,
              accepted: true,
              already_stored: true,
              sample_id: sampleId,
              reading_id: (existing as StoredReading).id ?? null,
            }),
            {
              status: 200,
              headers: {
                'content-type': 'application/json; charset=utf-8',
                'cache-control': 'no-store',
              },
            },
          );
        }

        return jsonError(
          'CONFLICT',
          'Sample ID already exists with different content.',
          409,
        );
      }
      // Nonce was consumed but insert failed; caller must retry with new nonce.
      return jsonError('COMMIT_FAILED', 'Reading could not be stored.', 500);
    }

    return new Response(
      JSON.stringify({
        api_version: 1,
        accepted: true,
        sample_id: sampleId,
        reading_id: inserted?.[0]?.id ?? null,
      }),
      {
        status: 201,
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        },
      },
    );
  } catch {
    return jsonError('COMMIT_UNKNOWN', 'Reading could not be stored.', 503);
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}
