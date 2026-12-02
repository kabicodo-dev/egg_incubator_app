-- LOCAL CANDIDATE ONLY: not deployed. Review and test on smarthatch-test first.
-- Addresses parts of #51 and #52, not account authorization (#48/#56).
-- No records are deleted, consolidated, or rewritten. If duplicate settings
-- exist, index creation aborts the transaction for separate operator review.
begin;

create unique index active_settings_singleton
  on public.active_settings ((true));

-- A trigger also protects against clients bypassing Flutter's status filter.
-- This intentionally freezes completed rows, including privileged maintenance.
-- Any future correction procedure requires separate review.
create function public.protect_completed_incubator_session()
returns trigger
language plpgsql
set search_path = pg_catalog
as $$
begin
  if old.status = 'Completed' then
    raise exception 'Completed incubation records are immutable'
      using errcode = '42501';
  end if;
  if new.status = 'Completed' and old.status is distinct from 'Active' then
    raise exception 'Only Active incubation records can be completed'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.protect_completed_incubator_session() from public;

create trigger protect_completed_incubator_session
before update on public.incubator_sessions
for each row execute function public.protect_completed_incubator_session();

-- Deny client ingestion until a trusted writer is approved and implemented.
-- SELECT remains unchanged. Never put a service-role key in Flutter/Arduino.
drop policy if exists "Anyone can insert sensor readings"
  on public.sensor_readings;
revoke insert on public.sensor_readings from anon, authenticated;
revoke all on sequence public.sensor_readings_id_seq from anon, authenticated;

commit;
