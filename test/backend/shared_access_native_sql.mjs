// Explicitly approved portable-runtime alternative to the Docker runner.
// Creates its own cluster; never accepts an existing database or connection URL.
import { spawn, spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { createServer } from 'node:net';
import { checkConcurrentBatchAccess } from './shared_access_concurrency.mjs';

const args = process.argv.slice(2);
if (args.length !== 3 || args[0] !== '--run-disposable-local' || args[1] !== '--bin') {
  console.error('Usage: node test/backend/shared_access_native_sql.mjs --run-disposable-local --bin <reviewed PostgreSQL bin directory>');
  process.exit(2);
}
const bin = resolve(args[2]);
if (bin.startsWith('\\\\') || /^[a-z]+:\/\//i.test(args[2])) {
  throw new Error('Only a local binary directory is allowed');
}
const executable = name => join(bin, `${name}${process.platform === 'win32' ? '.exe' : ''}`);
const env = { ...process.env };
// No libpq/service/password/host configuration may redirect a test connection.
for (const key of Object.keys(env)) if (key.startsWith('PG')) delete env[key];
const run = (name, parameters, options = {}) => {
  const result = spawnSync(executable(name), parameters, {
    encoding: 'utf8', timeout: 120000, env, windowsHide: true, ...options,
  });
  if (result.error || result.status !== 0) {
    throw new Error(`${name} failed: ${result.stderr || result.error}`);
  }
  return result.stdout;
};
const version = run('postgres', ['--version']).trim();
if (!/^postgres \(PostgreSQL\) 17\./.test(version)) {
  throw new Error(`Expected reviewed PostgreSQL 17 runtime, got ${version}`);
}
const port = await new Promise((resolvePort, reject) => {
  const socket = createServer();
  socket.on('error', reject);
  socket.listen(0, '127.0.0.1', () => {
    const selected = socket.address().port;
    socket.close(error => error ? reject(error) : resolvePort(selected));
  });
});
const temporaryRoot = process.env.OPENCODE_SQL_TEMP_ROOT || join(tmpdir(), 'opencode');
const directory = mkdtempSync(join(temporaryRoot, 'smarthatch-native-sql-'));
const data = join(directory, 'cluster');
const psqlArgs = ['-X', '-w', '-h', '127.0.0.1', '-p', `${port}`, '-U', 'postgres',
  '-d', 'postgres', '-v', 'ON_ERROR_STOP=1'];
const root = new URL('../../', import.meta.url);
const files = [
  'test/backend/sql/shared_access_fixture.sql',
  'supabase/migrations/20261107120000_shared_incubation_access.sql',
  'test/backend/sql/shared_access_seed.sql',
  'supabase/drafts/shared-access-review/containment.sql',
  'test/backend/sql/shared_access_assertions.sql',
  'supabase/drafts/shared-access-review/batch_access.sql',
  'test/backend/sql/shared_access_batch_assertions.sql',
];
let started = false;
try {
  console.log(`${version}; disposable cluster: ${directory}`);
  run('initdb', ['-D', data, '-U', 'postgres', '--auth-local=trust',
    '--auth-host=trust', '--encoding=UTF8', '--no-locale']);
  run('pg_ctl', ['-D', data, '-l', join(directory, 'server.log'), '-w', 'start',
    '-o', `-h 127.0.0.1 -p ${port}`]);
  started = true;
  const sql = files.map(path => readFileSync(new URL(path, root), 'utf8')).join('\n');
  console.log(run('psql', psqlArgs, { input: sql, maxBuffer: 8 * 1024 * 1024 }));
  await checkConcurrentBatchAccess(null, statement => new Promise((resolveSql, reject) => {
    const child = spawn(executable('psql'), psqlArgs, {
      env, windowsHide: true, timeout: 30000, stdio: ['pipe', 'pipe', 'pipe'],
    });
    let stdout = '', stderr = '';
    child.stdout.on('data', value => { stdout += value; });
    child.stderr.on('data', value => { stderr += value; });
    child.on('error', reject);
    child.on('close', code => resolveSql({ code, stdout, stderr }));
    child.stdin.on('error', reject);
    child.stdin.end(statement);
  }));
  console.log('PASS: local PostgreSQL fixture/RLS/behavior/concurrency checks. Hosted Supabase NOT tested.');
} catch (error) {
  console.error(`FAIL: ${error.message}`);
  process.exitCode = 1;
} finally {
  if (started) {
    try {
      run('pg_ctl', ['-D', data, '-m', 'fast', '-w', 'stop']);
    } catch (error) {
      console.error(`Cleanup failed; disposable cluster retained at ${directory}: ${error.message}`);
      process.exitCode = 1;
    }
  }
  // Preserve logs and synthetic fixture data for review; never delete broad paths.
  console.log(`Disposable files retained at ${directory}; no Windows service installed.`);
}
