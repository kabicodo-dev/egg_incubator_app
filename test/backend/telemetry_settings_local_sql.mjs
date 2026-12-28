// Disposable local SQL chain for the incubation settings + device settings
// backend. No connection strings, Supabase CLI, downloads, ports, mounts or
// cloud calls. Requires an explicit opt-in flag and a cached postgres:17 image.
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';

const root = new URL('../../', import.meta.url);
const files = [
  'test/backend/sql/telemetry_settings_fixture.sql',
  'test/backend/sql/shared_access_fixture.sql',
  'supabase/migrations/20261107120000_shared_incubation_access.sql',
  'test/backend/sql/shared_access_seed.sql',
  'test/backend/sql/telemetry_settings_test_state.sql',
  'supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql',
  'supabase/migrations/20261208000000_hardware_ingest_v2.sql',
  'supabase/migrations/20261210090000_incubation_admin_catalog.sql',
  'supabase/migrations/20261210090100_per_batch_settings_on_active_settings.sql',
  'supabase/migrations/20261210090200_device_settings_and_start.sql',
  'supabase/migrations/20261210090300_seed_incubation_catalog.sql',
  'test/backend/sql/telemetry_settings_assertions.sql',
  'supabase/scripts/preflight_test_settings.sql',
];

if (process.argv.slice(2).join(' ') !== '--run-disposable-local') {
  console.error('Explicit opt-in required: --run-disposable-local');
  process.exit(2);
}

const run = (args, options = {}) => spawnSync('docker', args, {
  encoding: 'utf8', timeout: 120000, ...options,
});

// Refuse remote Docker contexts as well as connection-string arguments.
const context = run(['context', 'inspect', '--format', '{{.Endpoints.docker.Host}}']);
const endpoint = context.stdout?.trim();
if (process.env.DOCKER_HOST || process.env.DOCKER_CONTEXT ||
    context.error || context.status !== 0 ||
    !/^(npipe:\/\/|unix:\/\/)/.test(endpoint ?? '')) {
  console.error('BLOCKED: an unoverridden local named-pipe/Unix Docker context is required.');
  process.exit(2);
}

// Never pull an image or start a daemon. A missing tool/image is a BLOCKED run.
const inspect = run(['image', 'inspect', 'postgres:17']);
if (inspect.error || inspect.status !== 0) {
  console.error('BLOCKED: Docker and an already-cached postgres:17 image are required. Nothing installed or downloaded.');
  process.exit(2);
}

const name = `smarthatch-sql-settings-${randomUUID()}`;
let created = false;
try {
  const create = run(['create', '--name', name, '--network', 'none',
    '--label', 'smarthatch.disposable-local-review=true',
    '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', 'postgres:17']);
  if (create.status !== 0) throw new Error(create.stderr || 'container create failed');
  created = true;

  const start = run(['start', name]);
  if (start.status !== 0) throw new Error(start.stderr || 'container start failed');

  const ready = run(['exec', name, 'sh', '-c',
    'for i in $(seq 1 60); do pg_isready -U postgres >/dev/null 2>&1 && exit 0; sleep 1; done; exit 1']);
  if (ready.status !== 0) throw new Error('local PostgreSQL readiness failed');

  const sql = files.map((path) => readFileSync(new URL(path, root), 'utf8')).join('\n');
  const result = run(['exec', '-i', name, 'psql', '-X', '-U', 'postgres',
    '-v', 'ON_ERROR_STOP=1', '-d', 'postgres'], { input: sql, maxBuffer: 8 * 1024 * 1024 });
  if (result.status !== 0 || result.error) throw new Error(result.stderr || String(result.error));
  console.log(result.stdout);
} catch (error) {
  console.error(`FAIL: ${error.message}`);
  process.exitCode = 1;
} finally {
  // Remove only the uniquely named container created by this invocation.
  if (created) {
    const remove = run(['rm', '-f', '-v', name]);
    if (remove.status !== 0) {
      console.error(`Cleanup failed; inspect disposable container ${name}`);
      process.exitCode = 1;
    }
  }
}
