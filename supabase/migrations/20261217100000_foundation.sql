-- =============================================================================
-- M1 · Foundation: extensions, schemas, shared helpers
-- See docs/02-database-design.md sections 1 and 5.
-- =============================================================================

-- Extensions live in the `extensions` schema, as Supabase recommends.
create extension if not exists postgis  with schema extensions;
create extension if not exists ltree    with schema extensions;
create extension if not exists pg_trgm  with schema extensions;
create extension if not exists citext   with schema extensions;

-- core  : base tables. NOT exposed through the API; clients never get table
--         privileges here. They read through views/RPC in `public`.
-- audit : append-only audit log.
create schema if not exists core;
create schema if not exists audit;

revoke all on schema core  from public, anon, authenticated;
revoke all on schema audit from public, anon, authenticated;

-- RLS policies and SECURITY DEFINER helpers in `core` are called while the
-- request runs as `authenticated`, so that role needs USAGE (not table access).
grant usage on schema core to authenticated, service_role;
grant usage on schema audit to service_role;

-- Functions are not executable by everyone unless granted explicitly.
alter default privileges in schema core  revoke execute on functions from public;
alter default privileges in schema audit revoke execute on functions from public;
alter default privileges in schema public revoke execute on functions from public, anon;

-- -----------------------------------------------------------------------------
-- Shared trigger: maintain updated_at / updated_by.
-- -----------------------------------------------------------------------------
create or replace function core.tg_set_updated()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end;
$$;
