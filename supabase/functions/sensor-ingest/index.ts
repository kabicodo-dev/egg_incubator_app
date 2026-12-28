// SmartHatch hardware ingestion v2 — TEST/production candidate
//
// Hardware identity is a per-device bearer key sent only over TLS.
// The Edge Function is a thin proxy: authentication, authorization,
// replay protection and persistence all happen atomically in
// public.ingest_sensor_reading_v2 (service_role only).
//
// Required request headers:
//   Authorization: Bearer <SUPABASE_ANON_KEY>   (gateway JWT only)
//   X-Device-Id: <device_id>
//   X-Device-Key: <per-device key>
//   X-Request-Nonce: <hex 8..64>
//   X-Request-Timestamp: <ISO-8601 UTC>
//
// Body schema_version 2:
//   batch_id, sample_id, temperature_c, humidity_percent,
//   temperature_status, humidity_status, measured_at, clock_status,
//   firmware_version

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const MAX_BODY_BYTES = 8192;

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

function error(status: number, code: string, message: string): Response {
  return json(status, { api_version: 2, error: { code, message } });
}

async function readBodyBounded(
  req: Request,
  maxBytes: number,
): Promise<{ text: string; truncated: boolean }> {
  const reader = req.body?.getReader();
  if (!reader) return { text: '', truncated: true };

  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        try {
          await reader.cancel();
        } catch {
          // Ignore a closed stream.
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
  try {
    return { text: new TextDecoder('utf-8', { fatal: true }).decode(bytes), truncated: false };
  } catch {
    return { text: '', truncated: true };
  }
}

export function mapRpcError(message: string): { status: number; code: string; text: string } {
  const m = (message || '').toLowerCase();
  if (m.includes('authentication_failed')) {
    return { status: 401, code: 'AUTHENTICATION_REQUIRED', text: 'Invalid device credential.' };
  }
  if (m.includes('device_disabled')) {
    return { status: 403, code: 'FORBIDDEN', text: 'Device is disabled.' };
  }
  if (m.includes('forbidden')) {
    return { status: 403, code: 'FORBIDDEN', text: 'Device is not authorized for this batch.' };
  }
  if (m.includes('session_not_active')) {
    return { status: 409, code: 'CONFLICT', text: 'Batch is not active.' };
  }
  if (m.includes('replay_window')) {
    return { status: 400, code: 'REPLAY_WINDOW', text: 'Request timestamp outside allowed window.' };
  }
  if (/\breplay\b/.test(m)) {
    return { status: 400, code: 'REPLAY_DETECTED', text: 'Request nonce already used.' };
  }
  if (m.includes('conflict')) {
    return { status: 409, code: 'CONFLICT', text: 'Sample ID already exists with different content.' };
  }
  if (m.startsWith('invalid_')) {
    return { status: 400, code: 'INVALID_REQUEST', text: 'Invalid request.' };
  }
  return { status: 503, code: 'SERVICE_UNAVAILABLE', text: 'Ingestion backend unavailable.' };
}

export async function handler(req: Request): Promise<Response> {
  if (req.method !== 'POST') {
    return error(405, 'INVALID_REQUEST', 'Only POST is allowed.');
  }

  const contentType = (req.headers.get('content-type') ?? '').toLowerCase();
  if (!contentType.startsWith('application/json')) {
    return error(415, 'UNSUPPORTED_MEDIA_TYPE', 'Content-Type must be application/json.');
  }

  const deviceId = (req.headers.get('x-device-id') ?? '').trim();
  const deviceKey = (req.headers.get('x-device-key') ?? '').trim();
  const nonce = (req.headers.get('x-request-nonce') ?? '').trim();
  const requestTimestamp = (req.headers.get('x-request-timestamp') ?? '').trim();

  if (!/^[A-Za-z0-9_-]{1,128}$/.test(deviceId)) {
    return error(400, 'INVALID_REQUEST', 'Invalid X-Device-Id.');
  }
  if (deviceKey.length < 32) {
    return error(401, 'AUTHENTICATION_REQUIRED', 'Missing or invalid device credential.');
  }
  if (!/^[0-9a-fA-F]{8,64}$/.test(nonce)) {
    return error(400, 'INVALID_REQUEST', 'Invalid X-Request-Nonce.');
  }
  if (!Number.isFinite(Date.parse(requestTimestamp))) {
    return error(400, 'INVALID_REQUEST', 'Invalid X-Request-Timestamp.');
  }

  let raw: string;
  try {
    const bodyResult = await readBodyBounded(req, MAX_BODY_BYTES);
    if (bodyResult.truncated) {
      return error(413, 'LIMIT_EXCEEDED', 'Request body too large or invalid.');
    }
    raw = bodyResult.text;
  } catch {
    return error(400, 'INVALID_REQUEST', 'Invalid request body.');
  }
  if (!raw) {
    return error(400, 'INVALID_REQUEST', 'Empty request body.');
  }

  let body: Record<string, unknown>;
  try {
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      throw new Error('not an object');
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return error(400, 'INVALID_REQUEST', 'Invalid JSON body.');
  }

  if (body.schema_version !== 2) {
    return error(400, 'INVALID_REQUEST', 'Unsupported schema_version. Expected 2.');
  }

  const batchId = body.batch_id;
  const sampleId = body.sample_id;
  const temperatureC = body.temperature_c;
  const humidityPercent = body.humidity_percent;
  const temperatureStatus = body.temperature_status ?? 'unavailable';
  const humidityStatus = body.humidity_status ?? 'unavailable';
  const measuredAt = body.measured_at ?? null;
  const clockStatus = body.clock_status ?? 'unknown';
  const firmwareVersion = body.firmware_version ?? null;

  if (typeof batchId !== 'string' || !/^[1-9][0-9]{0,18}$/.test(batchId)) {
    return error(400, 'INVALID_REQUEST', 'Invalid batch_id.');
  }
  if (typeof sampleId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(sampleId)) {
    return error(400, 'INVALID_REQUEST', 'Invalid sample_id.');
  }
  if (temperatureStatus !== 'valid' && temperatureStatus !== 'fault' && temperatureStatus !== 'unavailable') {
    return error(400, 'INVALID_REQUEST', 'Invalid temperature_status.');
  }
  if (humidityStatus !== 'valid' && humidityStatus !== 'fault' && humidityStatus !== 'unavailable') {
    return error(400, 'INVALID_REQUEST', 'Invalid humidity_status.');
  }
  if (clockStatus !== 'synced' && clockStatus !== 'unsynced' && clockStatus !== 'unknown') {
    return error(400, 'INVALID_REQUEST', 'Invalid clock_status.');
  }
  if (firmwareVersion !== null && (typeof firmwareVersion !== 'string' || firmwareVersion.length > 64)) {
    return error(400, 'INVALID_REQUEST', 'Invalid firmware_version.');
  }
  if (temperatureStatus === 'valid' && (typeof temperatureC !== 'number' || !Number.isFinite(temperatureC))) {
    return error(400, 'INVALID_REQUEST', 'temperature_c required when status is valid.');
  }
  if (humidityStatus === 'valid' && (typeof humidityPercent !== 'number' || !Number.isFinite(humidityPercent))) {
    return error(400, 'INVALID_REQUEST', 'humidity_percent required when status is valid.');
  }
  if (temperatureStatus !== 'valid' && temperatureC !== null && temperatureC !== undefined) {
    return error(400, 'INVALID_REQUEST', 'temperature_c must not be provided when status is not valid.');
  }
  if (humidityStatus !== 'valid' && humidityPercent !== null && humidityPercent !== undefined) {
    return error(400, 'INVALID_REQUEST', 'humidity_percent must not be provided when status is not valid.');
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!supabaseUrl || !serviceRoleKey) {
      return error(503, 'SERVICE_UNAVAILABLE', 'Ingestion backend not configured.');
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);
    const { data, error: rpcError } = await supabase.rpc('ingest_sensor_reading_v2', {
      p_device_id: deviceId,
      p_device_key: deviceKey,
      p_session_id: batchId,
      p_sample_id: sampleId,
      p_temperature_c: temperatureStatus === 'valid' ? temperatureC : null,
      p_humidity_percent: humidityStatus === 'valid' ? humidityPercent : null,
      p_temperature_status: temperatureStatus,
      p_humidity_status: humidityStatus,
      p_measured_at: measuredAt,
      p_clock_status: clockStatus,
      p_firmware_version: firmwareVersion,
      p_nonce: nonce,
      p_request_timestamp: requestTimestamp,
    });

    if (rpcError) {
      const mapped = mapRpcError(rpcError.message ?? '');
      return error(mapped.status, mapped.code, mapped.text);
    }

    const result = (data ?? {}) as Record<string, unknown>;
    return json(result.status === 'already_stored' ? 200 : 201, {
      api_version: 2,
      accepted: true,
      already_stored: result.status === 'already_stored',
      sample_id: sampleId,
      reading_id: result.reading_id ?? null,
    });
  } catch {
    return error(503, 'SERVICE_UNAVAILABLE', 'Ingestion backend unavailable.');
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}
