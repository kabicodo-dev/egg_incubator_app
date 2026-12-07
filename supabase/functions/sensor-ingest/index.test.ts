// SEC-06 sensor-ingest Edge Function tests.
//
// STATUS: WRITTEN, NOT RUN. Execution requires a Deno runtime, which is not
// available in this environment. These are mocked tests; they do NOT prove
// real PostgreSQL transaction behavior, real RLS enforcement, or exactly-once
// delivery.
//
// Run with:
//   deno test --allow-env --allow-net supabase/functions/sensor-ingest/index.test.ts

import {
  assert,
  assertEquals,
  assertStringContains,
} from 'https://deno.land/std@0.223.0/assert/mod.ts';
import {
  handler,
  isFiniteNumber,
  isIsoUtc,
  setSupabaseClientFactory,
  sha256Hex,
} from './index.ts';

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

const TEST_SUPABASE_URL = 'http://localhost:54321';
const TEST_SERVICE_ROLE_KEY = 'test-service-role-key';
const TEST_DEVICE_TOKEN = 'test-device-token-0123456789abcdef';
const VALID_DEVICE_ID = 'esp32-001';
const VALID_SESSION_ID = '1';
const VALID_SAMPLE_ID = 'sample-2026-12-06-001';
const VALID_NONCE = 'a1b2c3d4e5f6a7b8';

function freshTimestamp(): string {
  return new Date().toISOString();
}

const VALID_BODY = {
  schema_version: 1,
  batch_id: VALID_SESSION_ID,
  sample_id: VALID_SAMPLE_ID,
  temperature_c: 37.5,
  humidity_percent: 55,
  temperature_status: 'valid',
  humidity_status: 'valid',
  measured_at: '2026-12-06T11:55:00.000Z',
  clock_status: 'synced',
  firmware_version: '1.0.0',
};

// ---------------------------------------------------------------------------
// Mock environment
// ---------------------------------------------------------------------------

const envMock: Record<string, string> = {
  SUPABASE_URL: TEST_SUPABASE_URL,
  SUPABASE_SERVICE_ROLE_KEY: TEST_SERVICE_ROLE_KEY,
};

const originalEnvGet = Deno.env.get;
Deno.env.get = (key?: string) => (key ? envMock[key] ?? undefined : undefined);

// ---------------------------------------------------------------------------
// Mock supabase client — the new function only calls .rpc()
// ---------------------------------------------------------------------------

type MockRpcError = { code?: string; message?: string };

type MockRpcResponse = {
  data: unknown;
  error: MockRpcError | null;
};

class MockSupabaseClient {
  data: unknown;
  error: MockRpcError | null;
  lastName: string | null = null;
  lastArgs: Record<string, unknown> | null = null;

  constructor(
    { data, error }: { data?: unknown; error?: MockRpcError | null } = {},
  ) {
    this.data = data ?? null;
    this.error = error ?? null;
  }

  async rpc(
    name: string,
    args?: Record<string, unknown>,
  ): Promise<MockRpcResponse> {
    this.lastName = name;
    this.lastArgs = args ?? null;
    return { data: this.data, error: this.error };
  }
}

type ClientFactory = Parameters<typeof setSupabaseClientFactory>[0];

function useClient(client: MockSupabaseClient) {
  setSupabaseClientFactory((() => client) as unknown as ClientFactory);
}

// ---------------------------------------------------------------------------
// Request builder
// ---------------------------------------------------------------------------

function createRequest(
  overrides: {
    method?: string;
    contentType?: string;
    body?: unknown;
    deviceToken?: string;
    deviceId?: string;
    nonce?: string;
    timestamp?: string;
  } = {},
): Request {
  const body = overrides.body ?? VALID_BODY;
  const bodyText = typeof body === 'string' ? body : JSON.stringify(body);
  const timestamp = overrides.timestamp ?? freshTimestamp();
  const nonce = overrides.nonce ?? VALID_NONCE;
  const deviceId = overrides.deviceId ?? VALID_DEVICE_ID;
  const deviceToken = overrides.deviceToken ?? TEST_DEVICE_TOKEN;

  return new Request('http://localhost/', {
    method: overrides.method ?? 'POST',
    headers: {
      'content-type': overrides.contentType ?? 'application/json',
      'x-device-token': deviceToken,
      'x-device-id': deviceId,
      'x-request-nonce': nonce,
      'x-request-timestamp': timestamp,
    },
    body: bodyText,
  });
}

// ---------------------------------------------------------------------------
// Helper tests
// ---------------------------------------------------------------------------

Deno.test('sensor-ingest: helper — isFiniteNumber accepts finite numbers', () => {
  assert(isFiniteNumber(37.5));
  assert(isFiniteNumber(0));
  assert(!isFiniteNumber(NaN));
  assert(!isFiniteNumber(Infinity));
  assert(!isFiniteNumber(-Infinity));
  assert(!isFiniteNumber(null));
  assert(!isFiniteNumber(undefined));
  assert(!isFiniteNumber('37.5'));
});

Deno.test('sensor-ingest: helper — isIsoUtc accepts valid UTC timestamps', () => {
  assert(isIsoUtc('2026-12-06T12:00:00.000Z'));
  assert(!isIsoUtc('2026-12-06T12:00:00Z'));
  assert(!isIsoUtc('not-a-date'));
  assert(!isIsoUtc(null));
  assert(!isIsoUtc(123));
});

Deno.test('sensor-ingest: helper — sha256Hex is lowercase hex', async () => {
  const hash = await sha256Hex('hello');
  assertEquals(
    hash,
    '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
  );
  assertEquals(hash, hash.toLowerCase());
});

// ---------------------------------------------------------------------------
// Handler tests
// ---------------------------------------------------------------------------

Deno.test('sensor-ingest: successful upload returns 201 and calls the RPC', async () => {
  const client = new MockSupabaseClient({
    data: {
      accepted: true,
      already_stored: false,
      sample_id: VALID_SAMPLE_ID,
      reading_id: 'reading-uuid-001',
    },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 201);
  assertEquals(body.accepted, true);
  assertEquals(body.already_stored, false);
  assertEquals(body.sample_id, VALID_SAMPLE_ID);
  assertStringContains(String(body.reading_id), 'reading-uuid');
  assertEquals(client.lastName, 'ingest_sensor_reading');
  assertEquals(
    client.lastArgs?.['p_token_hash'],
    await sha256Hex(TEST_DEVICE_TOKEN),
    'the raw token is never sent; only its SHA-256 hash is',
  );
  assertEquals(client.lastArgs?.['p_device_id'], VALID_DEVICE_ID);
  assertEquals(client.lastArgs?.['p_batch_id'], VALID_SESSION_ID);
  assertEquals(client.lastArgs?.['p_sample_id'], VALID_SAMPLE_ID);
  assertEquals(client.lastArgs?.['p_temperature_c'], 37.5);
  assertEquals(client.lastArgs?.['p_humidity_percent'], 55);
  assertEquals(client.lastArgs?.['p_temperature_status'], 'valid');
  assertEquals(client.lastArgs?.['p_humidity_status'], 'valid');
  assertEquals(client.lastArgs?.['p_measured_at'], '2026-12-06T11:55:00.000Z');
  assertEquals(client.lastArgs?.['p_clock_status'], 'synced');
  assertEquals(client.lastArgs?.['p_firmware_version'], '1.0.0');
  assertEquals(client.lastArgs?.['p_nonce'], VALID_NONCE);
});

Deno.test('sensor-ingest: duplicate sample with identical content returns 200', async () => {
  const client = new MockSupabaseClient({
    data: {
      accepted: true,
      already_stored: true,
      sample_id: VALID_SAMPLE_ID,
      reading_id: 'reading-uuid-existing',
    },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 200);
  assertEquals(body.accepted, true);
  assertEquals(body.already_stored, true);
  assertEquals(body.sample_id, VALID_SAMPLE_ID);
});

Deno.test('sensor-ingest: duplicate sample with different content returns 409', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: 'P0001', message: 'CONFLICT' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 409);
  assertEquals(body.error.code, 'CONFLICT');
});

Deno.test('sensor-ingest: nonce replay returns 400', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: 'P0001', message: 'REPLAY_DETECTED' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 400);
  assertEquals(body.error.code, 'REPLAY_DETECTED');
});

Deno.test('sensor-ingest: missing device token returns 401', async () => {
  const client = new MockSupabaseClient({ data: null });
  useClient(client);

  const req = createRequest();
  req.headers.delete('x-device-token');
  const res = await handler(req);
  const body = await res.json();

  assertEquals(res.status, 401);
  assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
});

Deno.test('sensor-ingest: unknown device returns 401', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: '28000', message: 'AUTHENTICATION_REQUIRED' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 401);
  assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
});

Deno.test('sensor-ingest: disabled device returns 401', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: '28000', message: 'AUTHENTICATION_REQUIRED' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 401);
  assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
});

Deno.test('sensor-ingest: inactive batch link returns 403', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: '42501', message: 'FORBIDDEN' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 403);
  assertEquals(body.error.code, 'FORBIDDEN');
});

Deno.test('sensor-ingest: non-active batch returns 409', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: 'P0001', message: 'SESSION_NOT_ACTIVE' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 409);
  assertEquals(body.error.code, 'CONFLICT');
});

Deno.test('sensor-ingest: RPC failure returns 500', async () => {
  const client = new MockSupabaseClient({
    data: null,
    error: { code: 'XX000', message: 'insert failed' },
  });
  useClient(client);

  const res = await handler(createRequest());
  const body = await res.json();

  assertEquals(res.status, 500);
  assertEquals(body.error.code, 'COMMIT_FAILED');
});

Deno.test('sensor-ingest: future measured_at returns 400', async () => {
  const client = new MockSupabaseClient({ data: null });
  useClient(client);

  const future = new Date(Date.now() + 10 * 60 * 1000).toISOString();
  const req = createRequest({
    body: { ...VALID_BODY, measured_at: future },
  });
  const res = await handler(req);
  const body = await res.json();

  assertEquals(res.status, 400);
  assertEquals(body.error.code, 'INVALID_REQUEST');
});

Deno.test('sensor-ingest: stale request timestamp returns 400', async () => {
  const client = new MockSupabaseClient({ data: null });
  useClient(client);

  const req = createRequest({
    timestamp: '2026-12-01T00:00:00.000Z',
  });
  const res = await handler(req);
  const body = await res.json();

  assertEquals(res.status, 400);
  assertEquals(body.error.code, 'REPLAY_DETECTED');
});

Deno.test('sensor-ingest: non-POST method returns 405', async () => {
  const req = new Request('http://localhost/', { method: 'GET' });
  const res = await handler(req);
  const body = await res.json();

  assertEquals(res.status, 405);
  assertEquals(body.error.code, 'INVALID_REQUEST');
});

Deno.test('sensor-ingest: non-JSON content type returns 415', async () => {
  const req = new Request('http://localhost/', {
    method: 'POST',
    headers: { 'content-type': 'text/plain' },
    body: 'not json',
  });
  const res = await handler(req);
  const body = await res.json();

  assertEquals(res.status, 415);
  assertEquals(body.error.code, 'UNSUPPORTED_MEDIA_TYPE');
});

Deno.test('sensor-ingest: empty body returns 400', async () => {
  const req = new Request('http://localhost/', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: '',
  });
  const res = await handler(req);
  const body = await res.json();

  assertEquals(res.status, 400);
  assertEquals(body.error.code, 'INVALID_REQUEST');
});
