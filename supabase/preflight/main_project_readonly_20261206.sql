-- BOUNDED READ-ONLY PREFLIGHT, not a migration or deployment.
-- Intended dashboard target: egg incubator / suopuhgtwyqkpupzvdng.
-- Verify the dashboard URL before execution. Do not execute in another project.
-- No account/record values, keys, function bodies or raw policy expressions.
-- reltuples is an estimate, not a verified exact record count.
begin transaction read only;

select jsonb_build_object(
  'preflight_version', 1,
  'database', current_database(),
  'server_version', current_setting('server_version'),
  'database_timezone', current_setting('TimeZone'),
  'public_relations', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'name', c.relname,
      'kind', c.relkind,
      'rls_enabled', c.relrowsecurity,
      'rls_forced', c.relforcerowsecurity,
      'approximate_rows', c.reltuples::bigint
    ) order by c.relname), '[]'::jsonb)
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm')
  ),
  'public_columns', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', table_name, 'column', column_name,
      'position', ordinal_position, 'type', data_type,
      'udt', udt_name, 'nullable', is_nullable,
      'has_default', column_default is not null,
      'identity', is_identity, 'identity_generation', identity_generation
    ) order by table_name, ordinal_position), '[]'::jsonb)
    from information_schema.columns where table_schema = 'public'
  ),
  'public_constraints', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', c.relname, 'name', k.conname, 'kind', k.contype,
      'validated', k.convalidated,
      'definition_md5', md5(pg_catalog.pg_get_constraintdef(k.oid))
    ) order by c.relname, k.conname), '[]'::jsonb)
    from pg_catalog.pg_constraint k
    join pg_catalog.pg_class c on c.oid = k.conrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
  ),
  'public_indexes', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', t.relname, 'name', x.relname,
      'unique', i.indisunique, 'primary', i.indisprimary,
      'valid', i.indisvalid, 'partial', i.indpred is not null,
      'definition_md5', md5(pg_catalog.pg_get_indexdef(i.indexrelid))
    ) order by t.relname, x.relname), '[]'::jsonb)
    from pg_catalog.pg_index i
    join pg_catalog.pg_class t on t.oid = i.indrelid
    join pg_catalog.pg_class x on x.oid = i.indexrelid
    join pg_catalog.pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
  ),
  'public_policies', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', tablename, 'name', policyname, 'roles', roles,
      'command', cmd, 'permissive', permissive,
      'has_using', qual is not null, 'has_check', with_check is not null,
      'using_md5', md5(qual), 'check_md5', md5(with_check)
    ) order by tablename, policyname), '[]'::jsonb)
    from pg_catalog.pg_policies where schemaname = 'public'
  ),
  'public_client_table_grants', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', table_name, 'grantee', grantee,
      'privilege', privilege_type, 'grantable', is_grantable
    ) order by table_name, grantee, privilege_type), '[]'::jsonb)
    from information_schema.table_privileges
    where table_schema = 'public' and grantee in ('PUBLIC', 'anon', 'authenticated')
  ),
  'public_client_column_grants', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', table_name, 'column', column_name,
      'grantee', grantee, 'privilege', privilege_type
    ) order by table_name, column_name, grantee, privilege_type), '[]'::jsonb)
    from information_schema.column_privileges
    where table_schema = 'public' and grantee in ('PUBLIC', 'anon', 'authenticated')
  ),
  'public_functions', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'name', p.proname,
      'arguments', pg_catalog.pg_get_function_identity_arguments(p.oid),
      'returns', pg_catalog.pg_get_function_result(p.oid),
      'security_definer', p.prosecdef, 'volatility', p.provolatile,
      'source_md5', md5(p.prosrc)
    ) order by p.proname, p.oid), '[]'::jsonb)
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prokind in ('f', 'p')
  ),
  'public_triggers', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'table', c.relname, 'name', t.tgname,
      'enabled', t.tgenabled, 'function', p.proname
    ) order by c.relname, t.tgname), '[]'::jsonb)
    from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    join pg_catalog.pg_proc p on p.oid = t.tgfoid
    where n.nspname = 'public' and not t.tgisinternal
  ),
  'migration_ledger_exists', exists (
    select 1 from information_schema.tables
    where table_schema = 'supabase_migrations' and table_name = 'schema_migrations'
  )
) as read_only_preflight;

rollback;
