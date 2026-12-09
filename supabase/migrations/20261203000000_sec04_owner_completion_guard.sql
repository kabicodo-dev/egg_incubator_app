-- ============================================================================
-- SEC-04 / #51 — Owner-only completion guard + immutable completion fields
-- ============================================================================
-- STATUS: PENDING until applied to TEST. MAIN is NOT a target of this file.
--
-- TARGET / PREREQUISITE
--   The owner-based authorization model (SHARE-01) must already exist:
--   public.incubation_ownership and public.incubation_is_owner(bigint).
--   This is the smarthatch-test model. MAIN still uses the legacy anonymous
--   profile and must not run this migration.
--
-- WHY
--   On TEST the only session UPDATE policy is
--       incubator_sessions_update_owner
--       USING (incubation_is_owner(id)) WITH CHECK (incubation_is_owner(id))
--   which lets the owner rewrite any column on any row, including
--   egg_type/egg_quantity/start_date/temperature, reactivate a Completed
--   batch, or DELETE the batch. #51 requires:
--     * only the verified owner may complete a batch;
--     * only an Active -> Completed transition is allowed by a direct UPDATE;
--     * the immutable batch facts (species, egg count, start date, temperature)
--       cannot be rewritten during completion;
--     * no client DELETE.
--
-- EFFECTS
--   1. Drop the permissive owner UPDATE policy.
--   2. Create one owner-only UPDATE policy:
--        USING (incubation_is_owner(id) AND status = 'Active')
--        WITH CHECK (incubation_is_owner(id) AND status = 'Completed')
--   3. Drop the owner DELETE policy and revoke DELETE/TRUNCATE from clients.
--   4. Revoke table-wide UPDATE and grant column-level UPDATE only on
--        status, end_date, eggs_hatched   (exactly what completeSession writes)
--      to authenticated. anon receives no UPDATE or SELECT on this table.
--   5. Create the active_settings singleton index (#51 Proposal 2) if absent.
--      TEST did not have it.
--
-- SERVER-SIDE APPROVAL PATH
--   shared_submit_result / shared_review_result are SECURITY DEFINER and run
--   as the database owner, so they are intentionally unaffected by the client
--   column grants. Owner approval still completes the batch through those RPCs.
--
-- ROLLBACK (manual, emergency only)
--   DROP POLICY IF EXISTS "incubator_sessions_complete_owner" ON public.incubator_sessions;
--   CREATE POLICY "incubator_sessions_update_owner" ON public.incubator_sessions
--     FOR UPDATE TO authenticated
--     USING (public.incubation_is_owner(id))
--     WITH CHECK (public.incubation_is_owner(id));
--   GRANT UPDATE ON public.incubator_sessions TO authenticated;
--   DROP INDEX IF EXISTS public.active_settings_singleton;
-- ============================================================================

-- Fail closed instead of silently weakening MAIN or a partial environment.
do $guard$
begin
  if to_regprocedure('public.incubation_is_owner(bigint)') is null then
    raise exception
      'SEC-04 owner completion guard requires public.incubation_is_owner(bigint). Apply the SHARE-01 baseline to TEST first; do not run this on MAIN.';
  end if;
end
$guard$;

-- ---------------------------------------------------------------------------
-- Session completion policy: owner + Active -> Completed only
-- ---------------------------------------------------------------------------
drop policy if exists "incubator_sessions_update_owner" on public.incubator_sessions;
drop policy if exists "Only complete active sessions" on public.incubator_sessions;
drop policy if exists "Anyone can update sessions" on public.incubator_sessions;
drop policy if exists "Allow all for authenticated users" on public.incubator_sessions;
drop policy if exists "incubator_sessions_delete_owner" on public.incubator_sessions;

create policy "incubator_sessions_complete_owner"
  on public.incubator_sessions
  for update
  to authenticated
  using (public.incubation_is_owner(id) and status = 'Active')
  with check (public.incubation_is_owner(id) and status = 'Completed');

-- ---------------------------------------------------------------------------
-- No client DELETE, and no table-wide UPDATE
-- ---------------------------------------------------------------------------
revoke delete, truncate, references, trigger
  on public.incubator_sessions from anon, authenticated;

revoke update on public.incubator_sessions from anon, authenticated;
grant update (status, end_date, eggs_hatched)
  on public.incubator_sessions to authenticated;

revoke all on public.incubator_sessions from anon;
grant select, insert on public.incubator_sessions to authenticated;

-- ---------------------------------------------------------------------------
-- active_settings singleton (#51 Proposal 2)
-- ---------------------------------------------------------------------------
create unique index if not exists active_settings_singleton
  on public.active_settings ((1));
