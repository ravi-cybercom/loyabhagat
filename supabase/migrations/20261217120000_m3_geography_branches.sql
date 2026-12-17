-- =============================================================================
-- M3 · Geography, branches, branch coverage and staff areas (geographic scope)
--
-- Geography and branches are two separate trees (docs/02-database-design.md
-- 3.1). A branch serves geo units through branch_coverage, with history.
-- Staff areas (user_geo_scope) limit what an Editor may see in later modules.
--
-- Functions that use ltree operators run with search_path = extensions, where
-- the extension and its operators live. That schema is owned by the database
-- owner, so it is safe for SECURITY DEFINER functions.
-- =============================================================================

-- The single Sansthan row that branches belong to. The name can be changed
-- later in settings.
insert into core.sansthan (name)
select 'Sansthan'
where not exists (select 1 from core.sansthan);

-- -----------------------------------------------------------------------------
-- Levels
-- -----------------------------------------------------------------------------
create table core.geo_level (
  id       smallint primary key,
  code     text not null unique check (code ~ '^[a-z][a-z_]*$'),
  name     text not null,
  name_gu  text not null
);

insert into core.geo_level (id, code, name, name_gu) values
  (1, 'country',  'Country',  'દેશ'),
  (2, 'state',    'State or union territory', 'રાજ્ય અથવા કેન્દ્રશાસિત પ્રદેશ'),
  (3, 'district', 'District', 'જિલ્લો'),
  (4, 'city',     'City or village', 'શહેર અથવા ગામ'),
  (5, 'area',     'Area',     'વિસ્તાર');

-- -----------------------------------------------------------------------------
-- Geo units: one tree for the whole world
-- -----------------------------------------------------------------------------
create table core.geo_unit (
  id            uuid primary key default gen_random_uuid(),
  parent_id     uuid references core.geo_unit (id) on delete restrict,
  level_id      smallint not null references core.geo_level (id),
  name          text not null check (length(btrim(name)) between 1 and 120),
  name_gu       text check (name_gu is null or length(btrim(name_gu)) between 1 and 120),
  -- Materialized path of stable labels (one per unit, from its id), so a
  -- rename never changes it; only a move does.
  path          extensions.ltree not null,
  centre        extensions.geography(Point, 4326),
  postal_codes  text[] not null default '{}',
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  created_by    uuid default auth.uid(),
  updated_at    timestamptz not null default now(),
  updated_by    uuid,
  check ((parent_id is null) = (level_id = 1))
);

create index geo_unit_path_gist on core.geo_unit using gist (path);
create index geo_unit_parent    on core.geo_unit (parent_id);
create unique index geo_unit_sibling_name
  on core.geo_unit (coalesce(parent_id, '00000000-0000-0000-0000-000000000000'::uuid), lower(btrim(name)));
create index geo_unit_name_trgm    on core.geo_unit using gin (name extensions.gin_trgm_ops);
create index geo_unit_name_gu_trgm on core.geo_unit using gin (name_gu extensions.gin_trgm_ops);

create or replace function core.geo_label(p_id uuid)
returns extensions.ltree
language sql
immutable
set search_path = extensions
as $$
  select text2ltree('g' || replace(p_id::text, '-', ''));
$$;

-- Keep path correct and the level order valid on insert and move.
create or replace function core.tg_geo_unit_path()
returns trigger
language plpgsql
set search_path = extensions
as $$
declare
  v_parent core.geo_unit%rowtype;
begin
  if new.parent_id is null then
    new.path := core.geo_label(new.id);
    return new;
  end if;

  select * into v_parent from core.geo_unit where id = new.parent_id;
  if not found then
    raise exception 'parent geo unit % not found', new.parent_id using errcode = 'foreign_key_violation';
  end if;
  if tg_op = 'UPDATE' and v_parent.path <@ old.path then
    raise exception 'a geo unit cannot be moved under itself' using errcode = 'invalid_parameter_value';
  end if;
  if new.level_id <= v_parent.level_id then
    raise exception 'a geo unit must be at a lower level than its parent' using errcode = 'invalid_parameter_value';
  end if;
  new.path := v_parent.path || core.geo_label(new.id);
  return new;
end;
$$;

create trigger geo_unit_path
  before insert or update of parent_id, level_id on core.geo_unit
  for each row execute function core.tg_geo_unit_path();

-- After a move, update every descendant's path.
create or replace function core.tg_geo_unit_move_children()
returns trigger
language plpgsql
set search_path = extensions
as $$
begin
  if new.path is distinct from old.path then
    update core.geo_unit
    set path = new.path || subpath(path, nlevel(old.path))
    where path <@ old.path and id <> new.id;
  end if;
  return null;
end;
$$;

-- No column list: the path changes in the BEFORE trigger, not in the UPDATE's
-- SET list, so "after update of path" would never fire on a move.
create trigger geo_unit_move_children
  after update on core.geo_unit
  for each row execute function core.tg_geo_unit_move_children();

-- Geo units are deactivated, never deleted (BR history rule).
create or replace function core.tg_block_delete()
returns trigger
language plpgsql
as $$
begin
  raise exception '% rows are never deleted; deactivate or close them instead', tg_table_name
    using errcode = 'insufficient_privilege';
end;
$$;

create trigger geo_unit_no_delete before delete on core.geo_unit
  for each row execute function core.tg_block_delete();

-- -----------------------------------------------------------------------------
-- Branches and coverage
-- -----------------------------------------------------------------------------
create table core.branch (
  id           uuid primary key default gen_random_uuid(),
  sansthan_id  uuid not null references core.sansthan (id),
  code         text not null unique check (code ~ '^[A-Z0-9][A-Z0-9_-]{1,19}$'),
  name         text not null check (length(btrim(name)) between 1 and 120),
  name_gu      text,
  is_active    boolean not null default true,
  archived_at  timestamptz,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  updated_by   uuid,
  check (is_active = (archived_at is null))
);

create unique index branch_name_unique on core.branch (lower(btrim(name)));

create table core.branch_coverage (
  id           uuid primary key default gen_random_uuid(),
  branch_id    uuid not null references core.branch (id),
  geo_unit_id  uuid not null references core.geo_unit (id),
  valid_from   date not null default current_date,
  valid_to     date,
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  updated_at   timestamptz not null default now(),
  updated_by   uuid,
  check (valid_to is null or valid_to >= valid_from)
);

create unique index branch_coverage_one_open
  on core.branch_coverage (branch_id, geo_unit_id) where valid_to is null;
create index branch_coverage_unit on core.branch_coverage (geo_unit_id) where valid_to is null;

create trigger branch_no_delete          before delete on core.branch
  for each row execute function core.tg_block_delete();
create trigger branch_coverage_no_delete before delete on core.branch_coverage
  for each row execute function core.tg_block_delete();

-- -----------------------------------------------------------------------------
-- Staff areas. A row limits a user to a geo unit (and everything inside it)
-- or to a branch (and every geo unit the branch currently covers).
-- -----------------------------------------------------------------------------
create table core.user_geo_scope (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references core.app_user (id),
  geo_unit_id  uuid references core.geo_unit (id),
  branch_id    uuid references core.branch (id),
  created_at   timestamptz not null default now(),
  created_by   uuid default auth.uid(),
  check ((geo_unit_id is null) <> (branch_id is null))
);

create unique index user_geo_scope_unit   on core.user_geo_scope (user_id, geo_unit_id) where geo_unit_id is not null;
create unique index user_geo_scope_branch on core.user_geo_scope (user_id, branch_id)   where branch_id is not null;

-- Roles whose users see every area (Admin, Restricted Admin).
alter table core.role add column global_scope boolean not null default false;
update core.role set global_scope = true where code in ('admin', 'restricted_admin');
comment on column core.role.global_scope is
  'Users with this role are not limited to areas. Everyone else sees only the areas in user_geo_scope (none by default).';

-- -----------------------------------------------------------------------------
-- Triggers: updated_at/by, audit, RLS lock-down
-- -----------------------------------------------------------------------------
create trigger geo_unit_set_updated        before update on core.geo_unit        for each row execute function core.tg_set_updated();
create trigger branch_set_updated          before update on core.branch          for each row execute function core.tg_set_updated();
create trigger branch_coverage_set_updated before update on core.branch_coverage for each row execute function core.tg_set_updated();

-- The path column changes on every move of an ancestor; the parent change is
-- what is audited.
create trigger geo_unit_audit        after insert or update or delete on core.geo_unit        for each row execute function audit.tg_log_change('path');
create trigger branch_audit          after insert or update or delete on core.branch          for each row execute function audit.tg_log_change();
create trigger branch_coverage_audit after insert or update or delete on core.branch_coverage for each row execute function audit.tg_log_change();
create trigger user_geo_scope_audit  after insert or update or delete on core.user_geo_scope  for each row execute function audit.tg_log_change();

alter table core.geo_level       enable row level security;
alter table core.geo_unit        enable row level security;
alter table core.branch          enable row level security;
alter table core.branch_coverage enable row level security;
alter table core.user_geo_scope  enable row level security;

revoke all on core.geo_level, core.geo_unit, core.branch, core.branch_coverage, core.user_geo_scope
  from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Scope helpers (used by M4 onwards to filter devotees)
-- -----------------------------------------------------------------------------
create or replace function core.has_global_scope()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from core.app_user u
    join core.user_role ur on ur.user_id = u.id
    join core.role r on r.id = ur.role_id
    where u.id = auth.uid() and u.is_active and r.global_scope
      and (not r.requires_mfa or core.session_aal() = 'aal2')
  );
$$;

-- Paths of every geo unit the signed-in user is limited to (direct units, and
-- units currently covered by their branches).
create or replace function core.scope_paths()
returns setof extensions.ltree
language sql
stable
security definer
set search_path = ''
as $$
  select g.path
  from core.user_geo_scope s
  join core.app_user u on u.id = s.user_id and u.is_active
  join core.geo_unit g on g.id = s.geo_unit_id
  where s.user_id = auth.uid()
  union
  select g.path
  from core.user_geo_scope s
  join core.app_user u on u.id = s.user_id and u.is_active
  join core.branch b on b.id = s.branch_id and b.is_active
  join core.branch_coverage c on c.branch_id = b.id
    and c.valid_from <= current_date and (c.valid_to is null or c.valid_to >= current_date)
  join core.geo_unit g on g.id = c.geo_unit_id
  where s.user_id = auth.uid();
$$;

-- Is this geo unit inside the signed-in user's areas?
create or replace function core.geo_in_scope(p_geo_unit_id uuid)
returns boolean
language sql
stable
security definer
set search_path = extensions
as $$
  select core.has_global_scope()
      or exists (
        select 1
        from core.geo_unit g, core.scope_paths() p
        where g.id = p_geo_unit_id and g.path <@ p
      );
$$;

-- Is this branch one of the signed-in user's branches (or are they global)?
create or replace function core.branch_in_scope(p_branch_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_global_scope()
      or exists (select 1 from core.user_geo_scope s
                 where s.user_id = auth.uid() and s.branch_id = p_branch_id);
$$;

grant execute on function core.has_global_scope()   to authenticated, service_role;
grant execute on function core.scope_paths()        to authenticated, service_role;
grant execute on function core.geo_in_scope(uuid)   to authenticated, service_role;
grant execute on function core.branch_in_scope(uuid) to authenticated, service_role;
revoke execute on function core.geo_label(uuid)            from public, anon;
revoke execute on function core.tg_geo_unit_path()         from public, anon, authenticated;
revoke execute on function core.tg_geo_unit_move_children() from public, anon, authenticated;
revoke execute on function core.tg_block_delete()          from public, anon, authenticated;

-- Raise if the caller is not a signed-in, active user.
create or replace function core.require_active_user()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not core.is_active_user() then
    raise exception 'sign in with an active account' using errcode = 'insufficient_privilege';
  end if;
end;
$$;
grant execute on function core.require_active_user() to authenticated, service_role;

-- Readable label for a unit: "Maninagar, Ahmedabad, Gujarat, India".
create or replace function core.geo_full_name(p_geo_unit_id uuid, p_gujarati boolean default false)
returns text
language sql
stable
security definer
set search_path = extensions
as $$
  select string_agg(
           case when p_gujarati then coalesce(a.name_gu, a.name) else a.name end,
           ', ' order by nlevel(a.path) desc)
  from core.geo_unit g
  join core.geo_unit a on g.path <@ a.path
  where g.id = p_geo_unit_id;
$$;
grant execute on function core.geo_full_name(uuid, boolean) to authenticated, service_role;

-- =============================================================================
-- API: geography (read by any active user; geography is not personal data)
-- =============================================================================
create or replace function public.geo_levels()
returns table (id smallint, code text, name text, name_gu text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  return query select l.id, l.code, l.name, l.name_gu from core.geo_level l order by l.id;
end;
$$;

create or replace function public.geo_children(p_parent_id uuid default null, p_include_inactive boolean default false)
returns table (id uuid, parent_id uuid, level text, name text, name_gu text,
               postal_codes text[], is_active boolean, child_count bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  return query
  select g.id, g.parent_id, l.code, g.name, g.name_gu, g.postal_codes, g.is_active,
         (select count(*) from core.geo_unit c
          where c.parent_id = g.id and (p_include_inactive or c.is_active))
  from core.geo_unit g
  join core.geo_level l on l.id = g.level_id
  where g.parent_id is not distinct from p_parent_id
    and (p_include_inactive or g.is_active)
  order by g.name;
end;
$$;

create or replace function public.geo_search(p_query text, p_level text default null, p_limit integer default 20)
returns table (id uuid, level text, name text, name_gu text, full_name text, full_name_gu text)
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  v_q text := btrim(coalesce(p_query, ''));
begin
  perform core.require_active_user();
  if length(v_q) < 2 then
    return;
  end if;
  return query
  select g.id, l.code, g.name, g.name_gu,
         core.geo_full_name(g.id, false), core.geo_full_name(g.id, true)
  from core.geo_unit g
  join core.geo_level l on l.id = g.level_id
  where g.is_active
    and (p_level is null or l.code = p_level)
    and (g.name ilike '%' || v_q || '%' or g.name_gu ilike '%' || v_q || '%')
  order by (lower(g.name) = lower(v_q) or g.name_gu = v_q) desc,
           similarity(g.name, v_q) desc, g.level_id, g.name
  limit least(greatest(coalesce(p_limit, 20), 1), 100);
end;
$$;

-- A unit with its ancestors, top first (for breadcrumbs).
create or replace function public.geo_ancestors(p_geo_unit_id uuid)
returns table (id uuid, level text, name text, name_gu text)
language plpgsql
stable
security definer
set search_path = extensions
as $$
begin
  perform core.require_active_user();
  return query
  select a.id, l.code, a.name, a.name_gu
  from core.geo_unit g
  join core.geo_unit a on g.path <@ a.path
  join core.geo_level l on l.id = a.level_id
  where g.id = p_geo_unit_id
  order by nlevel(a.path);
end;
$$;

-- =============================================================================
-- API: geography management (geography.manage)
-- =============================================================================
create or replace function public.admin_geo_create(
  p_parent_id uuid,
  p_level text,
  p_name text,
  p_name_gu text default null,
  p_postal_codes text[] default '{}'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_level smallint;
  v_id uuid;
begin
  perform core.require_permission('geography.manage');
  select id into v_level from core.geo_level where code = p_level;
  if v_level is null then
    raise exception 'unknown level %', p_level using errcode = 'invalid_parameter_value';
  end if;
  if p_parent_id is not null and not exists (select 1 from core.geo_unit where id = p_parent_id and is_active) then
    raise exception 'parent geo unit not found or inactive' using errcode = 'invalid_parameter_value';
  end if;

  insert into core.geo_unit (parent_id, level_id, name, name_gu, postal_codes)
  values (p_parent_id, v_level, btrim(p_name), nullif(btrim(p_name_gu), ''), coalesce(p_postal_codes, '{}'))
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'a place with this name already exists here' using errcode = 'unique_violation';
end;
$$;

create or replace function public.admin_geo_update(
  p_id uuid,
  p_name text,
  p_name_gu text,
  p_postal_codes text[],
  p_is_active boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('geography.manage');
  if not exists (select 1 from core.geo_unit where id = p_id) then
    raise exception 'geo unit % not found', p_id using errcode = 'no_data_found';
  end if;
  if not p_is_active and exists (select 1 from core.geo_unit where parent_id = p_id and is_active) then
    raise exception 'turn off the places inside it first' using errcode = 'invalid_parameter_value';
  end if;
  if p_is_active and exists (select 1 from core.geo_unit g join core.geo_unit p on p.id = g.parent_id
                             where g.id = p_id and not p.is_active) then
    raise exception 'turn on the place it belongs to first' using errcode = 'invalid_parameter_value';
  end if;

  update core.geo_unit
  set name = btrim(p_name),
      name_gu = nullif(btrim(p_name_gu), ''),
      postal_codes = coalesce(p_postal_codes, '{}'),
      is_active = p_is_active
  where id = p_id;
exception
  when unique_violation then
    raise exception 'a place with this name already exists here' using errcode = 'unique_violation';
end;
$$;

create or replace function public.admin_geo_move(p_id uuid, p_new_parent_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('geography.manage');
  if p_new_parent_id is null then
    raise exception 'only countries have no parent' using errcode = 'invalid_parameter_value';
  end if;
  if not exists (select 1 from core.geo_unit where id = p_new_parent_id and is_active) then
    raise exception 'parent geo unit not found or inactive' using errcode = 'invalid_parameter_value';
  end if;
  update core.geo_unit set parent_id = p_new_parent_id where id = p_id;
  if not found then
    raise exception 'geo unit % not found', p_id using errcode = 'no_data_found';
  end if;
exception
  when unique_violation then
    raise exception 'a place with this name already exists there' using errcode = 'unique_violation';
end;
$$;

-- =============================================================================
-- API: branches (list for any active user; changes need branch.manage)
-- =============================================================================
create or replace function public.branch_list(p_include_inactive boolean default false)
returns table (id uuid, code text, name text, name_gu text, is_active boolean, coverage jsonb)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  return query
  select b.id, b.code, b.name, b.name_gu, b.is_active,
         coalesce((
           select jsonb_agg(jsonb_build_object(
                    'coverage_id', c.id,
                    'geo_unit_id', c.geo_unit_id,
                    'full_name', core.geo_full_name(c.geo_unit_id, false),
                    'full_name_gu', core.geo_full_name(c.geo_unit_id, true),
                    'valid_from', c.valid_from)
                  order by c.valid_from, c.id)
           from core.branch_coverage c
           where c.branch_id = b.id and c.valid_to is null), '[]'::jsonb)
  from core.branch b
  where p_include_inactive or b.is_active
  order by b.name;
end;
$$;

create or replace function public.branch_coverage_history(p_branch_id uuid)
returns table (coverage_id uuid, geo_unit_id uuid, full_name text, valid_from date, valid_to date)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('branch.manage');
  return query
  select c.id, c.geo_unit_id, core.geo_full_name(c.geo_unit_id, false), c.valid_from, c.valid_to
  from core.branch_coverage c
  where c.branch_id = p_branch_id
  order by c.valid_to nulls first, c.valid_from desc;
end;
$$;

create or replace function public.admin_branch_create(p_code text, p_name text, p_name_gu text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('branch.manage');
  if upper(btrim(coalesce(p_code, ''))) !~ '^[A-Z0-9][A-Z0-9_-]{1,19}$' then
    raise exception 'branch code must be 2 to 20 letters, numbers, - or _' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.branch (sansthan_id, code, name, name_gu)
  select s.id, upper(btrim(p_code)), btrim(p_name), nullif(btrim(p_name_gu), '')
  from core.sansthan s
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'a branch with this code or name already exists' using errcode = 'unique_violation';
end;
$$;

create or replace function public.admin_branch_update(p_id uuid, p_name text, p_name_gu text, p_is_active boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('branch.manage');
  update core.branch
  set name = btrim(p_name),
      name_gu = nullif(btrim(p_name_gu), ''),
      is_active = p_is_active,
      archived_at = case when p_is_active then null else coalesce(archived_at, now()) end
  where id = p_id;
  if not found then
    raise exception 'branch % not found', p_id using errcode = 'no_data_found';
  end if;
exception
  when unique_violation then
    raise exception 'a branch with this name already exists' using errcode = 'unique_violation';
end;
$$;

create or replace function public.admin_branch_add_coverage(p_branch_id uuid, p_geo_unit_id uuid, p_valid_from date default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('branch.manage');
  if not exists (select 1 from core.branch where id = p_branch_id and is_active) then
    raise exception 'branch not found or archived' using errcode = 'invalid_parameter_value';
  end if;
  if not exists (select 1 from core.geo_unit where id = p_geo_unit_id and is_active) then
    raise exception 'place not found or turned off' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.branch_coverage (branch_id, geo_unit_id, valid_from)
  values (p_branch_id, p_geo_unit_id, coalesce(p_valid_from, current_date))
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'the branch already covers this place' using errcode = 'unique_violation';
end;
$$;

-- Ending coverage keeps the row as history.
create or replace function public.admin_branch_end_coverage(p_coverage_id uuid, p_valid_to date default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('branch.manage');
  update core.branch_coverage
  set valid_to = coalesce(p_valid_to, current_date)
  where id = p_coverage_id and valid_to is null;
  if not found then
    raise exception 'open coverage % not found', p_coverage_id using errcode = 'no_data_found';
  end if;
exception
  when check_violation then
    raise exception 'the end date cannot be before the start date' using errcode = 'invalid_parameter_value';
end;
$$;

-- =============================================================================
-- API: staff areas (user.manage)
-- =============================================================================
create or replace function public.admin_list_user_scopes(p_user_id uuid)
returns table (kind text, id uuid, name text, full_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');
  return query
  select 'geo'::text, g.id, g.name, core.geo_full_name(g.id, false)
  from core.user_geo_scope s join core.geo_unit g on g.id = s.geo_unit_id
  where s.user_id = p_user_id
  union all
  select 'branch'::text, b.id, b.name, b.name || ' (' || b.code || ')'
  from core.user_geo_scope s join core.branch b on b.id = s.branch_id
  where s.user_id = p_user_id
  order by 1, 4;
end;
$$;

create or replace function public.admin_set_user_scopes(p_user_id uuid, p_geo_unit_ids uuid[], p_branch_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_geo uuid[] := coalesce(p_geo_unit_ids, '{}');
  v_branch uuid[] := coalesce(p_branch_ids, '{}');
begin
  perform core.require_permission('user.manage');
  if not exists (select 1 from core.app_user where id = p_user_id) then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;
  if exists (select 1 from unnest(v_geo) x where not exists (select 1 from core.geo_unit g where g.id = x)) then
    raise exception 'unknown place in the list' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from unnest(v_branch) x where not exists (select 1 from core.branch b where b.id = x)) then
    raise exception 'unknown branch in the list' using errcode = 'invalid_parameter_value';
  end if;

  delete from core.user_geo_scope
  where user_id = p_user_id
    and ((geo_unit_id is not null and geo_unit_id <> all (v_geo))
      or (branch_id is not null and branch_id <> all (v_branch)));

  insert into core.user_geo_scope (user_id, geo_unit_id)
  select p_user_id, x from unnest(v_geo) x
  on conflict do nothing;
  insert into core.user_geo_scope (user_id, branch_id)
  select p_user_id, x from unnest(v_branch) x
  on conflict do nothing;
end;
$$;

-- =============================================================================
-- get_my_profile(): add the user's areas
-- =============================================================================
create or replace function public.get_my_profile()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'user_id',      u.id,
    'display_name', u.display_name,
    'is_active',    u.is_active,
    'devotee_id',   u.devotee_id,
    'roles',        coalesce((select jsonb_agg(r.code order by r.code)
                              from core.user_role ur join core.role r on r.id = ur.role_id
                              where ur.user_id = u.id), '[]'::jsonb),
    'permissions',  case when u.is_active
                         then coalesce((select jsonb_agg(c order by c) from core.current_permissions() c), '[]'::jsonb)
                         else '[]'::jsonb end,
    'mfa_required', core.mfa_required(),
    'aal',          core.session_aal(),
    'global_scope', core.has_global_scope(),
    'scopes',       coalesce((
                      select jsonb_agg(x.label order by x.label) from (
                        select core.geo_full_name(s.geo_unit_id, false) as label
                        from core.user_geo_scope s where s.user_id = u.id and s.geo_unit_id is not null
                        union all
                        select b.name from core.user_geo_scope s join core.branch b on b.id = s.branch_id
                        where s.user_id = u.id
                      ) x), '[]'::jsonb)
  )
  from core.app_user u
  where u.id = auth.uid();
$$;

-- =============================================================================
-- Grants
-- =============================================================================
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.geo_levels()',
    'public.geo_children(uuid, boolean)',
    'public.geo_search(text, text, integer)',
    'public.geo_ancestors(uuid)',
    'public.admin_geo_create(uuid, text, text, text, text[])',
    'public.admin_geo_update(uuid, text, text, text[], boolean)',
    'public.admin_geo_move(uuid, uuid)',
    'public.branch_list(boolean)',
    'public.branch_coverage_history(uuid)',
    'public.admin_branch_create(text, text, text)',
    'public.admin_branch_update(uuid, text, text, boolean)',
    'public.admin_branch_add_coverage(uuid, uuid, date)',
    'public.admin_branch_end_coverage(uuid, date)',
    'public.admin_list_user_scopes(uuid)',
    'public.admin_set_user_scopes(uuid, uuid[], uuid[])',
    'public.get_my_profile()'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end;
$$;
