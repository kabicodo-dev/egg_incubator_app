// Invoked only against a disposable local server created by one of our runners.
import { spawn } from 'node:child_process';
import assert from 'node:assert/strict';

export async function checkConcurrentBatchAccess(container, executeSql) {
  const sql = executeSql ?? (statement => new Promise((resolve, reject) => {
    const child = spawn('docker', ['exec', '-i', container, 'psql', '-X', '-U',
      'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1'], {
      timeout: 30000, stdio: ['pipe', 'pipe', 'pipe'],
    });
    let stdout = '', stderr = '';
    child.stdout.on('data', data => { stdout += data; });
    child.stderr.on('data', data => { stderr += data; });
    child.on('error', reject);
    child.on('close', code => resolve({ code, stdout, stderr }));
    child.stdin.on('error', reject);
    child.stdin.end(statement);
  }));
  const mustPass = async statement => {
    const result = await sql(statement);
    assert.equal(result.code, 0, result.stderr);
  };
  await mustPass(`
    select set_config('request.jwt.claims','{}',false);
    insert into public.incubator_sessions(id,egg_type,status,egg_quantity,owner_user_id)
    values (201,'Chicken','Completed',12,'00000000-0000-0000-0000-000000000001'),
           (202,'Chicken','Active',12,'00000000-0000-0000-0000-000000000001');
    insert into public.incubation_memberships(session_id,invitee_email,invited_by,user_id,status,accepted_at)
    values (202,'monitor@example.invalid','00000000-0000-0000-0000-000000000001',
            '00000000-0000-0000-0000-000000000002','active',now());
    set role authenticated;
    select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
    select public.shared_invite_monitor(201,'race-a@example.invalid');
    select public.shared_invite_monitor(201,'race-b@example.invalid');
    select public.shared_invite_monitor(201,'race-c@example.invalid');
    select public.shared_invite_monitor(201,'race-d@example.invalid');
  `);
  const race = async (statements, subject, expectedError) => {
    // Winner holds the transaction/session lock briefly so another connection
    // can contend. Only the disposable server executes this bounded sleep.
    const results = await Promise.all(statements.map(statement => sql(`
      begin;
      set local role authenticated;
      select set_config('request.jwt.claims','{"sub":"${subject}"}',true);
      ${statement};
      select pg_sleep(0.5);
      commit;
    `)));
    assert.equal(results.filter(result => result.code === 0).length, 1,
      `expected exactly one race winner: ${JSON.stringify(results)}`);
    const loser = results.find(result => result.code !== 0);
    assert.ok(loser.stderr.includes(expectedError), loser.stderr);
  };
  await race([
    "select public.shared_invite_monitor(201,'race-e@example.invalid')",
    "select public.shared_invite_monitor(201,'race-f@example.invalid')",
  ], '00000000-0000-0000-0000-000000000001', 'monitor_limit_reached');
  await mustPass(`
    select public.test_assert((select count(*) from public.incubation_memberships
      where session_id=201 and (status='active' or (status='pending' and expires_at>now())))=5,'concurrent cap');
  `);
  await race([
    'select public.shared_submit_result(202,6)',
    'select public.shared_submit_result(202,7)',
  ], '00000000-0000-0000-0000-000000000002', 'open_result_exists');
  await race([
    "select public.shared_review_result((select id from public.incubation_results where session_id=202),true,null)",
    "select public.shared_review_result((select id from public.incubation_results where session_id=202),true,null)",
  ], '00000000-0000-0000-0000-000000000001', 'invalid_state');
  await mustPass(`
    select public.test_assert((select count(*) from public.incubation_results where session_id=202)=1,'one concurrent result');
    select public.test_assert((select status from public.incubator_sessions where id=202)='Completed','concurrent cloud completion');
    select public.test_assert((select count(*) from public.incubation_access_audit where session_id=202 and action='approve')=1,'one approval audit');
    select set_config('request.jwt.claims','{}',false);
    insert into public.incubator_sessions(id,egg_type,status,egg_quantity,owner_user_id)
    values (203,'Chicken','Active',12,'00000000-0000-0000-0000-000000000001');
    set role authenticated;
    select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
    select public.shared_submit_result(203,0);
    select public.test_assert((select status='Completed' and eggs_hatched=0 from public.incubator_sessions where id=203),'owner final immediately, zero valid');
  `);
  console.log('PASS: disposable concurrent cap, provisional result and approval checks');
}
