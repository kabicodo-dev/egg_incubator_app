import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../../supabase/preflight/main_project_readonly_20261206.sql', import.meta.url), 'utf8');
const statements = sql.replace(/--[^\n]*/g, '').replace(/'(?:''|[^'])*'/g, "''");

test('main preflight is a read-only transaction with a single metadata SELECT', () => {
  assert.match(statements, /^\s*begin transaction read only;/i);
  assert.match(statements, /rollback;\s*$/i);
  assert.equal((statements.match(/;/g) ?? []).length, 3);
  assert.doesNotMatch(statements, /\b(?:insert|update|delete|create|alter|drop|grant|revoke|truncate|copy|do|call|execute|vacuum|analyze)\b/i);
});
test('preflight avoids account rows, bodies and private expression output', () => {
  assert.doesNotMatch(statements, /\bauth\.users\b|\bpg_get_functiondef\b|\bproconfig\b|\brolpassword\b/i);
  assert.match(sql, /'source_md5', md5\(p\.prosrc\)/);
  assert.match(sql, /'using_md5', md5\(qual\)/);
  assert.match(sql, /'approximate_rows', c\.reltuples::bigint/);
  assert.doesNotMatch(sql, /service_role|sb_secret_|eyJ/);
});
