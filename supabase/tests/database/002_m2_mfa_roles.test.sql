-- pgTAP tests for M2: second-factor rule, role management, admin helpers.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(26);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', 'admin2@test.local',   '{"full_name":"Admin Two"}'),
  ('00000000-0000-0000-0000-0000000000b2', 'radmin2@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000b3', 'editor2@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000b4', 'plain2@test.local',   '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000b1', 'admin'),
             ('00000000-0000-0000-0000-0000000000b2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000b3', 'editor')) v(uid, code)
join core.role r on r.code = v.code;

create function pg_temp.login_as(p_uid uuid, p_aal text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated', 'aal', p_aal)::text, true);
  execute 'set local role authenticated';
end $$;

-- ---------------------------------------------------------------------------
-- 1. Which roles need the second factor
-- ---------------------------------------------------------------------------
select set_eq(
  $$ select code from core.role where requires_mfa $$,
  array['admin', 'restricted_admin'],
  'admin and restricted admin require the second factor');

-- ---------------------------------------------------------------------------
-- 2. Second-factor rule
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000b1', 'aal1');
select ok(not core.has_permission('user.manage'), 'admin without second factor: no user.manage');
select is(public.get_my_profile() -> 'permissions', '[]'::jsonb, 'admin without second factor: no permissions at all');
select is((public.get_my_profile() ->> 'mfa_required')::boolean, true, 'profile says the second factor is required');
select is(public.get_my_profile() ->> 'aal', 'aal1', 'profile reports aal1');
select throws_ok($$ select * from public.admin_list_users() $$, '42501',
  'permission denied: user.manage', 'admin without second factor cannot list users');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000b1', 'aal2');
select ok(core.has_permission('user.manage'), 'admin with second factor: user.manage');
select is(public.get_my_profile() ->> 'aal', 'aal2', 'profile reports aal2');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000b2', 'aal1');
select ok(not core.has_permission('devotee.read'), 'restricted admin without second factor: no devotee.read');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000b3', 'aal1');
select ok(core.has_permission('devotee.read'), 'editor does not need the second factor');
select is((public.get_my_profile() ->> 'mfa_required')::boolean, false, 'editor profile: second factor not required');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000b3', 'aal1');
select ok(public.i_have_permission('devotee.read') and not public.i_have_permission('user.manage'),
  'i_have_permission answers for the caller only');

-- ---------------------------------------------------------------------------
-- 3. Role management
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000b3', 'aal2');
select throws_ok($$ select public.admin_create_role('viewer', 'Viewer') $$, '42501',
  'permission denied: role.manage', 'editor cannot create roles');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000b2', 'aal2');
select throws_ok($$ select public.admin_create_role('viewer', 'Viewer') $$, '42501',
  'permission denied: role.manage', 'restricted admin cannot create roles');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000b1', 'aal2');
select lives_ok($$ select public.admin_create_role('viewer', 'Viewer', 'Read only', false) $$, 'admin creates a role');
select throws_ok($$ select public.admin_create_role('Bad Code', 'x') $$, '22023',
  'role code must start with a letter and use only a-z, 0-9 and _', 'role code is validated');
select lives_ok($$ select public.admin_set_role_permissions('viewer', array['devotee.read', 'dashboard.view']) $$,
  'admin sets role permissions');
select set_eq(
  $$ select unnest(permissions) from public.admin_list_roles() where code = 'viewer' $$,
  array['dashboard.view', 'devotee.read'], 'role has exactly the chosen permissions');
select lives_ok($$ select public.admin_set_role_permissions('viewer', array['devotee.read']) $$,
  'admin removes a permission from a role');
select throws_ok($$ select public.admin_set_role_permissions('viewer', array['nope.nope']) $$, '22023',
  'unknown permission(s): nope.nope', 'unknown permissions are rejected');
select throws_ok($$ select public.admin_set_role_permissions('admin', array['devotee.read']) $$, '42501',
  'the admin role always has every permission', 'admin role permissions cannot be changed');
select throws_ok($$ select public.admin_update_role('admin', 'Admin', null, false) $$, '42501',
  'the admin role always requires the second factor', 'admin role keeps the second factor');

select public.admin_set_user_roles('00000000-0000-0000-0000-0000000000b4', array['viewer']);
select pg_temp.login_as('00000000-0000-0000-0000-0000000000b4', 'aal1');
select ok(core.has_permission('devotee.read') and not core.has_permission('dashboard.view'),
  'a user with the new role gets exactly its permissions');

-- New permissions added later are granted to Admin automatically.
reset role;
insert into core.permission (code, module, description) values ('test.thing', 'test', 'test only');
select ok(exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
                  where r.code = 'admin' and rp.permission_code = 'test.thing'),
  'a new permission is granted to admin');

-- ---------------------------------------------------------------------------
-- 4. Audit of role changes and admin helpers
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000b1', 'aal2');
select public.admin_record_mfa_reset('00000000-0000-0000-0000-0000000000b4');
reset role;
select ok(exists (select 1 from audit.audit_log where action = 'mfa_reset'
                  and record_id = '00000000-0000-0000-0000-0000000000b4'
                  and actor_id = '00000000-0000-0000-0000-0000000000b1'),
  'MFA reset is audited with the acting admin');
select ok(exists (select 1 from audit.audit_log where table_name = 'core.role_permission' and action = 'delete'
                  and actor_id = '00000000-0000-0000-0000-0000000000b1'),
  'removing a permission from a role is audited');

select * from finish();
rollback;
