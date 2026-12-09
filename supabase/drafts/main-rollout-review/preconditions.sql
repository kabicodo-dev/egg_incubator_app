-- No hosted execution is authorized by this file or its opt-in flag.
do $$
declare item record; actual text;
begin
    if current_setting('smarthatch.disposable_local_review',true) is distinct from 'yes' then
        raise exception 'disposable_local_review_required';
    end if;
    if exists (select 1 from pg_tables where schemaname='public'
        and tablename not in ('incubator_sessions','active_settings','sensor_readings','incubator_presets')) then
        raise exception 'main_catalog_drift_requires_review';
    end if;
    for item in select * from (values
        ('incubator_sessions','id','bigint'),
        ('incubator_sessions','egg_type','text'),
        ('incubator_sessions','start_date','timestamp without time zone'),
        ('incubator_sessions','status','text'),
        ('incubator_sessions','egg_quantity','integer'),
        ('incubator_sessions','end_date','timestamp with time zone'),
        ('incubator_sessions','eggs_hatched','integer'),
        ('incubator_sessions','temperature','numeric'),
        ('active_settings','id','bigint'),
        ('active_settings','egg_type','text'),
        ('active_settings','target_temperature','numeric'),
        ('active_settings','target_humidity','numeric'),
        ('active_settings','incubation_days','integer'),
        ('sensor_readings','id','bigint'),
        ('sensor_readings','current_temperature','numeric'),
        ('sensor_readings','current_humidity','numeric'),
        ('sensor_readings','recorded_at','timestamp without time zone'),
        ('incubator_presets','id','bigint'),
        ('incubator_presets','egg_type','text'),
        ('incubator_presets','target_temperature','numeric'),
        ('incubator_presets','target_humidity','numeric'),
        ('incubator_presets','incubation_days','integer')
    ) as required(tbl,col,typ) loop
        select format_type(a.atttypid,a.atttypmod) into actual
        from pg_attribute a
        where a.attrelid=to_regclass('public.'||item.tbl)
          and a.attname=item.col and a.attnum>0 and not a.attisdropped;
        if actual is distinct from item.typ then
            raise exception 'main_column_drift: %.%',item.tbl,item.col;
        end if;
    end loop;
    if (select count(*) from information_schema.columns
        where table_schema='public') <> 22 then
        raise exception 'main_extra_columns_require_review';
    end if;
    if exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
        where n.nspname='public') or exists (
        select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid
        join pg_namespace n on n.oid=c.relnamespace
        where n.nspname='public' and not t.tgisinternal) then
        raise exception 'main_function_trigger_drift_requires_review';
    end if;
    -- Require the known semantic guard, independent of its index name.
    if not exists (select 1 from pg_index i
        where i.indrelid='public.incubator_sessions'::regclass
          and i.indisunique and i.indisvalid and i.indisready
          and pg_get_indexdef(i.indexrelid) like '%(status)%'
          and pg_get_expr(i.indpred,i.indrelid) = '(status = ''Active''::text)') then
        raise exception 'single_active_index_requires_review';
    end if;
    if not exists (select 1 from pg_attribute where attrelid='auth.users'::regclass
        and attname='is_anonymous' and atttypid='boolean'::regtype and not attisdropped) then
        raise exception 'auth_catalog_requires_review';
    end if;
end;
$$;
