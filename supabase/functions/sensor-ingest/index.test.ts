// Deno tests for the v2 sensor-ingest proxy. These cover request validation
// and error paths only; the database RPC is tested separately on TEST.

import { assertEquals, assertNotEquals } from 'https://deno.land/std@0.223.0/assert/mod.ts';
import { handler, mapRpcError } from './index.ts';

const baseHeaders = {
  'content-type': 'application/json',
  'x-device-id': 'smarthatch-test-device',
  'x-device-key': '0'.repeat(64),
  'x-request-nonce': 'a1b2c3d4e5f6a7b8',
  'x-request-timestamp': new Date().toISOString(),
};

const validBody = JSON.stringify({
  schema_version: 2,
  batch_id: '1',
  sample_id: 'sample-test-1',
  temperature_c: 37.5,
  humidity_percent: 55,
  temperature_status: 'valid',
  humidity_status: 'valid',
  measured_at: new Date().toISOString(),
  clock_status: 'synced',
  firmware_version: 'test',
});

Deno.test('rejects non-POST', async () => {
  const res = await handler(new Request('http://localhost/', { method: 'GET' }));
  assertEquals(res.status, 405);
});

Deno.test('rejects non-JSON content type', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { 'content-type': 'text/plain' },
    body: 'x',
  }));
  assertEquals(res.status, 415);
});

Deno.test('rejects invalid device id', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { ...baseHeaders, 'x-device-id': 'bad id' },
    body: validBody,
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects missing device key', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { ...baseHeaders, 'x-device-key': '' },
    body: validBody,
  }));
  assertEquals(res.status, 401);
});

Deno.test('rejects invalid nonce', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: { ...baseHeaders, 'x-request-nonce': 'xyz' },
    body: validBody,
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects invalid JSON', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: baseHeaders,
    body: '{',
  }));
  assertEquals(res.status, 400);
});

Deno.test('rejects schema_version 1', async () => {
  const res = await handler(new Request('http://localhost/', {
    method: 'POST',
    headers: baseHeaders,
    body: JSON.stringify({ schema_version: 1 }),
  }));
  assertEquals(res.status, 400);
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
