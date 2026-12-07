// No connection strings, Supabase CLI, downloads, ports, mounts, or cloud calls.
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { checkConcurrentBatchAccess } from './shared_access_concurrency.mjs';

const root = new URL('../../', import.meta.url);
const files = [
  'test/backend/sql/shared_access_fixture.sql',
  'supabase/migrations/20261107120000_shared_incubation_access.sql',
  'test/backend/sql/shared_access_seed.sql',
  'supabase/drafts/shared-access-review/containment.sql',
  'test/backend/sql/shared_access_assertions.sql',
];
const batchMode = process.argv.slice(2).join(' ') === '--run-disposable-local --batch-access';
if (batchMode) {
  files.push('supabase/drafts/shared-access-review/batch_access.sql',
    'test/backend/sql/shared_access_batch_assertions.sql');
}
const run = (args, options = {}) => spawnSync('docker', args, {
  encoding: 'utf8', timeout: 120000, ...options,
});
if (!batchMode && process.argv.slice(2).join(' ') !== '--run-disposable-local') {
  console.error('Explicit opt-in required: --run-disposable-local [--batch-access]');
  process.exit(2);
}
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
const name = `smarthatch-sql-review-${randomUUID()}`;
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
  const sql = files.map(path => readFileSync(new URL(path, root), 'utf8')).join('\n');
  const result = run(['exec', '-i', name, 'psql', '-X', '-U', 'postgres',
    '-v', 'ON_ERROR_STOP=1', '-d', 'postgres'], { input: sql, maxBuffer: 8 * 1024 * 1024 });
  if (result.status !== 0 || result.error) throw new Error(result.stderr || String(result.error));
  console.log(result.stdout);
  if (batchMode) await checkConcurrentBatchAccess(name);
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
