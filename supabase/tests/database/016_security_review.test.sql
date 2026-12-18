-- pgTAP checks across the whole database (M15 security review). They fail
-- when a later change forgets a rule that every table and function must keep.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(10);

-- Tables: row level security on, and no direct grants to client roles.
select is(
  array(select n.nspname || '.' || c.relname
        from pg_class c join pg_namespace n on n.oid = c.relnamespace
        where n.nspname in ('core', 'audit', 'public') and c.relkind in ('r', 'p')
          and not c.relrowsecurity
          and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype = 'e')
        order by 1),
  '{}'::text[], 'every table has row level security on');

select is(
  array(select distinct g.table_schema || '.' || g.table_name || ' to ' || g.grantee
        from information_schema.role_table_grants g
        where g.table_schema in ('core', 'audit')
          and g.grantee in ('anon', 'authenticated', 'PUBLIC')
        order by 1),
  '{}'::text[], 'client roles have no direct rights on any table');

select is(
  array(select v.schemaname || '.' || v.viewname from pg_views v
        where v.schemaname in ('core', 'audit', 'public') order by 1),
  '{}'::text[], 'there are no views that could bypass row level security');

-- Schemas: only the API schema is open to signed-out callers; the audit log
-- is reachable only through functions.
select ok(not has_schema_privilege('anon', 'core', 'usage') and not has_schema_privilege('anon', 'audit', 'usage'),
  'signed-out callers cannot reach the core or audit schema');
select ok(not has_schema_privilege('authenticated', 'audit', 'usage'),
  'signed-in callers cannot reach the audit schema directly');

-- Functions.
select is(
  array(select p.oid::regprocedure::text
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname in ('public', 'core', 'audit') and p.prosecdef
          and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')
          and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        order by 1),
  '{}'::text[], 'every SECURITY DEFINER function fixes its search_path');

select is(
  array(select p.oid::regprocedure::text
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and has_function_privilege('anon', p.oid, 'execute')
          and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        order by 1),
  '{}'::text[], 'signed-out callers cannot run any app function');

select is(
  array(select p.oid::regprocedure::text
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public' and not p.prosecdef
          and p.prokind = 'f'
          and has_function_privilege('authenticated', p.oid, 'execute')
          and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        order by 1),
  '{}'::text[], 'every app function checks permissions itself (SECURITY DEFINER, no table rights needed)');

-- Storage.
select is(
  array(select b.id from storage.buckets b where b.public order by 1),
  '{}'::text[], 'every storage bucket is private');

-- Every business table is audited by its trigger, except reference lists,
-- staging tables and tables written only by functions that log explicitly.
select is(
  array(select c.relname::text
        from pg_class c join pg_namespace n on n.oid = c.relnamespace
        where n.nspname = 'core' and c.relkind = 'r'
          and c.relname not in ('app_setting', 'consent_text', 'contact_type', 'geo_level',
                                'import_job', 'import_row', 'import_template', 'language',
                                'permission', 'saved_filter', 'deletion_request')
          and not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                          where t.tgrelid = c.oid and p.proname = 'tg_log_change')
        order by 1),
  '{}'::text[], 'every business table writes to the audit log');

select * from finish();
rollback;
