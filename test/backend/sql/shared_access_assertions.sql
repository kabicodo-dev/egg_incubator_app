-- Catalog assertions include inherited/PUBLIC privileges, not just ACL listings.
do $$
declare
    t text; r text; c record; f record; privilege text;
begin
    foreach r in array array['anon','authenticated'] loop
        for f in select oid from pg_class
            where relnamespace='public'::regnamespace and relkind='S'
              and relname <> 'incubator_presets_id_seq'
        loop
            if has_sequence_privilege(r,f.oid,'USAGE,SELECT,UPDATE') then
                raise exception 'sequence access remains: % %',r,f.oid::regclass;
            end if;
        end loop;
        foreach t in array array[
            'incubator_sessions','active_settings','sensor_readings',
            'incubation_ownership','incubation_memberships','incubation_results',
            'incubation_notifications','incubation_access_audit'
        ] loop
            foreach privilege in array array['INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
                if has_table_privilege(r, 'public.' || t, privilege) then
                    raise exception 'unexpected table privilege: % % %',r,t,privilege;
                end if;
            end loop;
            for c in select attname from pg_attribute
                where attrelid = ('public.' || t)::regclass and attnum > 0 and not attisdropped
            loop
                foreach privilege in array array['INSERT','UPDATE','REFERENCES'] loop
                    if has_column_privilege(r, 'public.' || t,c.attname,privilege) then
                        raise exception 'unexpected column privilege: % % % %',r,t,c.attname,privilege;
                    end if;
                end loop;
            end loop;
        end loop;
        for f in select oid from pg_proc
            where pronamespace = 'public'::regnamespace and proname like 'shared\_%' escape '\'
        loop
            if has_function_privilege(r,f.oid,'EXECUTE') then
                raise exception 'shared RPC remains executable: % %',r,f.oid::regprocedure;
            end if;
        end loop;
    end loop;
end;
$$;

set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001"}',false);
do $$
begin
    if (select count(*) from public.incubator_sessions) <> 1
       or (select count(*) from public.incubation_notifications) <> 1 then
        raise exception 'owner scoped read failed';
    end if;
    begin
        update public.incubator_sessions set owner_user_id = '00000000-0000-0000-0000-000000000003' where id = 1;
        raise exception 'owner spoof UPDATE permitted';
    exception when insufficient_privilege then null;
    end;
    begin
        delete from public.incubator_sessions where id = 1;
        raise exception 'cascade deletion permitted';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.shared_submit_result(1,5);
        raise exception 'unreviewed lifecycle RPC permitted';
    exception when insufficient_privilege then null;
    end;
end;
$$;

select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000002"}',false);
do $$
begin
    if (select count(*) from public.incubator_sessions) <> 1
       or (select count(*) from public.incubation_notifications) <> 0 then
        raise exception 'monitor scoped read failed';
    end if;
    begin
        insert into public.sensor_readings(current_temperature) values (37);
        raise exception 'monitor telemetry write permitted';
    exception when insufficient_privilege then null;
    end;
    begin
        update public.active_settings set incubation_days = 999;
        raise exception 'monitor settings write permitted';
    exception when insufficient_privilege then null;
    end;
end;
$$;

-- Stranger, unverified identity and anonymous Auth identity all see no sessions.
do $$
declare i integer;
begin
    for i in 3..5 loop
        perform set_config('request.jwt.claims',
            jsonb_build_object('sub','00000000-0000-0000-0000-00000000000' || i)::text,false);
        if (select count(*) from public.incubator_sessions) <> 0
           or public.incubation_is_verified_user() is distinct from (i = 3) then
            raise exception 'identity boundary failed: %', i;
        end if;
    end loop;
end;
$$;

reset role;
update public.incubation_memberships set status = 'revoked';
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000002"}',false);
do $$
begin
    if (select count(*) from public.incubator_sessions) <> 0 then
        raise exception 'revocation failed';
    end if;
end;
$$;
reset role;
set role anon;
do $$
begin
    begin
        perform * from public.incubator_sessions;
        raise exception 'anon read permitted';
    exception when insufficient_privilege then null;
    end;
end;
$$;
reset role;
do $$
begin
    if (select count(*) from public.incubator_sessions) <> 2
       or not exists (select 1 from public.incubator_sessions
                      where id=1 and status='Active' and end_date is null and eggs_hatched=0)
       or not exists (select 1 from public.incubator_sessions
                      where id=2 and status='Completed' and eggs_hatched=5 and owner_user_id is null)
       or not exists (select 1 from pg_indexes where indexname='incubator_sessions_single_active') then
        raise exception 'history/lifecycle/index preservation failed';
    end if;
end;
$$;
select 'PASS: disposable containment SQL assertions' as result;
