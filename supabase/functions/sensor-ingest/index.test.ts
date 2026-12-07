// SEC-06 sensor-ingest Edge Function tests.
//
// These tests are written for the Deno runtime and exercise the exported
// `handler` function from index.ts with a mocked supabase client and mocked
// environment. They do NOT prove real PostgreSQL transaction behavior, real
// RLS enforcement, or exactly-once delivery. Execution requires a Deno
// environment, which is not currently available locally.
//
// Run with: deno test --allow-env --allow-net supabase/functions/sensor-ingest/index.test.ts

import {
  assert,
  assertEquals,
  assertRejects,
  assertStringContains,
} from 'https://deno.land/std@0.223.0/assert/mod.ts';
import {
  handler,
  isFiniteNumber,
  isIsoUtc,
  timingReducedEqual,
  sha256Hex,
  hmacSha256Hex,
  nullableNumberMatches,
  nullableInstantMatches,
  sameStoredReading,
  supabaseClientFactory,
} from './index.ts';

// ---------------------------------------------------------------------------
// Test fixtures
// ---------------------------------------------------------------------------

const TEST_HARDWARE_KEY = 'test-hardware-key-0123456789abcdef';
const TEST_SUPABASE_URL = 'http://localhost:54321';
const TEST_SERVICE_ROLE_KEY = 'test-service-role-key';

const VALID_DEVICE_ID = 'esp32-001';
const VALID_SESSION_ID = '1';
const VALID_SAMPLE_ID = 'sample-2026-12-06-001';
const VALID_NONCE = 'a1b2c3d4e5f6a7b8';
const VALID_TIMESTAMP = '2026-12-06T12:00:00.000Z';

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
  HARDWARE_INGEST_KEY: TEST_HARDWARE_KEY,
  SUPABASE_URL: TEST_SUPABASE_URL,
  SUPABASE_SERVICE_ROLE_KEY: TEST_SERVICE_ROLE_KEY,
};

const originalEnvGet = Deno.env.get;
Deno.env.get = (key?: string) => (key ? envMock[key] ?? undefined : undefined);

// ---------------------------------------------------------------------------
// Mock supabase client factory
// ---------------------------------------------------------------------------

type MockResponse = {
  data: unknown;
  error: { code?: string; message?: string } | null;
};

type MockTable = {
  select: (columns?: string) => MockChain;
  insert: (row: unknown) => MockInsertChain;
};

type MockChain = {
  eq: (column: string, value: unknown) => MockChain;
  is: (column: string, value: unknown) => MockChain;
  single: () => Promise<MockResponse>;
  maybeSingle: () => Promise<MockResponse>;
};

type MockInsertChain = {
  select: (columns?: string) => Promise<MockResponse>;
};

class MockSupabaseClient {
  private tableHandlers: Record<string, () => MockTable> = {};

  registerTable(name: string, handler: () => MockTable) {
    this.tableHandlers[name] = handler;
  }

  from(name: string): MockTable {
    const handler = this.tableHandlers[name];
    if (!handler) {
      throw new Error(`Mock: no handler registered for table ${name}`);
    }
    return handler();
  }
}

function createMockClient(): MockSupabaseClient {
  return new MockSupabaseClient();
}

function mockSingleResponse(data: unknown, error?: { code?: string; message?: string }): MockResponse {
  return { data, error: error ?? null };
}

function mockEqChain(
  onSingle: () => Promise<MockResponse>,
  onMaybeSingle?: () => Promise<MockResponse>,
): MockChain {
  return {
    eq: () => mockEqChain(onSingle, onMaybeSingle),
    is: () => mockEqChain(onSingle, onMaybeSingle),
    single: onSingle,
    maybeSingle: onMaybeSingle ?? (async () => ({ data: null, error: null })),
  };
}

function mockInsertChain(
  onSelect: () => Promise<MockResponse>,
): MockInsertChain {
  return {
    select: onSelect,
  };
}

// ---------------------------------------------------------------------------
// Signature helper
// ---------------------------------------------------------------------------

async function computeSignature(
  key: string,
  timestamp: string,
  nonce: string,
  deviceId: string,
  bodyText: string,
): Promise<string> {
  const bodyHash = await sha256Hex(bodyText);
  const signingInput =
    `${timestamp.length}:${timestamp}|` +
    `${nonce.length}:${nonce}|` +
    `${deviceId.length}:${deviceId}|` +
    `${bodyHash.length}:${bodyHash}`;
  return hmacSha256Hex(key, signingInput);
}

function createRequest(
  overrides: {
    method?: string;
    contentType?: string;
    body?: unknown;
    hardwareKey?: string;
    deviceId?: string;
    nonce?: string;
    timestamp?: string;
    signature?: string;
    url?: string;
  } = {},
): Request {
  const body = overrides.body ?? VALID_BODY;
  const bodyText = typeof body === 'string' ? body : JSON.stringify(body);
  const timestamp = overrides.timestamp ?? VALID_TIMESTAMP;
  const nonce = overrides.nonce ?? VALID_NONCE;
  const deviceId = overrides.deviceId ?? VALID_DEVICE_ID;
  const hardwareKey = overrides.hardwareKey ?? TEST_HARDWARE_KEY;

  let signature = overrides.signature;
  if (!signature) {
    signature = await computeSignature(
      hardwareKey,
      timestamp,
      nonce,
      deviceId,
      bodyText,
    );
  }

  return new Request(overrides.url ?? 'http://localhost/', {
    method: overrides.method ?? 'POST',
    headers: {
      'content-type': overrides.contentType ?? 'application/json',
      'x-hardware-key': hardwareKey,
      'x-device-id': deviceId,
      'x-request-nonce': nonce,
      'x-request-timestamp': timestamp,
      'x-request-signature': signature,
    },
    body: bodyText,
  });
}

function setupAuthorizedDevice(mockClient: MockSupabaseClient): void {
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: true }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('device_batch_links', () => ({
    select: () =>
      mockEqChain(async () => mockSingleResponse({ id: 'link-uuid-001' })),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('ingest_nonces', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('incubation_sensor_readings', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () =>
      mockInsertChain(async () =>
        mockSingleResponse([{ id: 'reading-uuid-001' }]),
      ),
  }));
}

function setupDisabledDevice(mockClient: MockSupabaseClient): void {
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: false }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));
}

function setupUnknownDevice(mockClient: MockSupabaseClient): void {
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse(null, { code: 'PGRST116', message: 'No rows' }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));
}

function setupInactiveLink(mockClient: MockSupabaseClient): void {
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: true }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('device_batch_links', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse(null, { code: 'PGRST116', message: 'No rows' }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));
}

function setupNonceReplay(mockClient: MockSupabaseClient): void {
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: true }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('device_batch_links', () => ({
    select: () =>
      mockEqChain(async () => mockSingleResponse({ id: 'link-uuid-001' })),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('ingest_nonces', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () =>
      mockInsertChain(async () =>
        mockSingleResponse(null, { code: '23505', message: 'duplicate key' }),
      ),
  }));
}

function setupInsertFailure(mockClient: MockSupabaseClient): void {
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: true }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('device_batch_links', () => ({
    select: () =>
      mockEqChain(async () => mockSingleResponse({ id: 'link-uuid-001' })),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('ingest_nonces', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('incubation_sensor_readings', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () =>
      mockInsertChain(async () =>
        mockSingleResponse(null, { code: '50000', message: 'insert failed' }),
      ),
  }));
}

// ---------------------------------------------------------------------------
// Reset mock factory before each test
// ---------------------------------------------------------------------------

let realCreateClientFactory: typeof import('./index.ts').supabaseClientFactory;

function resetMockFactory() {
  supabaseClientFactory = (url: string, key: string) => {
    const mockClient = createMockClient();
    return mockClient as ReturnType<typeof createClient>;
  };
}

// ---------------------------------------------------------------------------
// Tests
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
  assert(!isIsoUtc('2026-12-06T12:00:00Z')); // missing milliseconds
  assert(!isIsoUtc('not-a-date'));
  assert(!isIsoUtc(null));
  assert(!isIsoUtc(123));
});

Deno.test('sensor-ingest: helper — timingReducedEqual compares strings', () => {
  assert(timingReducedEqual('abc', 'abc'));
  assert(!timingReducedEqual('abc', 'abd'));
  assert(!timingReducedEqual('abc', 'abcd'));
});

Deno.test('sensor-ingest: helper — nullableNumberMatches', () => {
  assert(nullableNumberMatches(37.5, 37.5));
  assert(!nullableNumberMatches(37.5, 38.0));
  assert(nullableNumberMatches(null, null));
  assert(!nullableNumberMatches(null, 37.5));
  assert(!nullableNumberMatches(37.5, null));
  assert(nullableNumberMatches('37.5', 37.5));
});

Deno.test('sensor-ingest: helper — nullableInstantMatches', () => {
  assert(nullableInstantMatches('2026-12-06T11:55:00.000Z', '2026-12-06T11:55:00.000Z'));
  assert(!nullableInstantMatches('2026-12-06T11:55:00.000Z', '2026-12-06T12:00:00.000Z'));
  assert(nullableInstantMatches(null, null));
  assert(!nullableInstantMatches(null, '2026-12-06T11:55:00.000Z'));
  assert(!nullableInstantMatches('2026-12-06T11:55:00.000Z', null));
});

Deno.test('sensor-ingest: helper — sameStoredReading compares canonical fields', () => {
  const stored = {
    session_id: '1',
    temperature_c: 37.5,
    humidity_percent: 55,
    temperature_status: 'valid',
    humidity_status: 'valid',
    measured_at: '2026-12-06T11:55:00.000Z',
    clock_status: 'synced',
    firmware_version: '1.0.0',
  };
  const incoming = {
    batchId: '1',
    temperatureC: 37.5,
    humidityPercent: 55,
    temperatureStatus: 'valid',
    humidityStatus: 'valid',
    measuredAt: '2026-12-06T11:55:00.000Z',
    clockStatus: 'synced',
    firmwareVersion: '1.0.0',
  };
  assert(sameStoredReading(stored as never, incoming as never));

  const different = { ...incoming, temperatureC: 38.0 };
  assert(!sameStoredReading(stored as never, different as never));
});

Deno.test('sensor-ingest: successful upload returns 201 with sample_id', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupAuthorizedDevice(mockClient);

  // Override factory to return our mock
  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 201);
    assertEquals(body.accepted, true);
    assertEquals(body.sample_id, VALID_SAMPLE_ID);
    assertEquals(body.api_version, 1);
    assertStringContains(String(body.reading_id), 'reading-uuid');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: duplicate sample with identical content returns 200 already_stored', async () => {
  resetMockFactory();
  const mockClient = createMockClient();

  // First insert fails with 23505 (unique violation), then re-read returns matching row
  let insertCallCount = 0;
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: true }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('device_batch_links', () => ({
    select: () =>
      mockEqChain(async () => mockSingleResponse({ id: 'link-uuid-001' })),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('ingest_nonces', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('incubation_sensor_readings', () => ({
    select: () =>
      mockEqChain(async () => {
        insertCallCount++;
        if (insertCallCount === 1) {
          // First call: the actual insert — simulate unique violation
          return mockSingleResponse(null, { code: '23505', message: 'duplicate' });
        }
        // Second call: re-read existing row — return matching content
        return mockSingleResponse({
          id: 'reading-uuid-existing',
          session_id: '1',
          temperature_c: 37.5,
          humidity_percent: 55,
          temperature_status: 'valid',
          humidity_status: 'valid',
          measured_at: '2026-12-06T11:55:00.000Z',
          clock_status: 'synced',
          firmware_version: '1.0.0',
        });
      }),
    insert: () =>
      mockInsertChain(async () =>
        mockSingleResponse(null, { code: '23505', message: 'duplicate' }),
      ),
  }));

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 200);
    assertEquals(body.accepted, true);
    assertEquals(body.already_stored, true);
    assertEquals(body.sample_id, VALID_SAMPLE_ID);
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: duplicate sample with different content returns 409 conflict', async () => {
  resetMockFactory();
  const mockClient = createMockClient();

  let insertCallCount = 0;
  mockClient.registerTable('trusted_devices', () => ({
    select: () =>
      mockEqChain(async () =>
        mockSingleResponse({ id: 'device-uuid-001', enabled: true }),
      ),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('device_batch_links', () => ({
    select: () =>
      mockEqChain(async () => mockSingleResponse({ id: 'link-uuid-001' })),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('ingest_nonces', () => ({
    select: () => mockEqChain(async () => mockSingleResponse(null)),
    insert: () => mockInsertChain(async () => mockSingleResponse(null)),
  }));

  mockClient.registerTable('incubation_sensor_readings', () => ({
    select: () =>
      mockEqChain(async () => {
        insertCallCount++;
        if (insertCallCount === 1) {
          return mockSingleResponse(null, { code: '23505', message: 'duplicate' });
        }
        return mockSingleResponse({
          id: 'reading-uuid-existing',
          session_id: '1',
          temperature_c: 38.0, // different temperature
          humidity_percent: 55,
          temperature_status: 'valid',
          humidity_status: 'valid',
          measured_at: '2026-12-06T11:55:00.000Z',
          clock_status: 'synced',
          firmware_version: '1.0.0',
        });
      }),
    insert: () =>
      mockInsertChain(async () =>
        mockSingleResponse(null, { code: '23505', message: 'duplicate' }),
      ),
  }));

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 409);
    assertEquals(body.error.code, 'CONFLICT');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: nonce replay returns 400', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupNonceReplay(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 400);
    assertEquals(body.error.code, 'REPLAY_DETECTED');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: invalid signature returns 401', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupAuthorizedDevice(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest({ signature: '0'.repeat(64) });
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 401);
    assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: disabled device returns 403', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupDisabledDevice(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 403);
    assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: unknown device returns 401', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupUnknownDevice(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 401);
    assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: inactive batch link returns 403', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupInactiveLink(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 403);
    assertEquals(body.error.code, 'FORBIDDEN');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: reading insertion failure returns 500', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupInsertFailure(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest();
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 500);
    assertEquals(body.error.code, 'COMMIT_FAILED');
  } finally {
    supabaseClientFactory = originalFactory;
  }
});

Deno.test('sensor-ingest: invalid hardware key returns 401', async () => {
  resetMockFactory();
  const mockClient = createMockClient();
  setupAuthorizedDevice(mockClient);

  const originalFactory = supabaseClientFactory;
  supabaseClientFactory = () => mockClient as ReturnType<typeof createClient>;

  try {
    const req = createRequest({ hardwareKey: 'wrong-key' });
    const res = await handler(req);
    const body = await res.json();

    assertEquals(res.status, 401);
    assertEquals(body.error.code, 'AUTHENTICATION_REQUIRED');
  } finally {
    supabaseClientFactory = originalFactory;
  }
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
