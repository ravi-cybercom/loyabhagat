-- =============================================================================
-- M1 · Sansthan, users, roles, permissions
-- See docs/02-database-design.md sections 3.1, 3.9 and 5,
-- and docs/01-planning-report.md section 8 (permission matrix).
--
-- Geographic scopes (user_geo_scope) are added in M3 together with geography
-- and branches.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Sansthan: exactly one row for now.
-- -----------------------------------------------------------------------------
create table core.sansthan (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(trim(name)) > 0),
  settings    jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);
create unique index sansthan_single_row on core.sansthan ((true));

-- -----------------------------------------------------------------------------
-- Roles and permissions
-- -----------------------------------------------------------------------------
create table core.role (
  id          smallint generated always as identity primary key,
  code        text not null unique check (code ~ '^[a-z][a-z0-9_]*$'),
  name        text not null,
  description text,
  is_system   boolean not null default false,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);

create table core.permission (
  code        text primary key check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
  module      text not null,
  description text not null
);

create table core.role_permission (
  role_id         smallint not null references core.role (id) on delete cascade,
  permission_code text not null references core.permission (code) on delete cascade,
  primary key (role_id, permission_code)
);

-- -----------------------------------------------------------------------------
-- Application users (one per Supabase auth user)
-- -----------------------------------------------------------------------------
create table core.app_user (
  id            uuid primary key references auth.users (id) on delete restrict,
  devotee_id    uuid,               -- FK to core.devotee is added in M4
  display_name  text,
  is_active     boolean not null default true,
  deactivated_at timestamptz,
  deactivation_reason text,
  last_login_at timestamptz,
  created_at    timestamptz not null default now(),
  created_by    uuid default auth.uid(),
  updated_at    timestamptz not null default now(),
  updated_by    uuid
);

create table core.user_role (
  user_id     uuid not null references core.app_user (id) on delete cascade,
  role_id     smallint not null references core.role (id) on delete restrict,
  assigned_at timestamptz not null default now(),
  assigned_by uuid default auth.uid(),
  primary key (user_id, role_id)
);

-- Extra permissions granted to one user on top of their roles
-- ("configurable per user", e.g. an Editor allowed to change association status).
create table core.user_permission (
  user_id         uuid not null references core.app_user (id) on delete cascade,
  permission_code text not null references core.permission (code) on delete cascade,
  granted_at      timestamptz not null default now(),
  granted_by      uuid default auth.uid(),
  primary key (user_id, permission_code)
);

create index user_role_role_idx on core.user_role (role_id);

-- updated_at / updated_by
create trigger sansthan_set_updated before update on core.sansthan for each row execute function core.tg_set_updated();
create trigger role_set_updated     before update on core.role     for each row execute function core.tg_set_updated();
create trigger app_user_set_updated before update on core.app_user for each row execute function core.tg_set_updated();

-- Audit every change to access-control data.
create trigger sansthan_audit        after insert or update or delete on core.sansthan        for each row execute function audit.tg_log_change();
create trigger role_audit            after insert or update or delete on core.role            for each row execute function audit.tg_log_change();
create trigger role_permission_audit after insert or update or delete on core.role_permission for each row execute function audit.tg_log_change();
create trigger app_user_audit        after insert or update or delete on core.app_user        for each row execute function audit.tg_log_change('last_login_at');
create trigger user_role_audit       after insert or update or delete on core.user_role       for each row execute function audit.tg_log_change();
create trigger user_permission_audit after insert or update or delete on core.user_permission for each row execute function audit.tg_log_change();

-- -----------------------------------------------------------------------------
-- Lock the tables down: RLS on, no client privileges. All access goes through
-- the functions below. (Defense in depth: even if a grant were added by
-- mistake, RLS with no policy still returns nothing.)
-- -----------------------------------------------------------------------------
alter table core.sansthan        enable row level security;
alter table core.role            enable row level security;
alter table core.permission      enable row level security;
alter table core.role_permission enable row level security;
alter table core.app_user        enable row level security;
alter table core.user_role       enable row level security;
alter table core.user_permission enable row level security;

revoke all on all tables in schema core from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Permission helpers. SECURITY DEFINER so they can read the locked tables;
-- they only ever answer questions about the *calling* user (auth.uid()).
-- -----------------------------------------------------------------------------
create or replace function core.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from core.app_user u
    where u.id = auth.uid() and u.is_active
  );
$$;

create or replace function core.current_permissions()
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  select rp.permission_code
  from core.app_user u
  join core.user_role ur on ur.user_id = u.id
  join core.role_permission rp on rp.role_id = ur.role_id
  where u.id = auth.uid() and u.is_active
  union
  select up.permission_code
  from core.app_user u
  join core.user_permission up on up.user_id = u.id
  where u.id = auth.uid() and u.is_active;
$$;

create or replace function core.has_permission(p_code text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from core.current_permissions() c where c = p_code);
$$;

-- Raise a clean error when a permission is missing. Used at the top of every
-- write function.
create or replace function core.require_permission(p_code text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not core.has_permission(p_code) then
    raise exception 'permission denied: %', p_code
      using errcode = 'insufficient_privilege';
  end if;
end;
$$;

grant execute on function core.is_active_user()          to authenticated, service_role;
grant execute on function core.current_permissions()     to authenticated, service_role;
grant execute on function core.has_permission(text)      to authenticated, service_role;
grant execute on function core.require_permission(text)  to authenticated, service_role;

-- -----------------------------------------------------------------------------
-- New Supabase auth users get an app_user row automatically, with NO roles.
-- Roles are assigned by an Admin, or by the registration approval flow (M11).
-- -----------------------------------------------------------------------------
create or replace function core.tg_handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into core.app_user (id, display_name, created_by)
  values (
    new.id,
    nullif(trim(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', '')), ''),
    new.id
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function core.tg_handle_new_auth_user();
