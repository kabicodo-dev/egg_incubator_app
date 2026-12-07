// Supplemental synthetic-main rehearsal. Never accepts a database URL.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isAbsolute, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { assemble, manifest, source } from '../../supabase/drafts/main-rollout-review/assemble.mjs';
const args = process.argv.slice(2);
if (args.length !== 3 || args[0] !== '--run-disposable-local' ||
    args[1] !== '--runtime' || !isAbsolute(args[2]) || args[2].startsWith('\\\\')) {
  throw new Error('Expected --run-disposable-local --runtime <reviewed local PGlite directory>');
}
const pkg = JSON.parse(readFileSync(join(args[2], 'package.json'), 'utf8'));
assert.equal(pkg.name, '@electric-sql/pglite');
assert.equal(pkg.version, '0.3.14');
const { PGlite } = await import(pathToFileURL(join(args[2], 'dist/index.js')).href);
const db = new PGlite();
const snapshot = async () => (await db.query(`
  select jsonb_build_object(
    'sessions',(select jsonb_agg(to_jsonb(s) - 'owner_user_id' order by id) from public.incubator_sessions s),
    'settings',(select jsonb_agg(to_jsonb(s) order by id) from public.active_settings s),
    'readings',(select jsonb_agg(to_jsonb(s) order by id) from public.sensor_readings s),
    'presets',(select jsonb_agg(to_jsonb(s) order by id) from public.incubator_presets s),
    'auth',(select jsonb_agg(to_jsonb(u) order by id) from auth.users u),
    'index',(select pg_get_indexdef(indexrelid) from pg_index
      where indexrelid='public.incubator_sessions_single_active'::regclass),
    'sequences',(select jsonb_agg(jsonb_build_array(sequencename,last_value) order by sequencename)
      from pg_sequences where schemaname='public' and sequencename in
      ('incubator_sessions_id_seq','active_settings_id_seq','sensor_readings_id_seq','incubator_presets_id_seq'))
  ) as value`)).rows[0].value;
try {
  await db.exec(source('test/backend/sql/shared_access_fixture.sql'));
  // Match aggregate main shape, NOT copied private/hosted rows.
  await db.exec(`delete from public.sensor_readings;
    insert into public.incubator_sessions(id,egg_type,status,egg_quantity,eggs_hatched)
    values(4,'Chicken','Completed',12,8);
    grant update(egg_type) on public.incubator_presets to public;`);
  const before = await snapshot();
  // Guard must roll back even the first DDL when local opt-in is missing.
  await assert.rejects(db.exec(assemble()), /disposable_local_review_required/);
  await db.exec('rollback');
  assert.equal((await db.query("select to_regclass('public.incubation_ownership') as t")).rows[0].t, null);
  await db.exec("set smarthatch.disposable_local_review='yes'");
  // Same-shape but unexpected public function must fail, with no partial schema.
  await db.exec('create function public.drift_fixture() returns integer language sql as $$select 1$$');
  await assert.rejects(db.exec(assemble()), /main_function_trigger_drift_requires_review/);
  await db.exec('rollback; drop function public.drift_fixture()');
  await db.exec(assemble());
  assert.deepEqual(await snapshot(), before);
  assert.equal((await db.query('select count(*)::int as n from public.incubation_ownership')).rows[0].n, 0);
  assert.equal((await db.query('select owner_user_id from public.incubator_sessions where id=4')).rows[0].owner_user_id, null);
  assert.equal((await db.query("select has_column_privilege('anon','public.incubator_presets','egg_type','UPDATE') as p")).rows[0].p, false);
  assert.equal((await db.query("select has_sequence_privilege('anon','public.incubator_presets_id_seq','USAGE') as p")).rows[0].p, false);
  await db.exec(`set role authenticated;
    set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000001","is_anonymous":false}'`);
  const workspace = (await db.query('select public.shared_get_workspace() as w')).rows[0].w;
  assert.deepEqual(workspace.sessions, []);
  await db.exec('reset role');
  // Explicitly synthetic product scenarios AFTER the preservation checkpoint.
  // This does not claim session 4 or authorize provisioning in main.
  await db.exec(`set request.jwt.claims='{}';
    insert into public.incubator_sessions(id,egg_type,status,egg_quantity,owner_user_id)
    values(1,'Chicken','Active',12,'00000000-0000-0000-0000-000000000001');
    set role authenticated;
    set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000001"}'`);
  const invitation = (await db.query("select public.shared_invite_monitor(1,'monitor@example.invalid') as r")).rows[0].r;
  for (let n = 0; n < 4; n++) {
    await db.query(`select public.shared_invite_monitor(1,'slot-${n}@example.invalid')`);
  }
  await assert.rejects(db.query("select public.shared_invite_monitor(1,'sixth@example.invalid')"), /monitor_limit_reached/);
  await db.exec(`set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000002"}'`);
  await db.query('select public.shared_accept_invitation($1)', [invitation.membership.id]);
  await assert.rejects(db.query('select public.shared_save_batch_settings(1,37.5,55,21)'), /not_authorized/);
  await assert.rejects(db.query('select public.shared_submit_result(1,13)'), /invalid_quantity/);
  const provisional = (await db.query('select public.shared_submit_result(1,8) as r')).rows[0].r;
  assert.equal(provisional.status, 'pending_owner_confirmation');
  assert.equal((await db.query('select status from public.incubator_sessions where id=1')).rows[0].status, 'Active');
  await assert.rejects(db.query('select public.shared_review_result($1,true,null)', [provisional.result.id]), /not_authorized/);
  await db.exec(`set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000001"}'`);
  await db.query('select public.shared_review_result($1,false,$2)', [provisional.result.id, 'Check count']);
  await db.exec(`set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000002"}'`);
  const revised = (await db.query('select public.shared_submit_result(1,9) as r')).rows[0].r;
  await db.exec(`set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000001"}'`);
  await db.query('select public.shared_review_result($1,true,null)', [revised.result.id]);
  const completed = (await db.query('select status,eggs_hatched from public.incubator_sessions where id=1')).rows[0];
  assert.deepEqual(completed, { status: 'Completed', eggs_hatched: 9 });
  assert.equal((await db.query('select count(*)::int as n from public.incubation_results where session_id=1')).rows[0].n, 2);
  await db.query('select public.shared_revoke_monitor($1)', [invitation.membership.id]);
  await db.exec(`set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000002"}'`);
  assert.equal((await db.query('select count(*)::int as n from public.incubator_sessions')).rows[0].n, 0);
  await db.exec('reset role');
  assert.equal((await db.query('select owner_user_id from public.incubator_sessions where id=4')).rows[0].owner_user_id, null);
  const beforeRecovery = await snapshot();
  const sharedBefore = (await db.query(`select jsonb_build_object(
    'results',(select jsonb_agg(to_jsonb(r) order by id) from public.incubation_results r),
    'audit',(select jsonb_agg(to_jsonb(r) order by id) from public.incubation_access_audit r),
    'notifications',(select jsonb_agg(to_jsonb(r) order by id) from public.incubation_notifications r)
  ) as v`)).rows[0].v;
  await db.exec(source('supabase/drafts/main-rollout-review/restrictive_recovery.sql'));
  assert.deepEqual(await snapshot(), beforeRecovery);
  const sharedAfter = (await db.query(`select jsonb_build_object(
    'results',(select jsonb_agg(to_jsonb(r) order by id) from public.incubation_results r),
    'audit',(select jsonb_agg(to_jsonb(r) order by id) from public.incubation_access_audit r),
    'notifications',(select jsonb_agg(to_jsonb(r) order by id) from public.incubation_notifications r)
  ) as v`)).rows[0].v;
  assert.deepEqual(sharedAfter, sharedBefore);
  await db.exec(`set role authenticated;
    set request.jwt.claims='{"sub":"00000000-0000-0000-0000-000000000001"}'`);
  await assert.rejects(db.query('select public.shared_get_workspace()'), /permission denied/);
  await assert.rejects(db.query('select * from public.incubator_sessions'), /permission denied/);
  await db.exec('reset role');
  console.log('PASS: guarded atomic candidate on synthetic main; no claims/data/Auth/sequence/index changes; empty account workspace; preset column/sequence cleanup.');
  console.log('PASS: synthetic-only five-slot cap, invitation acceptance, monitor restrictions, quantity bounds, provisional return/resubmit/approval, retained result history and immediate revocation.');
  console.log('PASS: restrictive recovery denies owner table/RPC access and preserves legacy/Auth/index/sequences plus all results/audit/notifications.');
  console.log(JSON.stringify(manifest().candidate));
  console.log('NOT RUN: independent-connection concurrency, hosted/JWT/email/backup restore/native/hardware.');
} finally {
  await db.close();
}
