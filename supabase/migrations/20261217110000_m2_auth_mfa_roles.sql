-- =============================================================================
-- M2 · Sign-in hardening and role management
--
-- 1. Roles can require a second factor (authenticator-app code). Admin and
--    Restricted Admin require it. Until the session is verified with the second
--    factor (JWT claim aal = 'aal2'), a user holding such a role gets none of
--    that role's permissions and none of their extra permissions. This is
--    enforced here, in the database, so the app cannot skip it.
-- 2. Admins can create roles, rename them and change which permissions a role
--    has. The Admin role always keeps every permission and always requires the
--    second factor.
-- 3. Helpers for the admin-users server function (invite, disable, reset MFA).
-- =============================================================================

alter table core.role
  add column requires_mfa boolean not null default false;

update core.role set requires_mfa = true where code in ('admin', 'restricted_admin');

comment on column core.role.requires_mfa is
  'When true, the role''s permissions apply only to sessions verified with a second factor (aal2).';

-- -----------------------------------------------------------------------------
-- Session helpers
-- -----------------------------------------------------------------------------
create or replace function core.session_aal()
returns text
language sql
stable
set search_path = ''
as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1');
$$;

-- Does the signed-in user hold any role that requires the second factor?
create or replace function core.mfa_required()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from core.user_role ur
    join core.role r on r.id = ur.role_id
    where ur.user_id = auth.uid() and r.requires_mfa
  );
$$;

-- Permissions of the signed-in user, with the second-factor rule applied.
create or replace function core.current_permissions()
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  with me as (
    select u.id,
           (core.session_aal() = 'aal2') as verified,
           core.mfa_required() as needs_mfa
    from core.app_user u
    where u.id = auth.uid() and u.is_active
  )
  select rp.permission_code
  from me
  join core.user_role ur on ur.user_id = me.id
  join core.role r on r.id = ur.role_id
  join core.role_permission rp on rp.role_id = r.id
  where not r.requires_mfa or me.verified
  union
  select up.permission_code
  from me
  join core.user_permission up on up.user_id = me.id
  where not me.needs_mfa or me.verified;
$$;

grant execute on function core.session_aal()  to authenticated, service_role;
grant execute on function core.mfa_required() to authenticated, service_role;

-- -----------------------------------------------------------------------------
-- get_my_profile(): now also says whether a second factor is needed and
-- whether this session already has it.
-- -----------------------------------------------------------------------------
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
    'aal',          core.session_aal()
  )
  from core.app_user u
  where u.id = auth.uid();
$$;

-- Lets a server function check the caller's own permission. Reveals nothing
-- about anyone else.
create or replace function public.i_have_permission(p_code text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_permission(p_code);
$$;

-- -----------------------------------------------------------------------------
-- Role management (requires role.manage)
-- -----------------------------------------------------------------------------
drop function if exists public.admin_list_roles();

create function public.admin_list_roles()
returns table (code text, name text, description text, is_system boolean,
               requires_mfa boolean, permissions text[], user_count bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (core.has_permission('user.manage') or core.has_permission('role.manage')) then
    raise exception 'permission denied: role.manage' using errcode = 'insufficient_privilege';
  end if;
  return query
  select r.code, r.name, r.description, r.is_system, r.requires_mfa,
         coalesce(array(select rp.permission_code from core.role_permission rp
                        where rp.role_id = r.id order by 1), '{}'),
         (select count(*) from core.user_role ur where ur.role_id = r.id)
  from core.role r
  order by r.id;
end;
$$;

create or replace function public.admin_list_permissions()
returns table (code text, module text, description text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (core.has_permission('user.manage') or core.has_permission('role.manage')) then
    raise exception 'permission denied: role.manage' using errcode = 'insufficient_privilege';
  end if;
  return query
  select p.code, p.module, p.description from core.permission p order by p.module, p.code;
end;
$$;

create or replace function public.admin_create_role(
  p_code text,
  p_name text,
  p_description text default null,
  p_requires_mfa boolean default false
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('role.manage');

  if p_code is null or p_code !~ '^[a-z][a-z0-9_]*$' then
    raise exception 'role code must start with a letter and use only a-z, 0-9 and _'
      using errcode = 'invalid_parameter_value';
  end if;
  if nullif(btrim(p_name), '') is null then
    raise exception 'role name is required' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.role where code = p_code) then
    raise exception 'role % already exists', p_code using errcode = 'unique_violation';
  end if;

  insert into core.role (code, name, description, is_system, requires_mfa)
  values (p_code, btrim(p_name), nullif(btrim(p_description), ''), false, coalesce(p_requires_mfa, false));
end;
$$;

create or replace function public.admin_update_role(
  p_code text,
  p_name text,
  p_description text,
  p_requires_mfa boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role core.role%rowtype;
begin
  perform core.require_permission('role.manage');

  select * into v_role from core.role where code = p_code;
  if not found then
    raise exception 'role % not found', p_code using errcode = 'no_data_found';
  end if;
  if v_role.code = 'admin' and not coalesce(p_requires_mfa, true) then
    raise exception 'the admin role always requires the second factor' using errcode = 'insufficient_privilege';
  end if;
  if nullif(btrim(p_name), '') is null then
    raise exception 'role name is required' using errcode = 'invalid_parameter_value';
  end if;

  -- System roles keep their name (the app and seed data refer to them).
  update core.role
  set name = case when is_system then name else btrim(p_name) end,
      description = nullif(btrim(p_description), ''),
      requires_mfa = coalesce(p_requires_mfa, requires_mfa)
  where id = v_role.id;
end;
$$;

-- Replace the permissions of a role. Each added or removed permission is
-- written to the audit log by the role_permission trigger.
create or replace function public.admin_set_role_permissions(p_role_code text, p_permission_codes text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role_id smallint;
  v_unknown text[];
begin
  perform core.require_permission('role.manage');

  if p_role_code = 'admin' then
    raise exception 'the admin role always has every permission' using errcode = 'insufficient_privilege';
  end if;

  select id into v_role_id from core.role where code = p_role_code;
  if v_role_id is null then
    raise exception 'role % not found', p_role_code using errcode = 'no_data_found';
  end if;

  select array_agg(c) into v_unknown
  from unnest(coalesce(p_permission_codes, '{}')) c
  where not exists (select 1 from core.permission p where p.code = c);
  if v_unknown is not null then
    raise exception 'unknown permission(s): %', array_to_string(v_unknown, ', ')
      using errcode = 'invalid_parameter_value';
  end if;

  delete from core.role_permission
  where role_id = v_role_id
    and permission_code <> all (coalesce(p_permission_codes, '{}'));

  insert into core.role_permission (role_id, permission_code)
  select v_role_id, c from unnest(coalesce(p_permission_codes, '{}')) c
  on conflict do nothing;
end;
$$;

-- -----------------------------------------------------------------------------
-- MFA reset: an admin removes another user's authenticator so they can set it
-- up again (lost phone). The server function calls this first (permission
-- check and audit) and then deletes the factor through the Auth admin API.
-- -----------------------------------------------------------------------------
create or replace function public.admin_record_mfa_reset(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');
  if not exists (select 1 from core.app_user where id = p_user_id) then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;
  perform audit.log('mfa_reset', 'core.app_user', p_user_id::text);
end;
$$;

-- Record that a user was invited by an admin (who invited, which roles).
create or replace function public.admin_record_invite(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');
  if not exists (select 1 from core.app_user where id = p_user_id) then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;
  perform audit.log('invite', 'core.app_user', p_user_id::text);
end;
$$;

-- -----------------------------------------------------------------------------
-- The Admin role must always hold every permission, including ones added by
-- later migrations. This trigger grants each new permission to Admin.
-- -----------------------------------------------------------------------------
create or replace function core.tg_grant_new_permission_to_admin()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into core.role_permission (role_id, permission_code)
  select r.id, new.code from core.role r where r.code = 'admin'
  on conflict do nothing;
  return new;
end;
$$;

create trigger permission_grant_admin
  after insert on core.permission
  for each row execute function core.tg_grant_new_permission_to_admin();

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
revoke execute on function public.get_my_profile()                                  from public, anon;
revoke execute on function public.i_have_permission(text)                           from public, anon;
revoke execute on function public.admin_list_roles()                                from public, anon;
revoke execute on function public.admin_list_permissions()                          from public, anon;
revoke execute on function public.admin_create_role(text, text, text, boolean)      from public, anon;
revoke execute on function public.admin_update_role(text, text, text, boolean)      from public, anon;
revoke execute on function public.admin_set_role_permissions(text, text[])          from public, anon;
revoke execute on function public.admin_record_mfa_reset(uuid)                      from public, anon;
revoke execute on function public.admin_record_invite(uuid)                         from public, anon;
revoke execute on function core.tg_grant_new_permission_to_admin()                  from public, anon, authenticated;

grant execute on function public.get_my_profile()                                  to authenticated;
grant execute on function public.i_have_permission(text)                           to authenticated;
grant execute on function public.admin_list_roles()                                to authenticated;
grant execute on function public.admin_list_permissions()                          to authenticated;
grant execute on function public.admin_create_role(text, text, text, boolean)      to authenticated;
grant execute on function public.admin_update_role(text, text, text, boolean)      to authenticated;
grant execute on function public.admin_set_role_permissions(text, text[])          to authenticated;
grant execute on function public.admin_record_mfa_reset(uuid)                      to authenticated;
grant execute on function public.admin_record_invite(uuid)                         to authenticated;
