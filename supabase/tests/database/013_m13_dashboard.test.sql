-- pgTAP tests for M13: the dashboard.
-- Counts only inside the caller's areas, the same answer as the devotee list
-- for the same filters, deceased left out of the association totals, and
-- admin-only parts only for those allowed to see them.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(46);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000013a1', 'admin13@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000013a2', 'radmin13@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000013a3', 'editor13a@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000013a6', 'self13@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000013a1', 'admin'),
             ('00000000-0000-0000-0000-0000000013a2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000013a3', 'editor'),
             ('00000000-0000-0000-0000-0000000013a6', 'devotee')) v(uid, code)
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
grant execute on function pg_temp.geo(text), pg_temp.cat(text) to authenticated;
create function pg_temp.dev(p jsonb) returns uuid language sql as $$ select public.devotee_create(p) $$;
create function pg_temp.addr(p_dev uuid, p jsonb) returns uuid language sql as $$
  select public.devotee_address_add(p_dev, p) $$;
grant execute on function pg_temp.dev(jsonb), pg_temp.addr(uuid, jsonb) to authenticated;

create function pg_temp.dash(p_filters jsonb default '{}') returns jsonb language sql as $$
  select public.dashboard_stats(p_filters) $$;
create function pg_temp.n(p_filters jsonb, p_key text) returns int language sql as $$
  select (public.dashboard_stats(p_filters) ->> p_key)::int $$;
create function pg_temp.list_total(p_filters jsonb) returns int language sql as $$
  select (public.devotee_find(p_filters) ->> 'total')::int $$;
grant execute on function pg_temp.dash(jsonb), pg_temp.n(jsonb, text), pg_temp.list_total(jsonb) to authenticated;

-- Setup by the admin. Branch AMD13 covers Ahmedabad, SRT13 covers Surat.
-- The editor works in AMD13 and in Ahmedabad.
select pg_temp.login_as('00000000-0000-0000-0000-0000000013a1');
insert into t values ('amdcity', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Ahmedabad City 13'));
insert into t values ('mani', public.admin_geo_create(pg_temp.v('amdcity'), 'area', 'Maninagar 13'));
insert into t values ('srtcity', public.admin_geo_create(pg_temp.geo('Surat'), 'city', 'Surat City 13'));
insert into t values ('mumbai', public.admin_geo_create(pg_temp.geo('Maharashtra'), 'district', 'Mumbai 13'));
insert into t values ('amd', public.admin_branch_create('AMD13', 'Ahmedabad Branch 13'));
insert into t values ('srt', public.admin_branch_create('SRT13', 'Surat Branch 13'));
select public.admin_branch_add_coverage(pg_temp.v('amd'), pg_temp.geo('Ahmedabad'), '2000-01-01');
select public.admin_branch_add_coverage(pg_temp.v('srt'), pg_temp.geo('Surat'), '2000-01-01');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000013a3', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);
insert into t values ('seva', public.admin_seva_type_create('Kitchen 13'));
insert into t values ('sant', public.admin_sant_create('Swami', 'Sant 13'));

-- Ramesh lives in Ahmedabad but is from Surat (outside his home city).
insert into t values ('ramesh', pg_temp.dev(jsonb_build_object(
  'first_name', 'Ramesh', 'surname', 'Trivedi', 'gender', 'male', 'branch_id', pg_temp.v('amd'),
  'date_of_birth', '1960-01-01')));
-- Kokila rents in Ahmedabad, is from Ahmedabad, and is away in Mumbai.
insert into t values ('kokila', pg_temp.dev(jsonb_build_object(
  'first_name', 'Kokila', 'surname', 'Trivedi', 'gender', 'female', 'branch_id', pg_temp.v('amd'),
  'date_of_birth', (current_date - interval '41 years')::date)));
-- Amit is a teenager in Surat.
insert into t values ('amit', pg_temp.dev(jsonb_build_object(
  'first_name', 'Amit', 'surname', 'Vora', 'gender', 'male', 'branch_id', pg_temp.v('srt'),
  'date_of_birth', (current_date - interval '16 years')::date)));
-- Hari has no date of birth.
insert into t values ('hari', pg_temp.dev(jsonb_build_object(
  'first_name', 'Hari', 'surname', 'Bhatt', 'gender', 'male', 'branch_id', pg_temp.v('amd'))));
-- Nita has died; Kiran's record is archived.
insert into t values ('nita', pg_temp.dev(jsonb_build_object(
  'first_name', 'Nita', 'surname', 'Vyas', 'gender', 'female', 'branch_id', pg_temp.v('amd'))));
insert into t values ('kiran', pg_temp.dev(jsonb_build_object(
  'first_name', 'Kiran', 'surname', 'Dave', 'gender', 'male', 'branch_id', pg_temp.v('amd'))));

select pg_temp.addr(pg_temp.v('ramesh'), jsonb_build_object('address_type', 'current_residential',
  'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'), 'valid_from', '2000-01-01'));
select pg_temp.addr(pg_temp.v('ramesh'), jsonb_build_object('address_type', 'permanent',
  'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.v('srtcity'), 'valid_from', '2000-01-01'));
select pg_temp.addr(pg_temp.v('kokila'), jsonb_build_object('address_type', 'current_residential',
  'house_ownership', 'rented', 'geo_unit_id', pg_temp.v('mani'), 'valid_from', '2000-01-01'));
select pg_temp.addr(pg_temp.v('kokila'), jsonb_build_object('address_type', 'permanent',
  'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.v('amdcity'), 'valid_from', '2000-01-01'));
select pg_temp.addr(pg_temp.v('kokila'), jsonb_build_object('address_type', 'temporary',
  'geo_unit_id', pg_temp.v('mumbai'), 'valid_from', '2026-06-01', 'stay_reason', 'employment'));
select pg_temp.addr(pg_temp.v('amit'), jsonb_build_object('address_type', 'current_residential',
  'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('srtcity'), 'valid_from', '2000-01-01'));
select pg_temp.addr(pg_temp.v('hari'), jsonb_build_object('address_type', 'current_residential',
  'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'), 'valid_from', '2000-01-01'));
select pg_temp.addr(pg_temp.v('nita'), jsonb_build_object('address_type', 'current_residential',
  'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'), 'valid_from', '2000-01-01'));

insert into t values ('fam', public.family_create('Trivedi 13', null, pg_temp.v('amd')));
select public.family_add_member(pg_temp.v('fam'), pg_temp.v('ramesh'), 'birth');
select public.family_add_member(pg_temp.v('fam'), pg_temp.v('kokila'), 'marriage');
select public.devotee_add_seva(pg_temp.v('ramesh'), pg_temp.v('seva'));
select public.devotee_add_seva(pg_temp.v('kokila'), pg_temp.v('seva'));
select public.devotee_add_sant(pg_temp.v('ramesh'), pg_temp.v('sant'));
select public.devotee_set_association_status(pg_temp.v('kokila'), 'temporarily_away', 'Working in Mumbai');
select public.devotee_set_category(pg_temp.v('ramesh'), pg_temp.cat('Good'), 'Regular seva');
select public.devotee_mark_deceased(pg_temp.v('nita'), date '2026-01-01');
select public.devotee_archive(pg_temp.v('kiran'), 'Duplicate entry');
reset role;

-- ---------------------------------------------------------------------------
-- Who may open the dashboard
-- ---------------------------------------------------------------------------
set local role anon;
select throws_ok($$ select public.dashboard_stats() $$, '42501', null,
  'anonymous callers have no dashboard');
reset role;
select pg_temp.login_as('00000000-0000-0000-0000-0000000013a6');
select throws_ok($$ select public.dashboard_stats() $$, '42501', null,
  'a devotee has no dashboard');

-- ---------------------------------------------------------------------------
-- The admin's numbers
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000013a1');
select is(pg_temp.n('{}', 'total'), 4, 'living, active records only by default');
select is(pg_temp.n('{}', 'male'), 3, 'men');
select is(pg_temp.n('{}', 'female'), 1, 'women');
select is(pg_temp.n('{}', 'deceased'), 1, 'the deceased have their own card');
select is(pg_temp.n('{}', 'families'), 1, 'families of the counted devotees');
select is(pg_temp.n('{}', 'branches'), 2, 'branches');
select is(pg_temp.n('{}', 'cities'), 2, 'cities of current homes');
select is(pg_temp.n('{}', 'countries'), 1, 'countries');
select is(pg_temp.n('{}', 'owned'), 3, 'owned homes');
select is(pg_temp.n('{}', 'rented'), 1, 'rented homes');
select is(pg_temp.n('{}', 'outside_home_city'), 1, 'living outside the home city (computed)');
select is(pg_temp.n('{}', 'temporary_address'), 1, 'with a temporary address');
select is((pg_temp.dash() -> 'association' ->> 'temporarily_away')::int, 1, 'temporarily away');
select is((select sum(v::int) from jsonb_each_text(pg_temp.dash() -> 'association') as e(k, v))::int, 4,
  'association totals leave out the deceased (BR-23)');
select is((pg_temp.dash() -> 'association' ->> 'active')::int, 3,
  'Nita was active but has died, so she is not counted as active');
select is((select jsonb_object_agg(g ->> 'key', (g ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'age_groups') g),
  '{"0-17": 1, "18-30": 0, "31-45": 1, "46-60": 0, "61+": 1, "unknown": 1}'::jsonb,
  'age groups, computed from dates of birth');
select is((select jsonb_object_agg(b ->> 'name', (b ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'by_branch') b),
  '{"Ahmedabad Branch 13": 3, "Surat Branch 13": 1}'::jsonb, 'by branch');
select is((select jsonb_object_agg(c ->> 'name', (c ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'by_city') c),
  '{"Ahmedabad City 13": 3, "Surat City 13": 1}'::jsonb, 'by city of the current home');
select is((select jsonb_object_agg(c ->> 'name', (c ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'by_category') c),
  '{"Good": 1}'::jsonb, 'by category');
select is((select jsonb_object_agg(c ->> 'name', (c ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'by_seva') c),
  '{"Kitchen 13": 2}'::jsonb, 'by seva');
select is((select jsonb_object_agg(c ->> 'name', (c ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'by_sant') c),
  '{"Sant 13": 1}'::jsonb, 'by Sant');
select is((select jsonb_object_agg(c ->> 'key', (c ->> 'count')::int)
           from jsonb_array_elements(pg_temp.dash() -> 'by_ownership') c),
  '{"owned": 3, "rented": 1}'::jsonb, 'by house ownership');
select is(jsonb_array_length(pg_temp.dash() -> 'trend'), 12, 'twelve months of new records');
select is((pg_temp.dash() -> 'trend' -> 11 ->> 'count')::int, 4, 'this month''s new records');
select is(pg_temp.n('{}', 'pending_registrations'), 0, 'pending registrations for a reviewer');

-- ---------------------------------------------------------------------------
-- Same filters, same numbers as the devotee list
-- ---------------------------------------------------------------------------
select is(
  (select array_agg(pg_temp.n(f, 'total') - pg_temp.list_total(f))
   from (values ('{}'::jsonb), ('{"gender": "female"}'), ('{"ownership": ["owned"]}'),
                ('{"outside_home_city": true}'), ('{"outside_home_city": false}'),
                ('{"life": "deceased"}'), ('{"life": "any"}'), ('{"age_min": 0, "age_max": 17}'),
                ('{"association": ["temporarily_away"]}'), ('{"living_away": true}'),
                ('{"archived": true}')) v(f)),
  array[0,0,0,0,0,0,0,0,0,0,0],
  'every card equals the length of the list it opens');
select is(pg_temp.n(jsonb_build_object('branch_ids', jsonb_build_array(pg_temp.v('amd'))), 'total'),
  pg_temp.list_total(jsonb_build_object('branch_ids', jsonb_build_array(pg_temp.v('amd')))),
  'a branch bar equals its list');
select is(pg_temp.n(jsonb_build_object('geo_unit_id', pg_temp.v('amdcity'),
                                       'address_types', jsonb_build_array('current_residential')), 'total'),
  3, 'a city bar counts current homes in that city');
select is(pg_temp.list_total(jsonb_build_object('geo_unit_id', pg_temp.v('amdcity'),
                                                'address_types', jsonb_build_array('current_residential'))),
  3, 'and its list shows the same three');

-- The two new list filters
select is((select array_agg(r ->> 'full_name' order by r ->> 'full_name')
           from jsonb_array_elements(public.devotee_find('{"ownership": ["rented"]}') -> 'rows') r),
  array['Kokila Trivedi'], 'the list filters by house ownership');
select is((select array_agg(r ->> 'full_name' order by r ->> 'full_name')
           from jsonb_array_elements(public.devotee_find('{"outside_home_city": true}') -> 'rows') r),
  array['Ramesh Trivedi'], 'the list filters by living outside the home city');
select throws_ok($$ select public.devotee_find('{"ownership": ["castle"]}') $$, '22023', null,
  'an unknown ownership value is refused');
select throws_ok($$ select public.dashboard_stats('{"outside_home_city": "yes"}') $$, '22023', null,
  'outside_home_city must be true or false');

-- ---------------------------------------------------------------------------
-- Life status
-- ---------------------------------------------------------------------------
select is(pg_temp.n('{"life": "any"}', 'total'), 5, 'everyone, living or not');
select is(pg_temp.n('{"life": "any"}', 'deceased'), 1, 'of whom one has died');
select is(pg_temp.n('{"life": "deceased"}', 'total'), 1, 'only the deceased');
select is((select sum(v::int) from jsonb_each_text(pg_temp.dash('{"life": "deceased"}') -> 'association') as e(k, v))::int,
  0, 'the deceased are never in the association totals');
select is(pg_temp.n('{"archived": true, "life": "any"}', 'total'), 6, 'archived records when asked for');

-- ---------------------------------------------------------------------------
-- The editor: own areas only, no admin-only parts
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000013a3');
select is(pg_temp.n('{}', 'total'), 3, 'an editor counts only devotees in their areas');
select is(pg_temp.n('{}', 'branches'), 1, 'and only their branch');
select is(pg_temp.dash() -> 'association', 'null'::jsonb, 'no association counts without permission');
select is(pg_temp.dash() -> 'by_category', 'null'::jsonb, 'no category counts without permission');
select is(pg_temp.dash() -> 'pending_registrations', 'null'::jsonb, 'no registration count without review permission');
select throws_ok($$ select public.dashboard_stats('{"association": ["active"]}') $$, '42501', null,
  'an editor cannot filter by association status');

select * from finish();
rollback;
