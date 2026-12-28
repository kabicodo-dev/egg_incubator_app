-- Close a gap outside containment's preset scope: independent column/sequence
-- privileges survive a table-level REVOKE. Preserve the three preset rows.
do $$
declare c record; seq text; p record;
begin
    for c in select attname from pg_attribute
        where attrelid='public.incubator_presets'::regclass
          and attnum>0 and not attisdropped loop
        execute format(
            'revoke select (%I), insert (%I), update (%I), references (%I) on public.incubator_presets from public, anon, authenticated',
            c.attname,c.attname,c.attname,c.attname);
        seq := pg_get_serial_sequence('public.incubator_presets',c.attname);
        if seq is not null then
            execute format('revoke all on sequence %s from public, anon, authenticated',seq);
        end if;
    end loop;
    for p in select policyname from pg_policies
        where schemaname='public' and tablename='incubator_presets' loop
        execute format('drop policy %I on public.incubator_presets',p.policyname);
    end loop;
end;
$$;
alter table public.incubator_presets enable row level security;
create policy main_reference_presets_read on public.incubator_presets
for select to anon, authenticated using (true);
-- No data changes, claims, new sessions, migration-ledger repair or ingestion.
