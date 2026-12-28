-- LOCAL REVIEW ONLY. Separate emergency restriction candidate, NOT reversal.
-- Requires separate hosted incident approval; never restores open legacy access.
begin;
do $$
declare t text; c record; f record; seq text;
begin
    if current_setting('smarthatch.disposable_local_review',true) is distinct from 'yes' then
        raise exception 'disposable_local_review_required';
    end if;
    foreach t in array array[
        'incubator_sessions','active_settings','sensor_readings',
        'incubation_ownership','incubation_memberships','incubation_results',
        'incubation_notifications','incubation_access_audit',
        'incubation_batch_settings','incubation_batch_readings'
    ] loop
        if to_regclass('public.'||t) is null then continue; end if;
        execute format('revoke all on table public.%I from public, anon, authenticated',t);
        for c in select attname from pg_attribute where attrelid=to_regclass('public.'||t)
            and attnum>0 and not attisdropped loop
            execute format(
                'revoke select (%I), insert (%I), update (%I), references (%I) on public.%I from public, anon, authenticated',
                c.attname,c.attname,c.attname,c.attname,t);
            seq := pg_get_serial_sequence('public.'||t,c.attname);
            if seq is not null then
                execute format('revoke all on sequence %s from public, anon, authenticated',seq);
            end if;
        end loop;
    end loop;
    for f in select p.oid::regprocedure as signature
        from pg_proc p join pg_namespace n on n.oid=p.pronamespace
        where n.nspname='public' and
            (p.proname like 'shared\_%' escape '\'
             or p.proname like 'incubation\_%' escape '\') loop
        execute format('revoke all on function %s from public, anon, authenticated',f.signature);
    end loop;
end;
$$;
-- Leave data, owner bindings, results, audit, index, policies and definitions.
-- No DROP, TRUNCATE, DELETE, Auth mutation, assignment or physical command.
commit;
