// Supplemental sequential PostgreSQL/WASM execution, NOT a concurrency test.
// The reviewed runtime is supplied from temporary tooling, never an app dependency.
import { readFileSync } from 'node:fs';
import { isAbsolute, join } from 'node:path';
import { pathToFileURL } from 'node:url';

const args = process.argv.slice(2);
if (args.length !== 3 || args[0] !== '--run-disposable-local' ||
    args[1] !== '--runtime' || !isAbsolute(args[2]) || args[2].startsWith('\\\\')) {
  console.error('Usage: node test/backend/shared_access_wasm_sql.mjs --run-disposable-local --runtime <local reviewed PGlite package directory>');
  process.exit(2);
}
const manifest = JSON.parse(readFileSync(join(args[2], 'package.json'), 'utf8'));
if (manifest.name !== '@electric-sql/pglite' || manifest.version !== '0.3.14') {
  throw new Error('Expected separately integrity-verified @electric-sql/pglite@0.3.14');
}
const { PGlite } = await import(pathToFileURL(join(args[2], 'dist', 'index.js')).href);
const db = new PGlite(); // Fresh in-memory cluster; no remote URL or file database.
const root = new URL('../../', import.meta.url);
try {
  const { rows } = await db.query('select version() as version');
  console.log(rows[0].version);
  if (!/^PostgreSQL 17\./.test(rows[0].version)) {
    throw new Error('Expected PostgreSQL 17 runtime; no fixture executed');
  }
  for (const path of [
    'test/backend/sql/shared_access_fixture.sql',
    'supabase/migrations/20261107120000_shared_incubation_access.sql',
    'test/backend/sql/shared_access_seed.sql',
    'supabase/drafts/shared-access-review/containment.sql',
    'test/backend/sql/shared_access_assertions.sql',
    'supabase/drafts/shared-access-review/batch_access.sql',
    'test/backend/sql/shared_access_batch_assertions.sql',
    'supabase/drafts/shared-access-review/workspace_read.sql',
    'test/backend/sql/shared_access_workspace_assertions.sql',
    'supabase/drafts/shared-access-review/access_history_read.sql',
    'test/backend/sql/shared_access_history_assertions.sql',
  ]) {
    try {
      await db.exec(readFileSync(new URL(path, root), 'utf8'));
      console.log(`PASS: ${path}`);
    } catch (error) {
      console.error(`FAIL in ${path}: ${error.message}; SQLSTATE=${error.code}; context=${error.where ?? '-'}`);
      throw error;
    }
  }
  console.log('PASS: sequential PostgreSQL/WASM fixture, grants, RLS and behavior assertions.');
  console.log('NOT RUN: independent-connection concurrency, hosted Supabase/JWT/email/native/hardware.');
} catch (error) {
  console.error(`FAIL: ${error.message}`);
  process.exitCode = 1;
} finally {
  await db.close();
}
