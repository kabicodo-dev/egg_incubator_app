-- ============================================================================
-- Seed approved species presets + TEST admin bootstrap
-- ============================================================================
-- STATUS: Local repository content only. NOT applied to TEST or MAIN by this
--         change and not deployed.
--
-- WHY
--   A verified read-only TEST preflight (2026-12-10) found incubator_presets
--   exists but has ZERO rows. The device settings read falls back to this
--   catalog, so an empty catalog means settings_source = 'none'. This seed
--   restores the three approved species profiles.
--
-- SOURCES (no invented values)
--   * lib/controllers/incubator_controller.dart — default profiles:
--     Chicken hatchDay 21, Duck 28, Quail 18; eggTurnInterval 4 hours.
--   * lib/models/species_data.dart + test/species_lockdown_guidance_test.dart —
--     approved 1-based lockdown guidance: Chicken "Day 18 of 21",
--     Duck "Day 25 of 28", Quail "Day 14–15 of 18".
--   * Target values supplied for this backend task: Chicken 37.5/55,
--     Duck 37.5/65, Quail 37.5/58. Quail's approved duration is 18 days.
--   * Quail lockdown uses 15 (the upper end of the approved "Day 14–15"
--     range and the controller's lockdownStartDay) rather than guessing
--     mid-range.
--
-- IDEMPOTENT
--   Presets use ON CONFLICT on the case-insensitive key DO NOTHING, so an
--   existing catalog row is never overwritten. The admin bootstrap uses
--   ON CONFLICT (user_id) DO NOTHING, so a revoked grant is not silently
--   restored. Both statements are safe to re-run.
--
-- ADMIN BOOTSTRAP
--   The TEST operator account is owner-supplied:
--   4520064b-d0ee-4b0b-8547-a0150a5df7cf (admin@gmail.com), scope
--   'operations'. The insert is conditional on that auth.users row existing,
--   so a fresh/disposable database without the account is unaffected. This is
--   a TEST bootstrap, not an app default, and no email or credential is read
--   or stored here. Production grants require a separate reviewed process.
--
-- ROLLBACK (manual, emergency only)
--   delete from public.incubation_admin_users
--    where user_id = '4520064b-d0ee-4b0b-8547-a0150a5df7cf'
--      and scope = 'operations';
--   delete from public.incubator_presets
--    where lower(btrim(egg_type)) in ('chicken', 'duck', 'quail');
--   Only do this on a disposable/local target; TEST rows may have been edited.
-- ============================================================================

begin;

do $guard$
begin
  if to_regclass('public.incubator_presets') is null
     or to_regclass('public.incubation_admin_users') is null then
    raise exception
      'catalog seed requires 20261210090000_incubation_admin_catalog.sql.';
  end if;

  if to_regclass('public.incubator_presets_egg_type_uidx') is null then
    raise exception
      'catalog seed requires the case-insensitive preset index from 20261210090000.';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'incubator_presets'
      and column_name in ('turning_interval_hours', 'lockdown_day')
    group by table_name
    having count(*) = 2
  ) then
    raise exception
      'catalog seed requires incubator_presets.turning_interval_hours and lockdown_day.';
  end if;
end
$guard$;

insert into public.incubator_presets (
  egg_type,
  target_temperature,
  target_humidity,
  incubation_days,
  turning_interval_hours,
  lockdown_day
) values
  ('Chicken', 37.5, 55, 21, 4, 18),
  ('Duck',    37.5, 65, 28, 4, 25),
  ('Quail',   37.5, 58, 18, 4, 15)
on conflict (lower(btrim(egg_type))) do nothing;

-- TEST-only operator bootstrap. The auth account must already exist; no
-- account, email or credential is created by this migration.
insert into public.incubation_admin_users (user_id, scope, granted_by, granted_at)
select u.id, 'operations', null, now()
from auth.users u
where u.id = '4520064b-d0ee-4b0b-8547-a0150a5df7cf'
  and lower(btrim(coalesce(u.email, ''))) = 'admin@gmail.com'
on conflict (user_id) do nothing;

notify pgrst, 'reload schema';

commit;
