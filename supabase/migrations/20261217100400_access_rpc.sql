-- =============================================================================
-- M1 · API functions for the app (exposed in `public` through PostgREST RPC)
-- Every function derives the caller from the signed JWT (auth.uid()), never
-- from a parameter.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- get_my_profile(): who am I, which roles and permissions do I have?
-- The app uses this only to show/hide menus; the database enforces access.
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
                         else '[]'::jsonb end
  )
  from core.app_user u
  where u.id = auth.uid();
$$;

-- -----------------------------------------------------------------------------
-- record_login() / record_logout(): called by the app after sign-in/out.
-- Logs the event (never any token or credential).
-- -----------------------------------------------------------------------------
create or replace function public.record_login()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = 'insufficient_privilege';
  end if;
  update core.app_user set last_login_at = now() where id = auth.uid();
  perform audit.log('login', 'core.app_user', auth.uid()::text);
end;
$$;

create or replace function public.record_logout()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return;
  end if;
  perform audit.log('logout', 'core.app_user', auth.uid()::text);
end;
$$;

-- -----------------------------------------------------------------------------
-- Admin: user management (requires user.manage)
-- -----------------------------------------------------------------------------
create or replace function public.admin_list_users()
returns table (
  user_id       uuid,
  display_name  text,
  email         text,
  phone         text,
  is_active     boolean,
  roles         text[],
  extra_permissions text[],
  last_login_at timestamptz,
  created_at    timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');
  return query
  select u.id, u.display_name, au.email::text, au.phone::text, u.is_active,
         coalesce(array(select r.code from core.user_role ur join core.role r on r.id = ur.role_id
                        where ur.user_id = u.id order by r.code), '{}'),
         coalesce(array(select up.permission_code from core.user_permission up
                        where up.user_id = u.id order by 1), '{}'),
         u.last_login_at, u.created_at
  from core.app_user u
  join auth.users au on au.id = u.id
  order by u.display_name nulls last, u.created_at;
end;
$$;

create or replace function public.admin_set_user_roles(p_user_id uuid, p_role_codes text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_unknown text[];
begin
  perform core.require_permission('user.manage');

  if not exists (select 1 from core.app_user where id = p_user_id) then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;

  select array_agg(c) into v_unknown
  from unnest(coalesce(p_role_codes, '{}')) c
  where not exists (select 1 from core.role r where r.code = c);
  if v_unknown is not null then
    raise exception 'unknown role(s): %', array_to_string(v_unknown, ', ') using errcode = 'invalid_parameter_value';
  end if;

  -- An admin cannot remove their own admin role (avoids locking everyone out).
  if p_user_id = auth.uid()
     and exists (select 1 from core.user_role ur join core.role r on r.id = ur.role_id
                 where ur.user_id = p_user_id and r.code = 'admin')
     and not ('admin' = any (coalesce(p_role_codes, '{}'))) then
    raise exception 'you cannot remove your own admin role' using errcode = 'insufficient_privilege';
  end if;

  delete from core.user_role ur
  using core.role r
  where ur.user_id = p_user_id and r.id = ur.role_id
    and not (r.code = any (coalesce(p_role_codes, '{}')));

  insert into core.user_role (user_id, role_id)
  select p_user_id, r.id from core.role r
  where r.code = any (coalesce(p_role_codes, '{}'))
  on conflict do nothing;
end;
$$;

create or replace function public.admin_set_user_permissions(p_user_id uuid, p_permission_codes text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_unknown text[];
begin
  perform core.require_permission('user.manage');

  if not exists (select 1 from core.app_user where id = p_user_id) then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;

  select array_agg(c) into v_unknown
  from unnest(coalesce(p_permission_codes, '{}')) c
  where not exists (select 1 from core.permission p where p.code = c);
  if v_unknown is not null then
    raise exception 'unknown permission(s): %', array_to_string(v_unknown, ', ') using errcode = 'invalid_parameter_value';
  end if;

  delete from core.user_permission
  where user_id = p_user_id
    and not (permission_code = any (coalesce(p_permission_codes, '{}')));

  insert into core.user_permission (user_id, permission_code)
  select p_user_id, c from unnest(coalesce(p_permission_codes, '{}')) c
  on conflict do nothing;
end;
$$;

create or replace function public.admin_set_user_active(p_user_id uuid, p_active boolean, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');

  if p_user_id = auth.uid() and not p_active then
    raise exception 'you cannot deactivate your own account' using errcode = 'insufficient_privilege';
  end if;

  update core.app_user
  set is_active = p_active,
      deactivated_at = case when p_active then null else now() end,
      deactivation_reason = case when p_active then null else p_reason end
  where id = p_user_id;

  if not found then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;
  -- Signing the user out of Supabase Auth (revoking refresh tokens) is done by
  -- the admin-users Edge Function in M2, which calls this function first.
end;
$$;

create or replace function public.admin_list_roles()
returns table (code text, name text, description text, is_system boolean, permissions text[])
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');
  return query
  select r.code, r.name, r.description, r.is_system,
         coalesce(array(select rp.permission_code from core.role_permission rp
                        where rp.role_id = r.id order by 1), '{}')
  from core.role r
  order by r.id;
end;
$$;

-- -----------------------------------------------------------------------------
-- Bootstrap: make the very first Admin. Only callable with the service role
-- (Supabase SQL editor or CLI), never from the app.
-- Usage: select core.bootstrap_admin('someone@example.org');
-- -----------------------------------------------------------------------------
create or replace function core.bootstrap_admin(p_email text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid;
begin
  select id into v_user from auth.users where lower(email) = lower(p_email);
  if v_user is null then
    raise exception 'no auth user with email %; sign up first', p_email;
  end if;

  insert into core.app_user (id) values (v_user) on conflict (id) do nothing;
  insert into core.user_role (user_id, role_id)
  select v_user, r.id from core.role r where r.code = 'admin'
  on conflict do nothing;

  perform audit.log('bootstrap_admin', 'core.app_user', v_user::text);
  return v_user;
end;
$$;

revoke execute on function core.bootstrap_admin(text) from public, anon, authenticated;
grant  execute on function core.bootstrap_admin(text) to service_role;

-- -----------------------------------------------------------------------------
-- Grants: signed-in users only. anon gets nothing.
-- -----------------------------------------------------------------------------
revoke execute on function public.get_my_profile()                          from public, anon;
revoke execute on function public.record_login()                            from public, anon;
revoke execute on function public.record_logout()                           from public, anon;
revoke execute on function public.admin_list_users()                        from public, anon;
revoke execute on function public.admin_set_user_roles(uuid, text[])        from public, anon;
revoke execute on function public.admin_set_user_permissions(uuid, text[])  from public, anon;
revoke execute on function public.admin_set_user_active(uuid, boolean, text) from public, anon;
revoke execute on function public.admin_list_roles()                        from public, anon;

grant execute on function public.get_my_profile()                          to authenticated;
grant execute on function public.record_login()                            to authenticated;
grant execute on function public.record_logout()                           to authenticated;
grant execute on function public.admin_list_users()                        to authenticated;
grant execute on function public.admin_set_user_roles(uuid, text[])        to authenticated;
grant execute on function public.admin_set_user_permissions(uuid, text[])  to authenticated;
grant execute on function public.admin_set_user_active(uuid, boolean, text) to authenticated;
grant execute on function public.admin_list_roles()                        to authenticated;
