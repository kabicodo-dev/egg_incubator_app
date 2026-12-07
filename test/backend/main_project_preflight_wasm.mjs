// Local syntax/privacy proof, not a hosted inventory result.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isAbsolute, join } from 'node:path';
import { pathToFileURL } from 'node:url';
const args = process.argv.slice(2);
if (args.length !== 3 || args[0] !== '--run-disposable-local' ||
    args[1] !== '--runtime' || !isAbsolute(args[2]) || args[2].startsWith('\\\\')) {
  throw Error('Use --run-disposable-local --runtime <reviewed local PGlite package>');
}
const manifest = JSON.parse(readFileSync(join(args[2], 'package.json'), 'utf8'));
assert.equal(manifest.name, '@electric-sql/pglite');
assert.equal(manifest.version, '0.3.14');
const { PGlite } = await import(pathToFileURL(join(args[2], 'dist/index.js')).href);
const db = new PGlite();
try {
  const root = new URL('../../', import.meta.url);
  await db.exec(readFileSync(new URL('test/backend/sql/shared_access_fixture.sql', root), 'utf8'));
  const result = await db.exec(readFileSync(new URL('supabase/preflight/main_project_readonly_20261206.sql', root), 'utf8'));
  const value = result.flatMap(r => r.rows).find(r => r.read_only_preflight)?.read_only_preflight;
  assert.equal(value?.preflight_version, 1);
  assert.ok(value.public_columns.some(c => c.table === 'incubator_sessions'));
  assert.ok(value.public_indexes.some(i => i.unique));
  assert.ok(Array.isArray(value.public_client_column_grants));
  assert.ok(Array.isArray(value.public_policies));
  assert.equal(JSON.stringify(value).includes('email_confirmed_at'), false);
  console.log('PASS: metadata-only read-only preflight executes on disposable PostgreSQL/WASM fixture.');
  console.log('NOT RUN: main hosted query, actual main schema compatibility, backups or deployment.');
} finally {
  await db.close();
}
