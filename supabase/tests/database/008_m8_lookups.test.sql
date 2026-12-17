-- pgTAP tests for M8: categories, Sants, seva types and their links to
-- devotees. Acceptance: a devotee cannot see categories; history is kept;
-- Sant, seva and category data is ready for filters.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(87);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000081', 'admin8@test.local',   '{}'),
  ('00000000-0000-0000-0000-000000000082', 'radmin8@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000083', 'editor8@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000084', 'editor8b@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000085', 'self8@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-000000000081', 'admin'),
             ('00000000-0000-0000-0000-000000000082', 'restricted_admin'),
             ('00000000-0000-0000-0000-000000000083', 'editor'),
             ('00000000-0000-0000-0000-000000000084', 'editor'),
             ('00000000-0000-0000-0000-000000000085', 'devotee')) v(uid, code)
join core.role r on r.code = v.code;

create function pg_temp.login_as(p_uid uuid, p_aal text default 'aal2') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated', 'aal', p_aal)::text, true);
  execute 'set local role authenticated';
end $$;

create temp table t (k text primary key, v uuid);
grant all on t to authenticated;
create function pg_temp.v(p_k text) returns uuid language sql as $$ select v from t where k = p_k $$;
grant execute on function pg_temp.v(text) to authenticated;
create function pg_temp.cat(p_name text) returns uuid language sql security definer as $$
  select id from core.category where name = p_name $$;
create function pg_temp.seva(p_name text) returns uuid language sql security definer as $$
  select id from core.seva_type where name = p_name $$;
grant execute on function pg_temp.cat(text), pg_temp.seva(text) to authenticated;
create function pg_temp.obj(p_sant uuid, p_photo uuid, p_thumb boolean default false) returns text
  language sql immutable as $$
  select p_sant::text || '/' || p_photo::text || case when p_thumb then '_thumb' else '' end || '.jpg' $$;
grant execute on function pg_temp.obj(uuid, uuid, boolean) to authenticated;

-- Setup by the admin: editor A works in AMD8, editor B in SRT8. The admin's
-- own login is linked to Ravi; the devotee user to Jay.
select pg_temp.login_as('00000000-0000-0000-0000-000000000081');
insert into t values ('amd_b', public.admin_branch_create('AMD8', 'Ahmedabad Branch 8'));
insert into t values ('srt_b', public.admin_branch_create('SRT8', 'Surat Branch 8'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000083', '{}', array[pg_temp.v('amd_b')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000084', '{}', array[pg_temp.v('srt_b')]);
insert into t values ('jay', public.devotee_create(jsonb_build_object(
  'first_name', 'Jay', 'surname', 'Patel', 'gender', 'male', 'branch_id', pg_temp.v('amd_b'))));
insert into t values ('ravi', public.devotee_create(jsonb_build_object(
  'first_name', 'Ravi', 'surname', 'Joshi', 'gender', 'male', 'branch_id', pg_temp.v('amd_b'))));
insert into t values ('p1', gen_random_uuid()), ('p2', gen_random_uuid());
reset role;
update core.app_user set devotee_id = pg_temp.v('jay')  where id = '00000000-0000-0000-0000-000000000085';
update core.app_user set devotee_id = pg_temp.v('ravi') where id = '00000000-0000-0000-0000-000000000081';

-- ---------------------------------------------------------------------------
-- 1. Seeds and permissions
-- ---------------------------------------------------------------------------
select is((select array_agg(name order by sort_order) from core.category),
  array['Good', 'Better', 'Best', 'Fresher'], 'the four categories are seeded in order');
select is((select count(*)::int from core.seva_type), 9, 'the nine seva examples are seeded');
select is((select public from storage.buckets where id = 'sant-photos'), false, 'the Sant photo bucket is private');
select ok((select count(*) = 4 from core.role_permission rp join core.role r on r.id = rp.role_id
           where r.code = 'restricted_admin'
             and rp.permission_code in ('category.read', 'category.manage', 'sant.manage', 'seva.manage')),
  'the Restricted Admin manages categories, Sants and seva');
select ok(not exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
                      where r.code in ('editor', 'devotee')
                        and rp.permission_code in ('category.read', 'category.manage', 'sant.manage', 'seva.manage')),
  'editors and devotees get none of these by default');

-- ---------------------------------------------------------------------------
-- 2. The category list
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000085');
select throws_ok($$ select * from public.category_list() $$, '42501', NULL, 'a devotee cannot see categories');
select throws_ok($$ select public.devotee_category(pg_temp.v('jay')) $$, '42501', NULL,
  'nor the category on their own record');
select throws_ok($$ select * from core.category $$, '42501', NULL, 'nor read the table directly');

select pg_temp.login_as('00000000-0000-0000-0000-000000000083');
select throws_ok($$ select * from public.category_list() $$, '42501', NULL, 'an editor cannot see categories');
select throws_ok($$ select public.admin_category_create('Seeker') $$, '42501', NULL, 'nor add one');

select pg_temp.login_as('00000000-0000-0000-0000-000000000082');
select is((select count(*)::int from public.category_list()), 4, 'the Restricted Admin sees the categories');
select is((select devotee_count from public.category_list() where name = 'Good'), 0::bigint,
  'with how many devotees are in each');
insert into t values ('seeker', public.admin_category_create('Seeker', 'જિજ્ઞાસુ'));
select is((select sort_order from public.category_list() where name = 'Seeker'), 5, 'a new category goes last');
select throws_ok($$ select public.admin_category_create(' seeker ') $$, '23505',
  'a category with this name already exists', 'names are unique, ignoring case and spaces');
select throws_ok($$ select public.admin_category_create('  ') $$, '22023', 'enter a name', 'a name is required');
select throws_ok($$ select public.admin_category_reorder(array[pg_temp.v('seeker')]) $$, '22023',
  'list every category exactly once', 'reordering must name every category');
select lives_ok($$ select public.admin_category_reorder(array[pg_temp.v('seeker'), pg_temp.cat('Fresher'),
    pg_temp.cat('Best'), pg_temp.cat('Better'), pg_temp.cat('Good')]) $$, 'the categories are reordered');
select is((select name from public.category_list() order by sort_order limit 1), 'Seeker', 'and the new order holds');

-- ---------------------------------------------------------------------------
-- 3. A devotee's category, with history
-- ---------------------------------------------------------------------------
select is(public.devotee_category(pg_temp.v('jay')) -> 'current', 'null'::jsonb, 'Jay starts with no category');
select is((public.devotee_category(pg_temp.v('jay')) ->> 'can_change')::boolean, true,
  'the Restricted Admin may set it');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Good'), ' ') $$,
  '22023', 'give a reason for the change', 'a reason is required');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Good'), 'x', current_date + 1) $$,
  '22023', 'the start date cannot be in the future', 'the start cannot be in the future');
select lives_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Good'), 'Regular at sabha',
    current_date - 30) $$, 'Jay is put in Good');
select is(public.devotee_category(pg_temp.v('jay')) #>> '{current,name}', 'Good', 'and shows as Good');
select is((select devotee_count from public.category_list() where name = 'Good'), 1::bigint, 'Good now counts Jay');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Good'), 'again') $$,
  '22023', 'the devotee already has this category', 'giving the same category again is refused');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Best'), 'x', current_date - 60) $$,
  '22023', 'the start date is before the current category began', 'a change cannot start before the current one');
select lives_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Best'), 'Leads seva') $$,
  'Jay moves to Best');
select is(jsonb_array_length(public.devotee_category(pg_temp.v('jay')) -> 'history'), 2, 'both categories are in history');
select is(public.devotee_category(pg_temp.v('jay')) #>> '{history,1,valid_to}', current_date::text,
  'Good was closed today');
select is(public.devotee_category(pg_temp.v('jay')) #>> '{history,1,end_reason}', 'Leads seva',
  'with the reason for the change');
select lives_ok($$ select public.admin_category_update(pg_temp.cat('Best'), 'Best', 'શ્રેષ્ઠ', false) $$,
  'Best is switched off');
select is(public.devotee_category(pg_temp.v('jay')) #>> '{current,name}', 'Best',
  'a switched-off category stays on the devotee');
select ok(not exists (select 1 from public.category_list() where name = 'Best'), 'and leaves the active list');
select ok(exists (select 1 from public.category_list(true) where name = 'Best'), 'but stays in the full list');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('ravi'), pg_temp.cat('Best'), 'x') $$,
  '22023', 'category not found or switched off', 'nobody new can get a switched-off category');
select lives_ok($$ select public.devotee_set_category(pg_temp.v('jay'), null, 'Moved away') $$,
  'Jay''s category is taken off');
select is(public.devotee_category(pg_temp.v('jay')) -> 'current', 'null'::jsonb, 'Jay has no category now');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('jay'), null, 'again') $$,
  '22023', 'this devotee has no category', 'taking it off twice is refused');
select lives_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Fresher'), 'Back again') $$,
  'Jay is put in Fresher');
reset role;
select is((select current_category_id from core.devotee_admin_profile where devotee_id = pg_temp.v('jay')),
  pg_temp.cat('Fresher'), 'the profile''s current category follows the open assignment, for filters');
select is((select count(*)::int from core.devotee_category_assignment where devotee_id = pg_temp.v('jay')), 3,
  'every assignment is kept');
select throws_ok($$ update core.devotee_category_assignment set reason = 'rewritten' where devotee_id = pg_temp.v('jay') $$,
  '42501', NULL, 'category history cannot be rewritten');
select throws_ok($$ delete from core.devotee_category_assignment where devotee_id = pg_temp.v('jay') $$,
  '42501', NULL, 'nor deleted');

-- BR-31: nobody reads or changes the category on their own record.
select pg_temp.login_as('00000000-0000-0000-0000-000000000081');
select is(public.devotee_category(pg_temp.v('ravi')), NULL, 'the admin cannot see the category on their own record');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('ravi'), pg_temp.cat('Good'), 'x') $$,
  '42501', NULL, 'nor set it');

-- An editor in the devotee's area still sees no category.
select pg_temp.login_as('00000000-0000-0000-0000-000000000083');
select is(public.devotee_category(pg_temp.v('jay')), NULL, 'an editor sees no category on the profile');
select throws_ok($$ select public.devotee_set_category(pg_temp.v('jay'), pg_temp.cat('Good'), 'x') $$,
  '42501', NULL, 'and cannot set one');

-- ---------------------------------------------------------------------------
-- 4. Sants
-- ---------------------------------------------------------------------------
select throws_ok($$ select public.admin_sant_create(null, 'Shastri Swami') $$, '42501', NULL, 'an editor cannot add a Sant');

select pg_temp.login_as('00000000-0000-0000-0000-000000000085');
select throws_ok($$ select * from public.sant_list() $$, '42501', NULL, 'a devotee user cannot list Sants yet');

select pg_temp.login_as('00000000-0000-0000-0000-000000000082');
select throws_ok($$ select public.admin_sant_create('Pujya', ' ') $$, '22023', 'enter a name', 'a Sant needs a name');
insert into t values ('shastri', public.admin_sant_create('Pujya', 'Shastri Swami', 'શાસ્ત્રી સ્વામી', 'Visits monthly'));
insert into t values ('kothari', public.admin_sant_create(null, 'Kothari Swami'));
insert into t values ('sb1', public.admin_sant_add_branch(pg_temp.v('shastri'), pg_temp.v('amd_b'), current_date - 100));
select throws_ok($$ select public.admin_sant_add_branch(pg_temp.v('shastri'), pg_temp.v('amd_b')) $$, '23505',
  'the Sant is already linked to this branch', 'a Sant is linked to a branch once at a time');
select lives_ok($$ select public.admin_sant_end_branch(pg_temp.v('sb1')) $$, 'the branch link is ended');
select lives_ok($$ select public.admin_sant_add_branch(pg_temp.v('shastri'), pg_temp.v('srt_b')) $$,
  'and a new branch is added');
select is((select count(*)::int from public.sant_branch_history(pg_temp.v('shastri'))), 2,
  'both branch links are kept as history');
select is((select jsonb_array_length(branches) from public.sant_list() where id = pg_temp.v('shastri')), 1,
  'the list shows only the current branch');
select throws_ok($$ select public.admin_sant_photo_register(pg_temp.v('shastri'), pg_temp.v('p1')) $$, '22023',
  'upload the photo and its thumbnail first', 'a photo is registered only after it is uploaded');
select ok(core.sant_object_writable(pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'))),
  'the Restricted Admin may upload a Sant photo');
select ok(not core.sant_object_writable(pg_temp.obj(gen_random_uuid(), pg_temp.v('p1'))),
  'but not for a Sant that does not exist');
insert into storage.objects (bucket_id, name) values
  ('sant-photos', pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'))),
  ('sant-photos', pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'), true));
select lives_ok($$ select public.admin_sant_photo_register(pg_temp.v('shastri'), pg_temp.v('p1')) $$,
  'the uploaded photo is registered');
select is((select photo ->> 'thumb_path' from public.sant_list() where id = pg_temp.v('shastri')),
  pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'), true), 'and the list gives its thumbnail');
select ok(not core.sant_object_writable(pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'))),
  'the current photo cannot be uploaded over');

select pg_temp.login_as('00000000-0000-0000-0000-000000000083');
select is((select count(*)::int from public.sant_list()), 2, 'an editor sees the Sant list, to pick from');
select is((select notes from public.sant_list() where id = pg_temp.v('shastri')), NULL, 'but not the admin notes');
select ok(core.sant_object_readable(pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'), true)),
  'and may see the Sant''s photo');
select ok(not core.sant_object_writable(pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p2'))),
  'but may not upload one');
select pg_temp.login_as('00000000-0000-0000-0000-000000000085');
select ok(not core.sant_object_readable(pg_temp.obj(pg_temp.v('shastri'), pg_temp.v('p1'), true)),
  'a devotee user cannot read Sant photos yet');

-- ---------------------------------------------------------------------------
-- 5. Seva types
-- ---------------------------------------------------------------------------
select throws_ok($$ select * from public.seva_type_list() $$, '42501', NULL, 'a devotee user cannot list seva types yet');
select pg_temp.login_as('00000000-0000-0000-0000-000000000083');
select is((select count(*)::int from public.seva_type_list()), 9, 'an editor sees the seva types');
select throws_ok($$ select public.admin_seva_type_create('Music Seva') $$, '42501', NULL, 'but cannot add one');
select pg_temp.login_as('00000000-0000-0000-0000-000000000082');
insert into t values ('music', public.admin_seva_type_create('Music Seva', 'સંગીત સેવા'));
select is((select sort_order from public.seva_type_list() where name = 'Music Seva'), 10, 'a new seva type goes last');
select throws_ok($$ select public.admin_seva_type_create('music seva') $$, '23505',
  'a seva type with this name already exists', 'seva names are unique');
select lives_ok($$ select public.admin_sant_update(pg_temp.v('kothari'), null, 'Kothari Swami', null, null, false) $$,
  'Kothari Swami is switched off');

-- ---------------------------------------------------------------------------
-- 6. A devotee's Sants and seva
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000083');
insert into t values ('js', public.devotee_add_sant(pg_temp.v('jay'), pg_temp.v('shastri')));
select throws_ok($$ select public.devotee_add_sant(pg_temp.v('jay'), pg_temp.v('shastri')) $$, '23505',
  'the devotee is already linked to this Sant', 'a Sant is linked once at a time');
select throws_ok($$ select public.devotee_add_sant(pg_temp.v('jay'), pg_temp.v('kothari')) $$, '22023',
  'Sant not found or switched off', 'a switched-off Sant cannot be picked');
insert into t values ('jf', public.devotee_add_seva(pg_temp.v('jay'), pg_temp.seva('Food Seva'), 'experienced'));
select throws_ok($$ select public.devotee_add_seva(pg_temp.v('jay'), pg_temp.seva('Temple Seva'), 'guru') $$, '22023',
  'unknown level', 'only the known levels are taken');
select lives_ok($$ select public.devotee_set_seva_level(pg_temp.v('jf'), 'can_help') $$, 'the level is changed');
select throws_ok($$ select public.devotee_end_seva(pg_temp.v('jf'), '') $$, '22023', 'give a reason',
  'ending a seva needs a reason');
select lives_ok($$ select public.devotee_end_seva(pg_temp.v('jf'), 'Busy with studies') $$, 'the seva is ended');
select lives_ok($$ select public.devotee_add_seva(pg_temp.v('jay'), pg_temp.seva('Food Seva')) $$,
  'and can be added again later');
select is(jsonb_array_length(public.devotee_sant_seva(pg_temp.v('jay')) -> 'sevas'), 2,
  'the ended seva stays in history beside the new one');
select is((public.devotee_sant_seva(pg_temp.v('jay')) ->> 'can_edit')::boolean, true,
  'the editor in Jay''s area may change his Sants and seva');
select is(public.devotee_sant_seva(pg_temp.v('jay')) #>> '{sants,0,name}', 'Shastri Swami', 'Jay shows his Sant');

select pg_temp.login_as('00000000-0000-0000-0000-000000000084');
select throws_ok($$ select public.devotee_sant_seva(pg_temp.v('jay')) $$, 'P0002', 'devotee not found',
  'an editor outside Jay''s area cannot see his Sants and seva');
select throws_ok($$ select public.devotee_add_sant(pg_temp.v('jay'), pg_temp.v('shastri')) $$, 'P0002',
  'devotee not found', 'nor change them');

reset role;
select throws_ok($$ delete from core.devotee_sant where devotee_id = pg_temp.v('jay') $$, '42501', NULL,
  'Sant links are never deleted');
select is((select count(distinct d.devotee_id)::int from core.devotee_seva d
           where d.seva_type_id = pg_temp.seva('Food Seva') and d.valid_to is null), 1,
  'filters can find devotees by current seva');

select * from finish();
rollback;
