// Actual disposable SQL envelopes consumed by the real browser decoder.
// Sequential PostgreSQL/WASM only: no hosted Auth, HTTP, device or concurrency proof.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isAbsolute, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import vm from 'node:vm';

const args = process.argv.slice(2);
if (args.length !== 3 || args[0] !== '--run-disposable-local' ||
    args[1] !== '--runtime' || !isAbsolute(args[2]) || args[2].startsWith('\\\\')) {
  throw Error('Use --run-disposable-local --runtime <reviewed local PGlite package>');
}
const manifest = JSON.parse(readFileSync(join(args[2], 'package.json'), 'utf8'));
assert.equal(manifest.name, '@electric-sql/pglite');
assert.equal(manifest.version, '0.3.14');
const { PGlite } = await import(pathToFileURL(join(args[2], 'dist', 'index.js')).href);
const db = new PGlite();
const root = new URL('../../', import.meta.url);
const source = path => readFileSync(new URL(path, root), 'utf8');
const context = vm.createContext({});
vm.runInContext(source('design-concepts/smarthatch/workspace-contract.js') +
  '\nglobalThis.contract=SharedWorkspaceContract;', context);
const decoder = context.contract;
vm.runInContext(source('design-concepts/smarthatch/real-workspace.js') +
  '\nglobalThis.workspaceFactory=RealWorkspace;', context);
const owner = '00000000-0000-0000-0000-000000000001';
const monitor = '00000000-0000-0000-0000-000000000002';
const stranger = '00000000-0000-0000-0000-000000000003';
const auth = {
  accountId: null,
  status: 'signedIn',
  accountRevision: 0,
  subscribe: () => () => {},
  data: {
    getWorkspace: () => value('select public.shared_get_workspace() as value'),
    getSession: id => value('select public.shared_get_session($1::bigint) as value', [id]),
    listNotifications: () => value('select public.shared_list_notifications(50) as value'),
    listAccess: id => value('select public.shared_list_access($1::bigint) as value', [id]),
    listAccessHistory: id => value('select public.shared_list_access_history($1::bigint) as value', [id]),
    reviewResult: (id, approve, note) => value(
      'select public.shared_review_result($1::uuid,$2::boolean,$3::text) as value',
      [id, approve, note ?? null]),
  },
};
const port = decoder.createPort(auth);
async function identity(uid) {
  await db.exec('reset role; set role authenticated;');
  await db.query("select set_config('request.jwt.claims',$1,false)", [
    JSON.stringify({ sub: uid }),
  ]);
  auth.accountId = uid;
  auth.accountRevision++;
}
async function value(sql, params = []) {
  const { rows } = await db.query(sql, params);
  return rows[0].value;
}
async function workspace(uid) {
  await identity(uid);
  return port.getWorkspace();
}
async function detail(id) {
  return port.getSession(id);
}
try {
  assert.match((await db.query('select version() as version')).rows[0].version,
    /^PostgreSQL 17\./);
  for (const path of [
    'test/backend/sql/shared_access_fixture.sql',
    'supabase/migrations/20261107120000_shared_incubation_access.sql',
    'test/backend/sql/shared_access_seed.sql',
    'supabase/drafts/shared-access-review/containment.sql',
    'supabase/drafts/shared-access-review/batch_access.sql',
    'supabase/drafts/shared-access-review/workspace_read.sql',
    'supabase/drafts/shared-access-review/access_history_read.sql',
  ]) await db.exec(source(path));

  let records = await workspace(owner);
  assert.equal(records.canManageOwned, true);
  assert.equal(records.records.length, 1);
  assert.equal(records.records[0].id, '1');
  records = await workspace(monitor);
  assert.equal(records.canManageOwned, false);
  assert.equal(records.records[0].canManage, false);
  assert.equal((await workspace(stranger)).records.length, 0);

  await identity(monitor);
  await value('select public.shared_submit_result(1,8) as value');
  let record = await detail('1');
  assert.equal(record.statusText, 'Waiting for owner confirmation');
  assert.equal(record.results[0].eggs_hatched, 8);
  const resultId = record.results[0].id;
  const inbox = await workspace(owner);
  const pending = inbox.notifications.find(n => n.resultId === resultId);
  assert.ok(pending);
  assert.equal(pending.sessionId, '1');
  assert.equal(pending.canReview, true);
  record = await detail('1');
  assert.equal(record.canReview, true);
  const views = [];
  const controller = context.workspaceFactory.create({
    auth, port, show: view => views.push(view),
  });
  await controller.open('notifications');
  await controller.openNotification(pending.id, true);
  assert.equal(views.at(-1).detail.id, '1');
  assert.equal(views.at(-1).reviewTarget.resultId, resultId);
  assert.equal(views.at(-1).historyStatus, 'ready');
  await controller.perform('review', { id: resultId, approve: true });
  assert.equal(views.at(-1).state, 'ready');
  assert.match(views.at(-1).message, /Saved change confirmed/);
  await controller.loadHistory();
  assert.ok(views.at(-1).history.some(e => e.action === 'approve'));
  assert.ok(!context.workspaceFactory.render(views.at(-1)).includes(owner));
  controller.dispose();
  record = await detail('1');
  assert.equal(record.results[0].status, 'approved');
  assert.equal(record.canSubmit, false);

  const largeId = '9007199254740993';
  await db.exec('reset role;');
  await db.query(`insert into public.incubator_sessions
    (id,egg_type,status,egg_quantity,owner_user_id,start_date)
    values ($1::bigint,'Chicken','Active',12,$2::uuid,'2026-10-26 08:00:00')`,
  [largeId, owner]);
  records = await workspace(owner);
  assert.ok(records.records.some(r => r.id === largeId));
  record = await detail(largeId);
  assert.equal(record.reportedStart, '2026-10-26T08:00:00');
  assert.equal(record.id, largeId);
  await value("select public.shared_save_batch_settings($1::bigint,37.5,55,21) as value", [largeId]);
  record = await detail(largeId);
  assert.equal(record.settings.session_id, largeId);
  assert.equal(record.settings.target_temperature, 37.5);
  const access = await port.listAccess(largeId);
  assert.equal(access.session_id, largeId);
  assert.ok((await port.listAccessHistory(largeId)).some(e =>
    e.session_id === largeId && e.action === 'batch_settings_saved'));

  const invite = await value(
    "select public.shared_invite_monitor($1::bigint,'monitor@example.invalid') as value", [largeId]);
  records = await workspace(monitor);
  assert.ok(records.invitations.some(i => i.sessionId === largeId && i.canAccept));
  await value('select public.shared_accept_invitation($1::uuid) as value',
    [invite.membership.id]);
  record = await detail(largeId);
  assert.equal(record.role, 'monitor');
  assert.equal(record.canManage, false);
  assert.equal(record.canReview, false);
  await assert.rejects(port.listAccessHistory(largeId), /not_authorized/);

  await identity(owner);
  await value('select public.shared_revoke_monitor($1::uuid) as value',
    [invite.membership.id]);
  records = await workspace(monitor);
  assert.ok(!records.records.some(r => r.id === largeId));
  await assert.rejects(detail(largeId), /not_authorized/);
  console.log('PASS: real SQL -> browser port/controller: owner/monitor scope, notification review/readback, private history, exact bigint, settings, invite/accept/revoke.');
  console.log('NOT RUN: independent connections, hosted Auth/email/PostgREST, Android/native/hardware.');
} finally {
  await db.close();
}
