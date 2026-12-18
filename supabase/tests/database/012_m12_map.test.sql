-- pgTAP tests for M12: the devotee map.
-- Pins only inside the caller's areas, only with map.view and
-- location.view_coordinates, deceased and archived hidden by default, and the
-- filters behave as in the search but apply to the pin's own address.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(37);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000012a1', 'admin12@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000012a2', 'radmin12@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000012a3', 'editor12a@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000012a4', 'editor12b@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000012a5', 'editor12c@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000012a6', 'self12@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000012a1', 'admin'),
             ('00000000-0000-0000-0000-0000000012a2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000012a3', 'editor'),
             ('00000000-0000-0000-0000-0000000012a4', 'editor'),
             ('00000000-0000-0000-0000-0000000012a5', 'editor'),
             ('00000000-0000-0000-0000-0000000012a6', 'devotee')) v(uid, code)
join core.role r on r.code = v.code;

-- Editor A may use the map; editor B may open it but not see coordinates;
-- editor C has neither.
insert into core.user_permission (user_id, permission_code) values
  ('00000000-0000-0000-0000-0000000012a3', 'map.view'),
  ('00000000-0000-0000-0000-0000000012a3', 'location.view_coordinates'),
  ('00000000-0000-0000-0000-0000000012a4', 'map.view');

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

-- Pins over Gujarat and Mumbai, sorted, as address ids.
create function pg_temp.pins(p_filters jsonb default '{}',
                             w float8 default 68, s float8 default 18, e float8 default 75, n float8 default 25)
returns uuid[] language sql as $$
  select coalesce(array_agg((p ->> 'address_id')::uuid order by (p ->> 'address_id')), '{}')
  from jsonb_array_elements(public.map_points(w, s, e, n, p_filters) -> 'points') p $$;
create function pg_temp.ids(variadic p_keys text[]) returns uuid[] language sql as $$
  select coalesce(array_agg(v order by v), '{}') from t where k = any (p_keys) $$;
grant execute on function pg_temp.pins(jsonb, float8, float8, float8, float8), pg_temp.ids(text[]) to authenticated;

-- Setup by the admin. Branch AMD12 covers Ahmedabad, SRT12 covers Surat.
-- Editor A works in AMD12 and in Ahmedabad.
select pg_temp.login_as('00000000-0000-0000-0000-0000000012a1');
insert into t values ('city', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Ahmedabad City 12'));
insert into t values ('mani', public.admin_geo_create(pg_temp.v('city'), 'area', 'Maninagar 12'));
insert into t values ('mumbai', public.admin_geo_create(pg_temp.geo('Maharashtra'), 'district', 'Mumbai 12'));
insert into t values ('amd', public.admin_branch_create('AMD12', 'Ahmedabad Branch 12'));
insert into t values ('srt', public.admin_branch_create('SRT12', 'Surat Branch 12'));
select public.admin_branch_add_coverage(pg_temp.v('amd'), pg_temp.geo('Ahmedabad'), '2000-01-01');
select public.admin_branch_add_coverage(pg_temp.v('srt'), pg_temp.geo('Surat'), '2000-01-01');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000012a3', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);

insert into t values ('ramesh', pg_temp.dev(jsonb_build_object(
  'first_name', 'Ramesh', 'surname', 'Trivedi', 'gender', 'male', 'branch_id', pg_temp.v('amd'),
  'contacts', jsonb_build_array(
    jsonb_build_object('type', 'mobile', 'value', '+91 98250 12121', 'is_primary', true, 'is_whatsapp', true)))));
insert into t values ('kokila', pg_temp.dev(jsonb_build_object(
  'first_name', 'Kokila', 'surname', 'Trivedi', 'gender', 'female', 'branch_id', pg_temp.v('amd'))));
insert into t values ('amit', pg_temp.dev(jsonb_build_object(
  'first_name', 'Amit', 'surname', 'Vora', 'gender', 'male', 'branch_id', pg_temp.v('srt'))));
insert into t values ('nita', pg_temp.dev(jsonb_build_object(
  'first_name', 'Nita', 'surname', 'Vyas', 'gender', 'female', 'branch_id', pg_temp.v('amd'))));
insert into t values ('kiran', pg_temp.dev(jsonb_build_object(
  'first_name', 'Kiran', 'surname', 'Dave', 'gender', 'male', 'branch_id', pg_temp.v('amd'))));
insert into t values ('nopin', pg_temp.dev(jsonb_build_object(
  'first_name', 'Hari', 'surname', 'Bhatt', 'gender', 'male', 'branch_id', pg_temp.v('amd'))));

insert into t values ('ramesh_home', pg_temp.addr(pg_temp.v('ramesh'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'full_address', '4 Pushpak Society', 'latitude', 23.00, 'longitude', 72.60, 'valid_from', '2000-01-01')));
insert into t values ('ramesh_perm', pg_temp.addr(pg_temp.v('ramesh'), jsonb_build_object(
  'address_type', 'permanent', 'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.v('city'),
  'latitude', 23.03, 'longitude', 72.58, 'valid_from', '2000-01-01')));
insert into t values ('ramesh_work', pg_temp.addr(pg_temp.v('ramesh'), jsonb_build_object(
  'address_type', 'business', 'geo_unit_id', pg_temp.v('city'),
  'latitude', 23.05, 'longitude', 72.55, 'valid_from', '2000-01-01')));
insert into t values ('kokila_home', pg_temp.addr(pg_temp.v('kokila'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'latitude', 23.01, 'longitude', 72.61, 'valid_from', '2000-01-01')));
insert into t values ('kokila_away', pg_temp.addr(pg_temp.v('kokila'), jsonb_build_object(
  'address_type', 'temporary', 'geo_unit_id', pg_temp.v('mumbai'), 'full_address', 'Andheri hostel',
  'latitude', 19.07, 'longitude', 72.88, 'valid_from', '2026-06-01', 'stay_reason', 'employment')));
insert into t values ('amit_home', pg_temp.addr(pg_temp.v('amit'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'rented', 'geo_unit_id', pg_temp.geo('Surat'),
  'latitude', 21.17, 'longitude', 72.83, 'valid_from', '2000-01-01')));
insert into t values ('nita_home', pg_temp.addr(pg_temp.v('nita'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'latitude', 23.02, 'longitude', 72.62, 'valid_from', '2000-01-01')));
insert into t values ('kiran_home', pg_temp.addr(pg_temp.v('kiran'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'latitude', 23.04, 'longitude', 72.63, 'valid_from', '2000-01-01')));
select pg_temp.addr(pg_temp.v('nopin'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'valid_from', '2000-01-01'));

select public.devotee_mark_deceased(pg_temp.v('nita'), date '2026-01-01');
select public.devotee_archive(pg_temp.v('kiran'), 'Duplicate entry');
select public.devotee_set_association_status(pg_temp.v('kokila'), 'temporarily_away', 'Working in Mumbai');
select public.devotee_set_category(pg_temp.v('ramesh'), pg_temp.cat('Good'), 'Regular seva');
reset role;

-- ---------------------------------------------------------------------------
-- Who may use the map
-- ---------------------------------------------------------------------------
set local role anon;
select throws_ok($$ select public.map_points(68, 18, 75, 25) $$, '42501', null,
  'anonymous callers cannot read the map');
reset role;

select pg_temp.login_as('00000000-0000-0000-0000-0000000012a6');
select throws_ok($$ select public.map_points(68, 18, 75, 25) $$, '42501', null,
  'a devotee has no map');
select pg_temp.login_as('00000000-0000-0000-0000-0000000012a5');
select throws_ok($$ select public.map_points(68, 18, 75, 25) $$, '42501', null,
  'an editor without map.view has no map');
select pg_temp.login_as('00000000-0000-0000-0000-0000000012a4');
select throws_ok($$ select public.map_points(68, 18, 75, 25) $$, '42501',
  'you may not see locations on the map',
  'map.view alone is not enough: pins are coordinates (BR-42)');
select throws_ok($$ select public.map_card(pg_temp.v('ramesh_home')) $$, '42501', null,
  'nor for the summary card');

-- ---------------------------------------------------------------------------
-- What the admin sees
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000012a1');
select is(pg_temp.pins(), pg_temp.ids('ramesh_home', 'kokila_home', 'kokila_away', 'amit_home'),
  'by default: current homes and temporary addresses of living, active devotees');
select is((public.map_points(68, 18, 75, 25) ->> 'mode'), 'points', 'few pins come as points');
select is((public.map_points(68, 18, 75, 25) ->> 'total')::int, 4, 'with their total');
select is(pg_temp.pins('{"address_types": ["permanent", "business"]}'),
  pg_temp.ids('ramesh_perm', 'ramesh_work'), 'address types choose which pins show');
select is(pg_temp.pins('{"life": "deceased"}'), pg_temp.ids('nita_home'),
  'deceased devotees only when asked for');
select is(cardinality(pg_temp.pins('{"life": "any"}')), 5, 'or together with the living');
select ok(pg_temp.v('kiran_home') = any (pg_temp.pins('{"archived": true}')),
  'archived records only when asked for');
select ok(not (pg_temp.v('kiran_home') = any (pg_temp.pins())), 'and not otherwise');

-- The acceptance test: "Temporarily Away in Mumbai".
select is(pg_temp.pins(jsonb_build_object('association', jsonb_build_array('temporarily_away'),
                                          'geo_unit_id', pg_temp.v('mumbai'))),
  pg_temp.ids('kokila_away'), 'temporarily away in Mumbai shows the Mumbai pin only');
select is(pg_temp.pins(jsonb_build_object('geo_unit_id', pg_temp.v('mani'))),
  pg_temp.ids('ramesh_home', 'kokila_home'), 'the place filter applies to the pin itself');
select is(pg_temp.pins('{"association": ["temporarily_away"]}'),
  pg_temp.ids('kokila_home', 'kokila_away'), 'association status alone shows all her pins');
select is(pg_temp.pins(jsonb_build_object('category_ids', jsonb_build_array(pg_temp.cat('Good')))),
  pg_temp.ids('ramesh_home'), 'category filter');
select is(pg_temp.pins(jsonb_build_object('branch_ids', jsonb_build_array(pg_temp.v('srt')))),
  pg_temp.ids('amit_home'), 'branch filter');
select is(pg_temp.pins('{"gender": "female"}'), pg_temp.ids('kokila_home', 'kokila_away'), 'gender filter');
select is(pg_temp.pins('{"q": "kokila"}'), pg_temp.ids('kokila_home', 'kokila_away'), 'name search');
select is(pg_temp.pins('{"q": "98250 12121"}'), pg_temp.ids('ramesh_home'), 'phone search');
select is(pg_temp.pins('{}', 72.7, 21, 73, 21.5), pg_temp.ids('amit_home'),
  'only pins inside the visible area');

-- Too many pins come back as counts.
select is((public.map_points(68, 18, 75, 25, '{}', 2) ->> 'mode'), 'clusters', 'more pins than the limit: clusters');
select is((select sum((c ->> 'count')::int)::int
           from jsonb_array_elements(public.map_points(68, 18, 75, 25, '{}', 2) -> 'clusters') c), 4,
  'the clusters add up to every pin');

select throws_ok($$ select public.map_points(75, 18, 68, 25) $$, '22023', null, 'a back-to-front area is refused');
select throws_ok($$ select public.map_points(68, 18, 75, 25, '{"colour": "red"}') $$, '22023', null,
  'unknown filters are refused');

-- ---------------------------------------------------------------------------
-- Editor A: only their areas, and no admin-only filters
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000012a3');
select is(pg_temp.pins(), pg_temp.ids('ramesh_home', 'kokila_home', 'kokila_away'),
  'an editor sees pins of devotees in their areas only, including a stay elsewhere');
select throws_ok($$ select public.map_card(pg_temp.v('amit_home')) $$, 'P0002', null,
  'and cannot open a card outside their areas');
select throws_ok($$ select public.map_points(68, 18, 75, 25, '{"association": ["temporarily_away"]}') $$,
  '42501', null, 'association status needs its permission');
select throws_ok($$ select public.map_points(68, 18, 75, 25, '{"archived": true}') $$,
  '42501', null, 'archived records need their permission');
select is((public.map_card(pg_temp.v('kokila_away')) -> 'association_status'), 'null'::jsonb,
  'the card leaves out association status without permission');
select is((public.map_card(pg_temp.v('ramesh_home')) -> 'category'), 'null'::jsonb,
  'and category');

-- ---------------------------------------------------------------------------
-- The summary card
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000012a1');
select is(public.map_card(pg_temp.v('ramesh_home')) ->> 'full_name', 'Ramesh Trivedi', 'the card names the devotee');
select ok((public.map_card(pg_temp.v('ramesh_home')) ->> 'mobile') like '%9825012121',
  'with their mobile');
select is((public.map_card(pg_temp.v('ramesh_home')) -> 'address' ->> 'latitude')::numeric(6,2), 23.00,
  'and the point for the Navigate button');
select is(public.map_card(pg_temp.v('kokila_away')) ->> 'association_status', 'temporarily_away',
  'an admin sees association status');

select pg_temp.login_as('00000000-0000-0000-0000-0000000012a2');
select is((public.map_card(pg_temp.v('kokila_home')) ->> 'can_view_photo')::boolean, false,
  'the Restricted Admin gets no photo for a female devotee');

select * from finish();
rollback;
