-- pgTAP tests for M3: geography tree, branches, coverage history, staff areas.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(47);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000c1', 'admin3@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000c2', 'radmin3@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000c3', 'editor3@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000c4', 'plain3@test.local',  '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000c1', 'admin'),
             ('00000000-0000-0000-0000-0000000000c2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000c3', 'editor')) v(uid, code)
join core.role r on r.code = v.code;

create function pg_temp.login_as(p_uid uuid, p_aal text default 'aal2') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated', 'aal', p_aal)::text, true);
  execute 'set local role authenticated';
end $$;

create function pg_temp.gid(p_name text) returns uuid language sql security definer as $$
  select id from core.geo_unit where name = p_name order by level_id limit 1
$$;
grant execute on function pg_temp.gid(text) to authenticated;

-- Is the place with this id inside the place with this name?
create function pg_temp.under(p_id uuid, p_name text) returns boolean language sql security definer as $$
  select g.path <@ d.path from core.geo_unit g, core.geo_unit d where g.id = p_id and d.id = pg_temp.gid(p_name)
$$;
create function pg_temp.path_of(p_id uuid) returns text language sql security definer as $$
  select path::text from core.geo_unit where id = p_id
$$;
create function pg_temp.branch_code(p_id uuid) returns text language sql security definer as $$
  select code from core.branch where id = p_id
$$;
grant execute on function pg_temp.under(uuid, text), pg_temp.path_of(uuid), pg_temp.branch_code(uuid) to authenticated;

-- Results kept between steps.
create temp table t (k text primary key, v uuid);
grant all on t to authenticated;

-- ---------------------------------------------------------------------------
-- 1. Seed
-- ---------------------------------------------------------------------------
select is((select count(*)::int from core.geo_unit where level_id = 1), 1, 'one country is seeded');
select is((select count(*)::int from core.geo_unit g join core.geo_unit p on p.id = g.parent_id
           where p.name = 'India'), 36, 'India has 28 states and 8 union territories');
select is((select count(*)::int from core.geo_unit g join core.geo_unit p on p.id = g.parent_id
           where p.name = 'Gujarat'), 34, 'Gujarat has 34 districts');
select is((select name_gu from core.geo_unit where name = 'Vav-Tharad'), 'વાવ-થરાદ', 'Gujarati names are seeded');
select is((select count(*)::int from core.sansthan), 1, 'the Sansthan row exists');

-- ---------------------------------------------------------------------------
-- 2. Reading geography needs an active account
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c4', 'aal1');
select is((select count(*)::int from public.geo_children(null)), 1, 'any active user reads the top of the tree');
select is((select count(*)::int from public.geo_search('ahmed')), 1, 'search finds Ahmedabad');
select is((select full_name from public.geo_search('vav')), 'Vav-Tharad, Gujarat, India', 'search gives the full name');
select is((select count(*)::int from public.geo_search('અમદા')), 1, 'search works in Gujarati');
select is((select array_agg(a.name order by n) from public.geo_ancestors(pg_temp.gid('Surat')) with ordinality a(id, level, name, name_gu, n)),
  array['India', 'Gujarat', 'Surat'], 'ancestors come top first');
select throws_ok($$ select public.admin_geo_create(pg_temp.gid('Ahmedabad'), 'city', 'Sanand') $$,
  '42501', 'permission denied: geography.manage', 'a plain user cannot add places');
reset role;
select set_config('request.jwt.claims', '', true);
set local role authenticated;
select throws_ok($$ select * from public.geo_children(null) $$, '42501',
  'sign in with an active account', 'no reading without signing in');

-- ---------------------------------------------------------------------------
-- 3. Managing the tree
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c3');
select throws_ok($$ select public.admin_geo_create(pg_temp.gid('Ahmedabad'), 'city', 'Sanand') $$,
  '42501', 'permission denied: geography.manage', 'an editor cannot add places');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1', 'aal1');
select throws_ok($$ select public.admin_geo_create(pg_temp.gid('Ahmedabad'), 'city', 'Sanand') $$,
  '42501', 'permission denied: geography.manage', 'an admin without the second factor cannot add places');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1');
insert into t values ('amd_city', public.admin_geo_create(pg_temp.gid('Ahmedabad'), 'city', 'Ahmedabad City', 'અમદાવાદ શહેર'));
insert into t values ('maninagar', public.admin_geo_create((select v from t where k = 'amd_city'), 'area', 'Maninagar', null, array['380008']));
select ok(pg_temp.under((select v from t where k = 'maninagar'), 'Ahmedabad'),
  'a new place sits under its parent in the tree');
select is(core.geo_full_name((select v from t where k = 'maninagar')),
  'Maninagar, Ahmedabad City, Ahmedabad, Gujarat, India', 'full name is built from the tree');
select throws_ok($$ select public.admin_geo_create(pg_temp.gid('Ahmedabad'), 'city', ' ahmedabad city ') $$,
  '23505', 'a place with this name already exists here', 'two places with the same name under one parent are refused');
select throws_ok($$ select public.admin_geo_create(pg_temp.gid('Surat'), 'state', 'Wrong') $$,
  '22023', 'a geo unit must be at a lower level than its parent', 'a place cannot sit above its parent''s level');
select lives_ok($$ select public.admin_geo_create(pg_temp.gid('India'), 'city', 'Diu Town') $$,
  'levels can be skipped (a city directly under a country)');

-- Rename keeps the path; move changes it for the place and everything inside it.
create temp table before_path as select pg_temp.path_of((select v from t where k = 'maninagar')) as path;
select lives_ok($$ select public.admin_geo_update((select v from t where k = 'amd_city'), 'Amdavad City', 'અમદાવાદ શહેર', '{}', true) $$,
  'admin renames a place');
select is(pg_temp.path_of((select v from t where k = 'maninagar')),
  (select path from before_path), 'a rename does not change any path');
select lives_ok($$ select public.admin_geo_move((select v from t where k = 'amd_city'), pg_temp.gid('Surat')) $$,
  'admin moves a place');
select ok(pg_temp.under((select v from t where k = 'maninagar'), 'Surat'),
  'places inside a moved place move with it');
select throws_ok($$ select public.admin_geo_move((select v from t where k = 'amd_city'), (select v from t where k = 'maninagar')) $$,
  '22023', NULL, 'a place cannot be moved under itself');
select throws_ok($$ select public.admin_geo_update((select v from t where k = 'amd_city'), 'Amdavad City', null, '{}', false) $$,
  '22023', 'turn off the places inside it first', 'a place with active places inside cannot be turned off');
select lives_ok($$ select public.admin_geo_update((select v from t where k = 'maninagar'), 'Maninagar', null, '{}', false) $$,
  'a place with nothing inside can be turned off');
select is((select count(*)::int from public.geo_children((select v from t where k = 'amd_city'))), 0,
  'turned-off places are hidden by default');
select is((select count(*)::int from public.geo_children((select v from t where k = 'amd_city'), true)), 1,
  'turned-off places show when asked for');

reset role;
select throws_ok($$ delete from core.geo_unit where name = 'Maninagar' $$, '42501', NULL,
  'places are never deleted, even by the database owner');
select ok(exists (select 1 from audit.audit_log where table_name = 'core.geo_unit' and action = 'update'
                  and diff ? 'parent_id'), 'a move is written to the audit log');

-- ---------------------------------------------------------------------------
-- 4. Branches and coverage
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c3');
select throws_ok($$ select public.admin_branch_create('AMD', 'Ahmedabad') $$, '42501',
  'permission denied: branch.manage', 'an editor cannot add branches');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1');
select throws_ok($$ select public.admin_branch_create('a b', 'Bad') $$, '22023',
  'branch code must be 2 to 20 letters, numbers, - or _', 'branch code is checked');
insert into t values ('br_srt', public.admin_branch_create('srt', 'Surat Branch', 'સુરત શાખા'));
select is(pg_temp.branch_code((select v from t where k = 'br_srt')), 'SRT', 'branch code is stored in capitals');
insert into t values ('cov', public.admin_branch_add_coverage((select v from t where k = 'br_srt'), pg_temp.gid('Surat'), current_date - 30));
select throws_ok($$ select public.admin_branch_add_coverage((select v from t where k = 'br_srt'), pg_temp.gid('Surat')) $$,
  '23505', 'the branch already covers this place', 'a branch cannot cover the same place twice at once');
select is((select jsonb_array_length(coverage) from public.branch_list() where id = (select v from t where k = 'br_srt')), 1,
  'branch list shows current coverage');

-- ---------------------------------------------------------------------------
-- 5. Staff areas
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c3');
select ok(not core.geo_in_scope(pg_temp.gid('Ahmedabad')), 'an editor with no areas sees no area');
select throws_ok($$ select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000c3', array[pg_temp.gid('Ahmedabad')], '{}') $$,
  '42501', 'permission denied: user.manage', 'an editor cannot give themselves areas');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1');
select lives_ok($$ select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000c3',
                     array[pg_temp.gid('Ahmedabad')], array[(select v from t where k = 'br_srt')]) $$,
  'admin gives the editor a district and a branch');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c3');
select ok(core.geo_in_scope(pg_temp.gid('Ahmedabad')) and not core.geo_in_scope(pg_temp.gid('Rajkot')),
  'the editor sees their district and not others');
select ok(core.geo_in_scope((select v from t where k = 'maninagar')), 'the branch''s covered district includes places inside it');
select is(public.get_my_profile() -> 'scopes', '["Ahmedabad, Gujarat, India", "Surat Branch"]'::jsonb,
  'the profile lists the editor''s areas');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1');
select lives_ok($$ select public.admin_branch_end_coverage((select v from t where k = 'cov'), current_date - 1) $$,
  'admin ends the branch''s coverage');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c3');
select ok(not core.geo_in_scope(pg_temp.gid('Surat')), 'ended coverage no longer gives access');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1');
select is((select count(*)::int from public.branch_coverage_history((select v from t where k = 'br_srt')) where valid_to is not null), 1,
  'ended coverage stays in the history');
select ok(core.geo_in_scope(pg_temp.gid('Rajkot')), 'an admin with the second factor sees every area');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c1', 'aal1');
select ok(not core.has_global_scope(), 'an admin without the second factor does not see every area');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000c2');
select ok(core.has_global_scope(), 'a restricted admin sees every area');

select * from finish();
rollback;
