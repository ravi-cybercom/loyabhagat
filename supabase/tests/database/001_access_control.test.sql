-- pgTAP tests for M1: foundation, roles, permissions, audit.
-- Run with `supabase test db` (or scripts/test-db-plain-postgres.sh).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(34);

-- ---------------------------------------------------------------------------
-- Fixtures: one auth user per role, plus a user with no role.
-- ---------------------------------------------------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@test.local',      '{"full_name":"Test Admin"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'radmin@test.local',     '{"full_name":"Test Restricted"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'editor@test.local',     '{"full_name":"Test Editor"}'),
  ('00000000-0000-0000-0000-0000000000a4', 'devotee@test.local',    '{"full_name":"Test Devotee"}'),
  ('00000000-0000-0000-0000-0000000000a5', 'nobody@test.local',     '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000a1', 'admin'),
             ('00000000-0000-0000-0000-0000000000a2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000a3', 'editor'),
             ('00000000-0000-0000-0000-0000000000a4', 'devotee')) v(uid, code)
join core.role r on r.code = v.code;

-- Sessions here are verified with a second factor (aal2); M2 tests cover aal1.
create function pg_temp.login_as(p_uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end $$;

create function pg_temp.logout() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end $$;

-- ---------------------------------------------------------------------------
-- 1. Structure and lock-down
-- ---------------------------------------------------------------------------
select has_schema('core');
select has_schema('audit');

select is(
  (select count(*)::int from pg_tables where schemaname = 'core' and not rowsecurity),
  0, 'RLS is enabled on every table in core');

select is(
  (select count(*)::int from information_schema.role_table_grants
   where table_schema in ('core', 'audit') and grantee in ('anon', 'authenticated')),
  0, 'anon/authenticated have no table privileges in core or audit');

-- ---------------------------------------------------------------------------
-- 2. Seeded roles and permissions
-- ---------------------------------------------------------------------------
select set_eq(
  $$ select code from core.role where is_system $$,
  array['admin', 'restricted_admin', 'editor', 'devotee'],
  'four system roles exist');

select is(
  (select count(*)::int from core.role_permission rp join core.role r on r.id = rp.role_id where r.code = 'admin'),
  (select count(*)::int from core.permission),
  'admin has every permission');

select ok(
  not exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
              where r.code = 'restricted_admin' and rp.permission_code = 'photo.view_female'),
  'restricted admin does not have photo.view_female');

select ok(
  exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
          where r.code = 'restricted_admin' and rp.permission_code = 'photo.view_male'),
  'restricted admin has photo.view_male');

select ok(
  not exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
              where r.code = 'editor' and rp.permission_code in
                ('user.manage', 'devotee.association_status.update', 'category.manage', 'admin_note.read')),
  'editor has no admin-only permissions by default');

select set_eq(
  $$ select rp.permission_code from core.role_permission rp join core.role r on r.id = rp.role_id where r.code = 'devotee' $$,
  array['self.family.read', 'self.read', 'self.request_change'],
  'devotee role is self-service only');

-- ---------------------------------------------------------------------------
-- 3. New auth users get an app_user row with no roles
-- ---------------------------------------------------------------------------
select is(
  (select display_name from core.app_user where id = '00000000-0000-0000-0000-0000000000a1'),
  'Test Admin', 'app_user created from auth.users with display name');

select ok(
  not exists (select 1 from core.user_role where user_id = '00000000-0000-0000-0000-0000000000a5'),
  'a new user has no roles');

-- ---------------------------------------------------------------------------
-- 4. Permission checks per role (as each signed-in user)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
select ok(core.has_permission('user.manage'), 'admin: user.manage');
select ok(core.has_permission('photo.view_female'), 'admin: photo.view_female');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a2');
select ok(not core.has_permission('photo.view_female'), 'restricted admin: no photo.view_female');
select ok(core.has_permission('devotee.association_status.update'), 'restricted admin: association status');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a3');
select ok(core.has_permission('devotee.create'), 'editor: devotee.create');
select ok(not core.has_permission('user.manage'), 'editor: no user.manage');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a5');
select is((public.get_my_profile() -> 'permissions'), '[]'::jsonb, 'user with no role has no permissions');

-- ---------------------------------------------------------------------------
-- 5. Direct table access is impossible for app users
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
select throws_ok(
  $$ select * from core.app_user $$,
  '42501', null, 'even an admin cannot select core tables directly');
select throws_ok(
  $$ insert into core.user_role (user_id, role_id) values ('00000000-0000-0000-0000-0000000000a5', 1) $$,
  '42501', null, 'even an admin cannot write core tables directly');
select throws_ok(
  $$ select core.bootstrap_admin('nobody@test.local') $$,
  '42501', null, 'bootstrap_admin is not callable from the app');

-- ---------------------------------------------------------------------------
-- 6. User management functions
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a3');
select throws_ok(
  $$ select public.admin_set_user_roles('00000000-0000-0000-0000-0000000000a5', array['admin']) $$,
  '42501', 'permission denied: user.manage', 'editor cannot assign roles (cannot make themselves admin)');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a2');
select throws_ok(
  $$ select * from public.admin_list_users() $$,
  '42501', 'permission denied: user.manage', 'restricted admin cannot manage users');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
select lives_ok(
  $$ select public.admin_set_user_roles('00000000-0000-0000-0000-0000000000a5', array['editor']) $$,
  'admin can assign a role');
select lives_ok(
  $$ select public.admin_set_user_permissions('00000000-0000-0000-0000-0000000000a5', array['devotee.association_status.update']) $$,
  'admin can grant an extra permission to one user');
select throws_ok(
  $$ select public.admin_set_user_roles('00000000-0000-0000-0000-0000000000a1', array['editor']) $$,
  '42501', 'you cannot remove your own admin role', 'admin cannot remove their own admin role');
select throws_ok(
  $$ select public.admin_set_user_roles('00000000-0000-0000-0000-0000000000a5', array['superuser']) $$,
  '22023', 'unknown role(s): superuser', 'unknown roles are rejected');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a5');
select ok(core.has_permission('devotee.create') and core.has_permission('devotee.association_status.update'),
  'role and per-user permission both apply');

-- Deactivated users lose every permission immediately.
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
select public.admin_set_user_active('00000000-0000-0000-0000-0000000000a5', false, 'test');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a5');
select ok(not core.has_permission('devotee.create'), 'deactivated user has no permissions');

-- ---------------------------------------------------------------------------
-- 7. Audit log
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
select public.record_login();
select pg_temp.logout();

select ok(
  exists (select 1 from audit.audit_log
          where action = 'login' and actor_id = '00000000-0000-0000-0000-0000000000a1'),
  'login is audited');
select ok(
  exists (select 1 from audit.audit_log
          where table_name = 'core.user_role' and action = 'insert'
            and actor_id = '00000000-0000-0000-0000-0000000000a1'
            and diff -> 'new' ->> 'user_id' = '00000000-0000-0000-0000-0000000000a5'),
  'role assignment is audited with the acting admin');
select throws_ok(
  $$ update audit.audit_log set action = 'tampered' $$,
  '42501', 'audit_log is append-only', 'audit rows cannot be changed, even by the owner');
select throws_ok(
  $$ delete from audit.audit_log $$,
  '42501', 'audit_log is append-only', 'audit rows cannot be deleted, even by the owner');

select * from finish();
rollback;
