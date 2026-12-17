-- pgTAP tests for M10: devotee search, filters, paging and saved filters.
-- Results must respect the user's areas, admin-only filters need their
-- permission, and paging must neither skip nor repeat anyone.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(84);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin10@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000000a2', 'radmin10@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000a3', 'editor10@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000a4', 'editor10b@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000a5', 'self10@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000a1', 'admin'),
             ('00000000-0000-0000-0000-0000000000a2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000a3', 'editor'),
             ('00000000-0000-0000-0000-0000000000a4', 'editor'),
             ('00000000-0000-0000-0000-0000000000a5', 'devotee')) v(uid, code)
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
create function pg_temp.geo(p_name text) returns uuid language sql security definer as $$
  select id from core.geo_unit where name = p_name order by created_at limit 1 $$;
create function pg_temp.cat(p_name text) returns uuid language sql security definer as $$
  select id from core.category where name = p_name $$;
create function pg_temp.code(p_id uuid) returns text language sql security definer as $$
  select coalesce((select devotee_code from core.devotee where id = p_id),
                  (select family_code from core.family where id = p_id)) $$;
grant execute on function pg_temp.geo(text), pg_temp.cat(text), pg_temp.code(uuid) to authenticated;
create function pg_temp.dev(p jsonb) returns uuid language sql as $$ select public.devotee_create(p) $$;
grant execute on function pg_temp.dev(jsonb) to authenticated;
-- Full names of every match, in list order, across all pages.
create function pg_temp.names(p_filters jsonb) returns text[] language sql as $$
  select coalesce(array_agg(r ->> 'full_name' order by o), '{}')
  from jsonb_array_elements(public.devotee_find(p_filters, null, 200) -> 'rows') with ordinality x(r, o) $$;
create function pg_temp.total(p_filters jsonb) returns int language sql as $$
  select (public.devotee_find(p_filters) ->> 'total')::int $$;
create function pg_temp.row_of(p_filters jsonb, p_id uuid) returns jsonb language sql as $$
  select r from jsonb_array_elements(public.devotee_find(p_filters, null, 200) -> 'rows') r
  where (r ->> 'id')::uuid = p_id $$;
grant execute on function pg_temp.names(jsonb), pg_temp.total(jsonb), pg_temp.row_of(jsonb, uuid) to authenticated;

-- Setup by the admin. Branch AMD10 covers Ahmedabad, SRT10 covers Surat.
-- Editor A works in AMD10 and in Ahmedabad; editor B in SRT10.
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
insert into t values ('city', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Ahmedabad City 10'));
insert into t values ('mani', public.admin_geo_create(pg_temp.v('city'), 'area', 'Maninagar 10'));
insert into t values ('amd', public.admin_branch_create('AMD10', 'Ahmedabad Branch 10'));
insert into t values ('srt', public.admin_branch_create('SRT10', 'Surat Branch 10'));
select public.admin_branch_add_coverage(pg_temp.v('amd'), pg_temp.geo('Ahmedabad'), '2000-01-01');
select public.admin_branch_add_coverage(pg_temp.v('srt'), pg_temp.geo('Surat'), '2000-01-01');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000a3', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000a4', '{}', array[pg_temp.v('srt')]);

insert into t values ('ramesh', pg_temp.dev(jsonb_build_object(
  'first_name', 'Ramesh', 'surname', 'Patel', 'first_name_gu', 'રમેશ', 'surname_gu', 'પટેલ',
  'father_name', 'Mohanbhai', 'gender', 'male', 'date_of_birth', '1965-03-01', 'blood_group', 'B+',
  'branch_id', pg_temp.v('amd'), 'languages', jsonb_build_array('gu', 'hi'),
  'contacts', jsonb_build_array(
    jsonb_build_object('type', 'mobile', 'value', '+91 98250 11111', 'is_primary', true, 'is_whatsapp', true),
    jsonb_build_object('type', 'email', 'value', 'ramesh10@example.com')))));
insert into t values ('kokila', pg_temp.dev(jsonb_build_object(
  'first_name', 'Kokila', 'surname', 'Patel', 'gender', 'female', 'date_of_birth', '1968-05-01',
  'branch_id', pg_temp.v('amd'), 'languages', jsonb_build_array('hi'))));
insert into t values ('priya', pg_temp.dev(jsonb_build_object(
  'first_name', 'Priya', 'surname', 'Patil', 'gender', 'female', 'date_of_birth', '1995-01-01',
  'branch_id', pg_temp.v('amd'))));
insert into t values ('amit', pg_temp.dev(jsonb_build_object(
  'first_name', 'Amit', 'surname', 'Shah', 'gender', 'male', 'date_of_birth', '1993-01-01',
  'branch_id', pg_temp.v('srt'),
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '+91 98790 22222')))));
insert into t values ('nita', pg_temp.dev(jsonb_build_object(
  'first_name', 'Nita', 'surname', 'Desai', 'gender', 'female', 'date_of_birth', '1940-01-01',
  'branch_id', pg_temp.v('amd'))));
insert into t values ('kiran', pg_temp.dev(jsonb_build_object(
  'first_name', 'Kiran', 'surname', 'Mehta', 'gender', 'male', 'date_of_birth', '1980-01-01',
  'branch_id', pg_temp.v('amd'))));
insert into t values ('suresh', pg_temp.dev(jsonb_build_object(
  'first_name', 'Suresh', 'surname', 'Joshi', 'gender', 'male', 'date_of_birth', current_date - 15 * 365,
  'branch_id', pg_temp.v('srt'))));

-- Ramesh lives in Maninagar; Amit (Surat branch) is staying there for work.
select public.devotee_address_add(pg_temp.v('ramesh'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'full_address', '4 Pushpak Society', 'valid_from', '2000-01-01'));
select public.devotee_address_add(pg_temp.v('amit'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.geo('Surat'),
  'full_address', '9 Ring Road', 'valid_from', '2000-01-01'));
select public.devotee_address_add(pg_temp.v('amit'), jsonb_build_object(
  'address_type', 'temporary', 'geo_unit_id', pg_temp.v('mani'), 'full_address', 'Hostel room 12',
  'valid_from', '2026-06-01', 'stay_reason', 'employment'));

select public.devotee_mark_deceased(pg_temp.v('nita'), date '2026-01-01');
select public.devotee_archive(pg_temp.v('kiran'), 'Duplicate entry');
select public.devotee_set_association_status(pg_temp.v('kokila'), 'inactive', 'Not seen for a year');
select public.devotee_set_category(pg_temp.v('ramesh'), pg_temp.cat('Good'), 'Regular seva');
insert into t values ('sant', public.admin_sant_create('Pujya', 'Swami Ten'));
insert into t values ('seva', public.admin_seva_type_create('Kitchen 10'));
select public.devotee_add_sant(pg_temp.v('kokila'), pg_temp.v('sant'));
select public.devotee_add_seva(pg_temp.v('kokila'), pg_temp.v('seva'), 'experienced');
insert into t values ('fam', public.family_create('Patel family', null, pg_temp.v('amd')));
select public.family_add_member(pg_temp.v('fam'), pg_temp.v('ramesh'), 'birth');
select public.family_add_member(pg_temp.v('fam'), pg_temp.v('kokila'), 'marriage');
reset role;
update core.app_user set devotee_id = pg_temp.v('kokila') where id = '00000000-0000-0000-0000-0000000000a5';

-- ---------------------------------------------------------------------------
-- 1. Who may search
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a5');
select throws_ok($$ select public.devotee_find() $$, '42501', NULL, 'a devotee user cannot search');
select throws_ok($$ select * from public.saved_filter_list() $$, '42501', NULL, 'nor keep saved filters');
select throws_ok($$ select * from core.saved_filter $$, '42501', NULL, 'nor read the saved filter table');

-- ---------------------------------------------------------------------------
-- 2. Defaults, order and paging (admin, every area)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a1');
select is(pg_temp.total('{}'), 5, 'living, active devotees by default (BR-23)');
select is(pg_temp.names('{}'),
  array['Suresh Joshi', 'Kokila Patel', 'Ramesh Patel', 'Priya Patil', 'Amit Shah'],
  'in surname then first name order');
select is((public.devotee_find('{}', null, 2) -> 'rows') -> 0 ->> 'full_name', 'Suresh Joshi', 'page one starts at the top');
select ok(public.devotee_find('{}', null, 2) -> 'next' <> 'null'::jsonb, 'and says there is more');
select is(jsonb_array_length(public.devotee_find('{}', null, 2) -> 'rows'), 2, 'a page holds the asked number');
create temp table pages (n int, r jsonb);
grant all on pages to authenticated;
insert into pages select 1, public.devotee_find('{}', null, 2);
insert into pages select 2, public.devotee_find('{}', (select r -> 'next' from pages where n = 1), 2);
insert into pages select 3, public.devotee_find('{}', (select r -> 'next' from pages where n = 2), 2);
select is((select array_agg(x ->> 'full_name' order by n, o) from pages, jsonb_array_elements(r -> 'rows') with ordinality y(x, o)),
  array['Suresh Joshi', 'Kokila Patel', 'Ramesh Patel', 'Priya Patil', 'Amit Shah'],
  'three pages of two give everyone once, in order');
select is((select r -> 'next' from pages where n = 3), 'null'::jsonb, 'the last page has no next');
select is((select r -> 'total' from pages where n = 2), 'null'::jsonb, 'later pages skip the count');
select is((select r ->> 'total' from pages where n = 1)::int, 5, 'the first page carries the total');

-- A devotee added between pages appears in place, nobody is repeated.
insert into t values ('anil', pg_temp.dev(jsonb_build_object(
  'first_name', 'Anil', 'surname', 'Aaron', 'gender', 'male', 'branch_id', pg_temp.v('amd'))));
select is((select array_agg(x ->> 'full_name') from jsonb_array_elements(
            public.devotee_find('{}', (select r -> 'next' from pages where n = 1), 10) -> 'rows') x),
  array['Ramesh Patel', 'Priya Patil', 'Amit Shah'],
  'a new name before the cursor does not shift the next page');
select public.devotee_archive(pg_temp.v('anil'), 'Test entry');

select is(pg_temp.names('{"life": "deceased"}'), array['Nita Desai'], 'deceased only when asked');
select is(pg_temp.total('{"life": "any"}'), 6, 'or living and deceased together');
select is(pg_temp.total('{"archived": true}'), 7, 'an admin can include archived records');
select is((pg_temp.row_of('{"archived": true}', pg_temp.v('kiran')) ->> 'record_status'), 'archived',
  'which say they are archived');
select throws_ok($$ select public.devotee_find('{}', '{"s": "a"}') $$, '22023', NULL, 'a broken cursor is refused');
select throws_ok($$ select public.devotee_find('{}', '{"s": "a", "f": "b", "id": "x"}') $$, '22023', NULL,
  'and a cursor with a bad id');

-- ---------------------------------------------------------------------------
-- 3. Areas
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a3');
select is(pg_temp.names('{}'), array['Kokila Patel', 'Ramesh Patel', 'Priya Patil', 'Amit Shah'],
  'editor A sees Ahmedabad branch devotees and Amit, who stays in Ahmedabad');
select is(pg_temp.total('{"q": "joshi"}'), 0, 'but never Suresh in Surat, even by name');
select is(pg_temp.total('{"life": "deceased"}'), 1, 'Nita is in their area too');
select throws_ok($$ select public.devotee_find('{"archived": true}') $$, '42501', NULL,
  'an editor cannot include archived records');
select throws_ok($$ select public.devotee_find('{"association": ["inactive"]}') $$, '42501', NULL,
  'nor filter by association status');
select throws_ok($$ select public.devotee_find(jsonb_build_object('category_ids', jsonb_build_array(pg_temp.cat('Good')))) $$,
  '42501', NULL, 'nor by category');
select ok(not (pg_temp.row_of('{}', pg_temp.v('ramesh')) ? 'association_status'),
  'rows carry no admin-only fields');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a4');
select is(pg_temp.names('{}'), array['Suresh Joshi', 'Amit Shah'], 'editor B sees only the Surat branch');
select is(pg_temp.total('{"q": "ramesh"}'), 0, 'and cannot find Ramesh by name');
select is(pg_temp.total('{"q": "98250 11111"}'), 0, 'or by his phone number');

-- ---------------------------------------------------------------------------
-- 4. Free text
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a2');
select is(pg_temp.names('{"q": "Ramesh"}'), array['Ramesh Patel'], 'by first name, any case');
select is(pg_temp.names('{"q": "patel ramesh"}'), array['Ramesh Patel'], 'by words in any order');
select is(pg_temp.names('{"q": "mohanbhai"}'), array['Ramesh Patel'], 'by father''s name');
select is(pg_temp.names('{"q": "પટેલ"}'), array['Ramesh Patel'], 'by Gujarati name');
select is(pg_temp.names('{"q": "+91 98250 11111"}'), array['Ramesh Patel'], 'by mobile number as typed');
select is(pg_temp.names('{"q": "22222"}'), array['Amit Shah'], 'by part of a number');
select is(pg_temp.names('{"q": "123"}'), '{}'::text[], 'three digits are too few to match numbers');
select is(pg_temp.names('{"q": "RAMESH10@example.com"}'), array['Ramesh Patel'], 'by email');
select is(pg_temp.names(jsonb_build_object('q', pg_temp.code(pg_temp.v('ramesh')))),
  array['Ramesh Patel'], 'by devotee code');
select is(pg_temp.names('{"q": "patel family"}'), array['Kokila Patel', 'Ramesh Patel'], 'by family name');
select is(pg_temp.names(jsonb_build_object('q', pg_temp.code(pg_temp.v('fam')))),
  array['Kokila Patel', 'Ramesh Patel'], 'by family code');
select is(pg_temp.names('{"q": "patel"}'), array['Kokila Patel', 'Ramesh Patel', 'Priya Patil'],
  'one word also finds close spellings');
select is(pg_temp.names('{"q": "kokla"}'), array['Kokila Patel'], 'even with a letter missing');
select is(pg_temp.total('{"q": "%"}'), 0, 'a percent sign is a letter, not "everything"');
select is(pg_temp.total('{"q": "_"}'), 0, 'and so is an underscore');
select is(pg_temp.total('{"q": "   "}'), 5, 'blank text means no text filter');

-- ---------------------------------------------------------------------------
-- 5. Filters, alone and together
-- ---------------------------------------------------------------------------
select is(pg_temp.names('{"gender": "female"}'), array['Kokila Patel', 'Priya Patil'], 'gender');
select is(pg_temp.names('{"age_min": 30, "age_max": 34}'), array['Priya Patil', 'Amit Shah'], 'age range');
select is(pg_temp.names('{"age_max": 18}'), array['Suresh Joshi'], 'age up to');
select is(pg_temp.names('{"age_min": 60}'), array['Ramesh Patel'], 'age from');
select is(pg_temp.names('{"blood_groups": ["B+", "O-"]}'), array['Ramesh Patel'], 'blood group');
select is(pg_temp.names(jsonb_build_object('branch_ids', jsonb_build_array(pg_temp.v('srt')))),
  array['Suresh Joshi', 'Amit Shah'], 'branch');
select is(pg_temp.names(jsonb_build_object('geo_unit_id', pg_temp.v('mani'))),
  array['Ramesh Patel', 'Amit Shah'], 'area: home or temporary address there');
select is(pg_temp.names(jsonb_build_object('geo_unit_id', pg_temp.geo('Ahmedabad'))),
  array['Ramesh Patel', 'Amit Shah'], 'a district includes every place inside it');
select is(pg_temp.names(jsonb_build_object('geo_unit_id', pg_temp.v('mani'), 'address_types', jsonb_build_array('current_residential'))),
  array['Ramesh Patel'], 'address types narrow which addresses count');
select is(pg_temp.names('{"languages": ["gu"]}'), array['Ramesh Patel'], 'language');
select is(pg_temp.names(jsonb_build_object('sant_ids', jsonb_build_array(pg_temp.v('sant')))),
  array['Kokila Patel'], 'Sant');
select is(pg_temp.names(jsonb_build_object('seva_type_ids', jsonb_build_array(pg_temp.v('seva')))),
  array['Kokila Patel'], 'seva');
select is(pg_temp.names(jsonb_build_object('family_id', pg_temp.v('fam'))),
  array['Kokila Patel', 'Ramesh Patel'], 'family');
select is(pg_temp.names('{"living_away": true}'), array['Amit Shah'], 'living away from home');
select is(pg_temp.total('{"living_away": false}'), 4, 'or not');
select is(pg_temp.names(jsonb_build_object('category_ids', jsonb_build_array(pg_temp.cat('Good')))),
  array['Ramesh Patel'], 'a restricted admin can filter by category');
select is(pg_temp.names('{"association": ["inactive", "under_review"]}'), array['Kokila Patel'],
  'and by association status');
select is(pg_temp.names(jsonb_build_object('gender', 'female', 'family_id', pg_temp.v('fam'), 'q', 'patel')),
  array['Kokila Patel'], 'different filters must all hold');
select is(pg_temp.names(jsonb_build_object('life', 'any', 'branch_ids', jsonb_build_array(pg_temp.v('amd')), 'gender', 'female', 'age_min', 80)),
  array['Nita Desai'], 'including with deceased');

-- What a row shows.
select is(pg_temp.row_of('{}', pg_temp.v('ramesh')) ->> 'place', 'Maninagar 10', 'a row shows the home area');
select is(pg_temp.row_of('{}', pg_temp.v('ramesh')) ->> 'primary_mobile', '+919825011111', 'the main mobile');
select is(pg_temp.row_of('{}', pg_temp.v('ramesh')) ->> 'branch_name', 'Ahmedabad Branch 10', 'the branch');
select is((pg_temp.row_of('{}', pg_temp.v('amit')) ->> 'living_away')::boolean, true, 'and whether they live away');

-- ---------------------------------------------------------------------------
-- 6. Bad filters are refused, not ignored
-- ---------------------------------------------------------------------------
select throws_ok($$ select public.devotee_find('{"gendr": "male"}') $$, '22023', NULL, 'an unknown filter');
select throws_ok($$ select public.devotee_find('{"gender": "other"}') $$, '22023', NULL, 'a value that is not allowed');
select throws_ok($$ select public.devotee_find('{"age_min": 40, "age_max": 30}') $$, '22023', NULL, 'ages the wrong way round');
select throws_ok($$ select public.devotee_find('{"branch_ids": ["nope"]}') $$, '22023', NULL, 'an id that is not an id');
select throws_ok($$ select public.devotee_find(jsonb_build_object('geo_unit_id', gen_random_uuid())) $$, '22023', NULL,
  'a place that does not exist');
select throws_ok($$ select public.devotee_find('[]') $$, '22023', NULL, 'filters that are not an object');

-- ---------------------------------------------------------------------------
-- 7. Saved filters are personal
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000a3');
insert into t values ('sf', public.saved_filter_save(null, 'Women in Maninagar',
  jsonb_build_object('gender', 'female', 'geo_unit_id', pg_temp.v('mani'), 'q', '  ')));
select is((select filters from public.saved_filter_list() where id = pg_temp.v('sf')),
  jsonb_build_object('gender', 'female', 'geo_unit_id', pg_temp.v('mani')),
  'a saved filter keeps its filters, with empty ones dropped');
select throws_ok($$ select public.saved_filter_save(null, 'women in maninagar', '{"gender": "female"}') $$,
  '23505', NULL, 'two saved filters cannot share a name');
select throws_ok($$ select public.saved_filter_save(null, 'Nothing', '{"q": ""}') $$, '22023', NULL,
  'an empty filter is not saved');
select throws_ok($$ select public.saved_filter_save(null, 'Bad', '{"colour": "red"}') $$, '22023', NULL,
  'nor one with an unknown filter');
select lives_ok($$ select public.saved_filter_save(pg_temp.v('sf'), 'Women here', '{"gender": "female"}') $$,
  'its owner can change it');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a4');
select is((select count(*)::int from public.saved_filter_list()), 0, 'another user does not see it');
select throws_ok($$ select public.saved_filter_save(pg_temp.v('sf'), 'Mine now', '{"gender": "male"}') $$,
  'P0002', NULL, 'or change it');
select throws_ok($$ select public.saved_filter_delete(pg_temp.v('sf')) $$, 'P0002', NULL, 'or remove it');
select lives_ok($$ select public.saved_filter_save(null, 'Women here', '{"gender": "female"}') $$,
  'and may use the same name for their own');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000a3');
select lives_ok($$ select public.saved_filter_delete(pg_temp.v('sf')) $$, 'its owner can remove it');

select * from finish();
rollback;
