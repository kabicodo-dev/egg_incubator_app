import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';

const root = new URL('../../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
const draft = read('supabase/drafts/shared-access-review/containment.sql');
const runner = read('test/backend/shared_access_local_sql.mjs');
const batch = read('supabase/drafts/shared-access-review/batch_access.sql');
const workspace = read('supabase/drafts/shared-access-review/workspace_read.sql');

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
test('batch tables reference existing sessions without legacy row updates', () => {
  assert.equal((batch.match(/references public.incubator_sessions\(id\) on delete restrict/g) ?? []).length, 2);
  assert.doesNotMatch(batch, /\b(update|insert into|delete from) public\.(active_settings|sensor_readings)\b/i);
  assert.match(batch, /create table public.incubation_batch_settings/);
  assert.match(batch, /create table public.incubation_batch_readings/);
});
test('new tables have scoped reads only and no telemetry ingestion grants/RPC', () => {
  assert.match(batch, /batch_settings_read[\s\S]*?using \(public.incubation_can_read\(session_id\)\)/);
  assert.match(batch, /batch_readings_read[\s\S]*?using \(public.incubation_can_read\(session_id\)\)/);
  assert.doesNotMatch(batch, /grant (insert|update|delete|all)/i);
  assert.doesNotMatch(batch, /create or replace function public\.\w*(ingest|upload)/);
});
test('every re-enabled RPC uses verified identity at initialization', () => {
  const functions = [...batch.matchAll(/create or replace function public\.(shared_\w+)\([\s\S]*?as \$\$([\s\S]*?)\$\$;/g)];
  assert.equal(functions.length, 9);
  for (const [, name, body] of functions) {
    assert.match(body, /v_uid uuid := public.incubation_require_verified_uid\(\)/, name);
  }
  assert.match(batch, /nine reviewed entrypoints; internal helpers stay private/);
});
test('read/inbox RPCs scope recipients and use the existing Flutter envelopes', () => {
  assert.match(batch, /v_owner or m.user_id=v_uid/);
  assert.match(batch, /'monitor_limit',5,'monitor_count',v_count/);
  assert.match(batch, /recipient_user_id=v_uid/g);
  assert.match(batch, /'notifications',v_items,'unread_count',v_unread/);
  assert.match(batch, /Notification state never approves a result/);
});
test('portable runner creates a new local cluster and ignores inherited PG routing', () => {
  const native = read('test/backend/shared_access_native_sql.mjs');
  assert.match(native, /mkdtempSync/);
  assert.match(native, /key.startsWith\('PG'\)/);
  assert.match(native, /'-h', '127.0.0.1'/);
  assert.match(native, /run\('initdb'/);
  assert.match(native, /'ON_ERROR_STOP=1'/);
  assert.match(native, /'fast', '-w', 'stop'/);
  assert.doesNotMatch(native, /remote_schema|original_20261203090000/);
});
test('approved slot rule ignores expired pending memberships', () => {
  assert.match(batch, /m.status = 'active' or \(m.status = 'pending' and m.expires_at > now\(\)\)/);
  assert.match(batch, /status='pending' and expires_at <= now\(\)/);
  assert.match(batch, /'invitation_expired'/);
});
test('mutation RPCs serialize on session locks and recheck authorization', () => {
  for (const name of ['shared_save_batch_settings', 'shared_invite_monitor', 'shared_revoke_monitor', 'shared_submit_result', 'shared_review_result']) {
    const start = batch.indexOf(`function public.${name}(`);
    const body = batch.slice(start, batch.indexOf('$$;', start));
    assert.match(body, /for update/, name);
    assert.ok((body.match(/not_authorized/g) ?? []).length >= 2, name);
  }
});
test('approval completes cloud only; bounded immutable results and ownership', () => {
  assert.match(batch, /set status='Completed',end_date=coalesce\(end_date,now\(\)\),eggs_hatched=new.eggs_hatched/);
  assert.match(batch, /new.eggs_hatched > v_quantity/);
  assert.match(batch, /result_immutable/);
  assert.match(batch, /ownership_immutable/);
  assert.match(batch, /Cloud lifecycle only/);
});
test('behavioral/concurrency harness retains explicit test coverage', () => {
  const sql = read('test/backend/sql/shared_access_batch_assertions.sql');
  assert.match(sql, /BEHAVIORAL SQL TESTS; actual execution levels/);
  assert.match(sql, /expiry frees slot/);
  assert.match(sql, /legacy history unassigned and unchanged/);
  assert.match(sql, /monitor settings/);
  const concurrency = read('test/backend/shared_access_concurrency.mjs');
  assert.match(concurrency, /Promise.all/);
  assert.match(concurrency, /monitor_limit_reached/);
  assert.match(concurrency, /open_result_exists/);
});
test('workspace draft is a scoped read projection, not admin or lifecycle policy', () => {
  const sql = workspace.replace(/--[^\n]*/g, '');
  assert.match(sql, /disposable_local_review_required/);
  assert.doesNotMatch(sql, /\b(insert into|update|delete from|create table)\b/i);
  assert.match(sql, /'application_admin',false,'can_manage_all_farmers',false/);
  assert.match(sql, /'can_manage_owned_incubations',v_manage_owned/);
  assert.match(sql, /where public.incubation_is_owner\(s.id\)\) into v_manage_owned/);
  assert.match(sql, /'trusted_source_contract_unavailable'/);
  assert.match(sql, /'confirmed_instant',null/);
  assert.match(sql, /'id',v_session.id::text/);
  assert.match(sql, /'session_id',m.session_id::text/);
  assert.match(sql, /'session_id',b.session_id::text/);
  assert.match(sql, /'session_id',r.session_id::text/);
  assert.equal((sql.match(/v_uid uuid := public.incubation_require_verified_uid\(\)/g) ?? []).length, 2);
  assert.match(sql, /if not public.incubation_can_read\(p_session_id\)/);
  assert.match(sql, /revoke all on function public.incubation_workspace_session\(bigint\)/);
  assert.doesNotMatch(sql, /grant execute on function public.incubation_workspace_session/);
});
test('approved monitor membership visibility masks only authorized peer projections', () => {
  assert.match(batch, /'invitee_email','\*\*\*@\*\*\*'/);
  assert.match(batch, /m.status='active' and m.accepted_at is not null and m.role='monitor'/);
  assert.match(batch, /u.email_confirmed_at is not null and u.is_anonymous is false/);
});
test('history draft is opt-in owner-only read projection with closed privacy fields', () => {
  const history = read('supabase/drafts/shared-access-review/access_history_read.sql');
  const sql = history.replace(/--[^\n]*/g, '');
  assert.match(sql, /disposable_local_review_required/);
  assert.match(sql, /v_uid uuid := public.incubation_require_verified_uid\(\)/);
  assert.match(sql, /if not public.incubation_is_owner\(p_session_id\)/);
  assert.match(sql, /'api_version',1,'session_id',p_session_id::text,'events',v_events/);
  assert.match(sql, /'id',a.id::text,'session_id',a.session_id::text/);
  assert.match(sql, /order by a.created_at,a.id/);
  assert.match(sql, /else 'other' end/);
  assert.doesNotMatch(sql, /a\.detail|auth\.users|incubation_can_read/);
  assert.doesNotMatch(sql, /\b(insert into|update\s+public\.|delete from|create table)\b/i);
  assert.match(sql, /revoke all on table public.incubation_access_audit from public, anon, authenticated/);
  assert.match(sql, /revoke select \(%I\), insert \(%I\), update \(%I\), references \(%I\)/);
  assert.match(sql, /revoke all on function public.shared_list_access_history\(bigint\) from public, anon, authenticated/);
  assert.match(sql, /grant execute on function public.shared_list_access_history\(bigint\) to authenticated/);
});
test('notification list and mark consistently emit lossless top-level session IDs', () => {
  for (const name of ['shared_list_notifications', 'shared_mark_notification']) {
    const start = batch.indexOf(`function public.${name}(`);
    const body = batch.slice(start, batch.indexOf('$$;', start));
    assert.match(body, /'session_id',n.session_id::text/, name);
    assert.match(body, /'payload',n.payload/, name);
    assert.match(body, /'type',n.type/, name);
    assert.match(body, /recipient_user_id=v_uid/, name);
    assert.doesNotMatch(body, /'session_id',n.session_id[,)]/, name);
  }
});
test('WASM runner includes history grants/RLS/privacy and notification SQL assertions', () => {
  const wasm = read('test/backend/shared_access_wasm_sql.mjs');
  assert.match(wasm, /shared-access-review\/access_history_read.sql/);
  assert.match(wasm, /sql\/shared_access_history_assertions.sql/);
  const assertions = read('test/backend/sql/shared_access_history_assertions.sql');
  for (const label of ['empty history never fabricated', 'raw audit including detail unavailable',
    'RLS accepted monitor has no audit', 'notification recipients isolated',
    'real result notification keeps durable result reference', 'begin read only;']) {
    assert.ok(assertions.includes(label), label);
  }
});
