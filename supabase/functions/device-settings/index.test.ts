// Deno tests for the v2 device-settings proxy. These cover request
// validation, error mapping and secrecy of the proxy surface only; the
// database RPC is asserted separately in test/backend/sql.

import { assertEquals, assertNotEquals } from 'https://deno.land/std@0.223.0/assert/mod.ts';
import { handler, mapRpcError } from './index.ts';

const baseHeaders = {
  authorization: 'Bearer test-anon-key',
  'x-device-id': 'smarthatch-test-device',
  'x-device-key': '0'.repeat(64),
  'x-request-nonce': 'a1b2c3d4e5f6a7b8',
  'x-request-timestamp': new Date().toISOString(),
};

const backendConfigured = Boolean(Deno.env.get('SUPABASE_URL')) &&
  Boolean(Deno.env.get('SUPABASE_SERVICE_ROLE_KEY'));

Deno.test('rejects unsupported methods', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'DELETE',
    headers: baseHeaders,
  }));
  assertEquals(res.status, 405);
  assertEquals(res.headers.get('cache-control'), 'no-store');
});

Deno.test('rejects a missing platform bearer token', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'GET',
    headers: { ...baseHeaders, authorization: '' },
  }));
  assertEquals(res.status, 401);
});

Deno.test('rejects a non-bearer authorization header', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'GET',
    headers: { ...baseHeaders, authorization: 'Basic abc' },
  }));
  assertEquals(res.status, 401);
});

Deno.test('rejects an invalid device id', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'GET',
    headers: { ...baseHeaders, 'x-device-id': 'bad id' },
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects missing device key and token', async () => {
  const headers = { ...baseHeaders, 'x-device-key': '' };
  const res = await handler(new Request('http://localhost/', { method: 'GET', headers }));
  assertEquals(res.status, 401);
});

Deno.test('rejects conflicting device key and token headers', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'GET',
    headers: {
      ...baseHeaders,
      'x-device-token': '1'.repeat(64),
    },
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects an invalid nonce', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'GET',
    headers: { ...baseHeaders, 'x-request-nonce': 'xyz' },
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects an invalid timestamp', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'GET',
    headers: { ...baseHeaders, 'x-request-timestamp': 'not-a-date' },
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects schema_version 2', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { ...baseHeaders, 'content-type': 'application/json' },
    body: JSON.stringify({ schema_version: 2 }),
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects malformed JSON', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { ...baseHeaders, 'content-type': 'application/json' },
    body: '{',
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects a non-JSON body content type', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { ...baseHeaders, 'content-type': 'text/plain' },
    body: '{"schema_version":1}',
  }));
  assertEquals(res.status, 415);
});

Deno.test({
  name: 'accepts the X-Device-Token alias on a valid GET',
  ignore: backendConfigured,
  fn: async () => {
    const headers = { ...baseHeaders, 'x-device-token': baseHeaders['x-device-key'] };
    delete (headers as Record<string, string>)['x-device-key'];
    const res = await handler(new Request('http://localhost/', {
      method: 'GET',
      headers,
    }));
    // Validation passed; without backend configuration the proxy stops at 503.
    assertEquals(res.status, 503);
  },
});

Deno.test({
  name: 'accepts the canonical X-Device-Key on a valid POST',
  ignore: backendConfigured,
  fn: async () => {
    const res = await handler(new Request('http://localhost/', {
      method: 'POST',
      headers: { ...baseHeaders, 'content-type': 'application/json' },
      body: JSON.stringify({ schema_version: 1 }),
    }));
    assertEquals(res.status, 503);
  },
});

Deno.test('maps replay_window to a distinct REPLAY_WINDOW error', () => {
  const mapped = mapRpcError('replay_window');
  assertEquals(mapped.status, 400);
  assertEquals(mapped.code, 'REPLAY_WINDOW');
  assertEquals(mapped.text, 'Request timestamp outside allowed window.');
});

Deno.test('maps a nonce replay to REPLAY_DETECTED, not REPLAY_WINDOW', () => {
  const mapped = mapRpcError('replay');
  assertEquals(mapped.status, 400);
  assertEquals(mapped.code, 'REPLAY_DETECTED');
  assertNotEquals(mapped.code, mapRpcError('replay_window').code);
});

Deno.test('maps device authentication and authorization failures', () => {
  assertEquals(mapRpcError('authentication_failed').status, 401);
  assertEquals(mapRpcError('device_disabled').status, 403);
  assertEquals(mapRpcError('forbidden').status, 403);
  assertEquals(mapRpcError('session_not_active').status, 409);
  assertEquals(mapRpcError('invalid_device_id').code, 'INVALID_REQUEST');
  assertEquals(mapRpcError('something_else').code, 'SERVICE_UNAVAILABLE');
});

Deno.test('never logs to the console', async () => {
  const source = await Deno.readTextFile(new URL('./index.ts', import.meta.url));
  assertEquals(source.includes('console.'), false);
});
