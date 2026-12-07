import { test } from 'node:test';
import assert from 'node:assert/strict';
import { assemble, manifest, source } from '../../supabase/drafts/main-rollout-review/assemble.mjs';

test('candidate is deterministic, atomic, locally guarded and excludes unsafe history', () => {
  const sql = assemble();
  assert.equal(manifest().candidate.sha256, manifest().candidate.sha256);
  assert.equal((sql.match(/^begin;$/gm) ?? []).length, 1);
  assert.equal((sql.match(/^commit;$/gm) ?? []).length, 1);
  assert.ok(sql.includes('disposable_local_review_required'));
  assert.ok(!sql.includes('create or replace function public.shared_invite_monitor') ||
    sql.indexOf('create or replace function public.shared_invite_monitor') > sql.indexOf('SOURCE supabase/drafts/shared-access-review/batch_access.sql'));
  assert.doesNotMatch(sql, /CREATE EXTENSION|ALTER PUBLICATION|ALTER DEFAULT PRIVILEGES|Allow all for authenticated users|Anyone can insert/i);
  assert.doesNotMatch(sql, /20260929|original_20261203090000/);
  assert.equal(manifest().inputs.length, 7);
  const pinned = JSON.parse(source('supabase/drafts/main-rollout-review/MANIFEST.json'));
  assert.deepEqual(manifest(), pinned);
  assert.ok(source('supabase/drafts/main-rollout-review/finalize.sql').includes('revoke select'));
});
