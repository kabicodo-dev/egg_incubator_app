// SmartHatch device settings read v2 — local candidate
//
// Hardware identity is a per-device bearer key sent only over TLS. The Edge
// Function is a thin proxy: authentication, authorization, replay protection
// and the read all happen atomically in public.read_device_settings_v2
// (service_role only).
//
// Required request headers:
//   Authorization: Bearer <SUPABASE_ANON_KEY>   (gateway JWT only)
//   X-Device-Id: <device_id>
//   X-Device-Key: <per-device key>              (canonical, D44)
//   X-Device-Token: <per-device key>            (accepted alias, D43 name)
//   X-Request-Nonce: <hex 8..64>
//   X-Request-Timestamp: <ISO-8601 UTC>
//
// Optional body (POST): {"schema_version": 1}
// GET is accepted so a constrained board can poll without a body.
//
// The response is whatever read_device_settings_v2 returns: api_version 2,
// batch/settings fields and poll_after_seconds. It contains no secrets,
// internal device UUIDs or owner ids. This file must never log headers or
// keys.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const MAX_BODY_BYTES = 1024;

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
): Promise<{ text: string; tooLarge: boolean }> {
  if (!req.body) return { text: '', tooLarge: false };

  const reader = req.body.getReader();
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
        return { text: '', tooLarge: true };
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
    return {
      text: new TextDecoder('utf-8', { fatal: true }).decode(bytes),
      tooLarge: false,
    };
  } catch {
    return { text: '', tooLarge: true };
  }
}

export function mapRpcError(
  message: string,
): { status: number; code: string; text: string } {
  const m = (message || '').toLowerCase();
  if (m.includes('authentication_failed')) {
    return { status: 401, code: 'AUTHENTICATION_REQUIRED', text: 'Invalid device credential.' };
  }
  if (m.includes('device_disabled')) {
    return { status: 403, code: 'FORBIDDEN', text: 'Device is disabled.' };
  }
  if (m.includes('forbidden')) {
    return { status: 403, code: 'FORBIDDEN', text: 'Device is not authorized for an active batch.' };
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
  if (m.startsWith('invalid_')) {
    return { status: 400, code: 'INVALID_REQUEST', text: 'Invalid request.' };
  }
  return { status: 503, code: 'SERVICE_UNAVAILABLE', text: 'Settings backend unavailable.' };
}

export async function handler(req: Request): Promise<Response> {
  if (req.method !== 'POST' && req.method !== 'GET') {
    return error(405, 'INVALID_REQUEST', 'Only GET and POST are allowed.');
  }

  // Platform transport only. It confers no database privilege and is never
  // compared with a secret here.
  const authorization = (req.headers.get('authorization') ?? '').trim();
  if (!/^Bearer\s+\S+$/i.test(authorization)) {
    return error(401, 'AUTHENTICATION_REQUIRED', 'A platform bearer token is required.');
  }

  const deviceId = (req.headers.get('x-device-id') ?? '').trim();
  const primaryKey = (req.headers.get('x-device-key') ?? '').trim();
  const aliasKey = (req.headers.get('x-device-token') ?? '').trim();
  const nonce = (req.headers.get('x-request-nonce') ?? '').trim();
  const requestTimestamp = (req.headers.get('x-request-timestamp') ?? '').trim();

  if (primaryKey && aliasKey && primaryKey !== aliasKey) {
    return error(400, 'INVALID_REQUEST', 'Conflicting device credential headers.');
  }
  const deviceKey = primaryKey || aliasKey;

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

  if (req.method === 'POST') {
    const contentType = (req.headers.get('content-type') ?? '').toLowerCase();
    let bodyResult: { text: string; tooLarge: boolean };
    try {
      bodyResult = await readBodyBounded(req, MAX_BODY_BYTES);
    } catch {
      return error(400, 'INVALID_REQUEST', 'Invalid request body.');
    }
    if (bodyResult.tooLarge) {
      return error(413, 'LIMIT_EXCEEDED', 'Request body too large or invalid.');
    }

    // The body is optional. When present it must be the closed v1 envelope.
    if (bodyResult.text.trim()) {
      if (!contentType.startsWith('application/json')) {
        return error(415, 'UNSUPPORTED_MEDIA_TYPE', 'Content-Type must be application/json.');
      }
      let parsed: unknown;
      try {
        parsed = JSON.parse(bodyResult.text);
      } catch {
        return error(400, 'INVALID_REQUEST', 'Invalid JSON body.');
      }
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return error(400, 'INVALID_REQUEST', 'Invalid JSON body.');
      }
      if ((parsed as Record<string, unknown>).schema_version !== 1) {
        return error(400, 'INVALID_REQUEST', 'Unsupported schema_version. Expected 1.');
      }
    }
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!supabaseUrl || !serviceRoleKey) {
      return error(503, 'SERVICE_UNAVAILABLE', 'Settings backend not configured.');
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error: rpcError } = await supabase.rpc('read_device_settings_v2', {
      p_device_id: deviceId,
      p_device_key: deviceKey,
      p_nonce: nonce,
      p_request_timestamp: requestTimestamp,
    });

    if (rpcError) {
      const mapped = mapRpcError(rpcError.message ?? '');
      return error(mapped.status, mapped.code, mapped.text);
    }

    if (!data || typeof data !== 'object' || Array.isArray(data)) {
      return error(503, 'SERVICE_UNAVAILABLE', 'Settings backend unavailable.');
    }

    return json(200, data as Record<string, unknown>);
  } catch {
    return error(503, 'SERVICE_UNAVAILABLE', 'Settings backend unavailable.');
  }
}

if (import.meta.main) {
  Deno.serve(handler);
}
