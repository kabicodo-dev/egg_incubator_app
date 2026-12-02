import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';

const root = new URL('../../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
const draft = read('supabase/drafts/shared-access-review/containment.sql');
const runner = read('test/backend/shared_access_local_sql.mjs');

test('unapplied unsafe candidate is quarantined with original Git blob bytes', () => {
  assert.equal(existsSync(new URL('supabase/migrations/20261203090000_shared_access_hardening.sql', root)), false);
  // Match Git's repository blob, independent of Windows checkout CRLF filters.
  const bytes = Buffer.from(read('supabase/drafts/shared-access-review/original_20261203090000_shared_access_hardening.sql').replace(/\r\n/g, '\n'));
  const hash = createHash('sha1').update(`blob ${bytes.length}\0`).update(bytes).digest('hex');
  assert.equal(hash, '3c57f459ec039ff7c0300fd7d7113ee78b173da7');
});
test('draft requires local opt-in and is transactional', () => {
  assert.match(draft, /current_setting\('smarthatch.disposable_local_review'/);
  assert.match(draft, /\nbegin;/);
  assert.match(draft, /\ncommit;/);
});
test('table, column and sequence ACLs include PUBLIC and both client roles', () => {
  assert.match(draft, /revoke all privileges on table .* from public, anon, authenticated/);
  assert.match(draft, /revoke select \(%I\), insert \(%I\), update \(%I\), references \(%I\)/);
  assert.match(draft, /revoke all privileges on sequence/);
});
test('identity uses authoritative Auth row and confirmed non-anonymous account', () => {
  assert.match(draft, /u.email_confirmed_at is not null/);
  assert.match(draft, /u.is_anonymous is false/);
  assert.match(draft, /m.accepted_at is not null/);
});
test('containment grants no writes, lifecycle changes, owner assignment or claims', () => {
  const sql = draft.replace(/--[^\n]*/g, '');
  assert.doesNotMatch(sql, /\bgrant\s+(insert|update|delete|all)\b/i);
  assert.doesNotMatch(sql, /\b(update|delete from|insert into)\s+public\./i);
  assert.doesNotMatch(sql, /create.*function public.incubation_claim/i);
  assert.match(sql, /ownership_mirror_conflict_requires_review/);
});
test('all RPCs disabled rather than claiming incomplete helper wiring repaired', () => {
  assert.match(draft, /p.proname like 'shared\\_%'/);
  assert.match(draft, /revoke all privileges on function %s from public, anon, authenticated/);
  assert.doesNotMatch(draft, /grant execute on function public.shared_/);
});
test('runner refuses remote engines and uses isolated cached image without pulls', () => {
  assert.match(runner, /process.env.DOCKER_HOST/);
  assert.match(runner, /process.env.DOCKER_CONTEXT/);
  assert.match(runner, /'--network', 'none'/);
  assert.match(runner, /'image', 'inspect', 'postgres:17'/);
  assert.doesNotMatch(runner, /'pull'|'--publish'|'--mount'|'--volume'/);
  assert.match(runner, /'ON_ERROR_STOP=1'/);
});
test('SQL harness never replays remote_schema or original hardening', () => {
  assert.doesNotMatch(runner, /remote_schema|original_20261203090000/);
  assert.match(runner, /shared_access_assertions.sql/);
});
