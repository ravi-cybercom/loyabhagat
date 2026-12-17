-- pgTAP tests for M5: addresses with history, coordinates, and an editor's
-- area through the home or temporary address (Q8).
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(42);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', 'admin5@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000e2', 'radmin5@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000e3', 'editor5place@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000e4', 'editor5branch@test.local', '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000e1', 'admin'),
             ('00000000-0000-0000-0000-0000000000e2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000e3', 'editor'),
             ('00000000-0000-0000-0000-0000000000e4', 'editor')) v(uid, code)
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
  select id from core.geo_unit where name = p_name $$;
grant execute on function pg_temp.geo(text) to authenticated;
create function pg_temp.addr(p_devotee uuid, p_type text) returns jsonb language sql as $$
  select a from jsonb_array_elements(public.devotee_addresses(p_devotee, true) -> 'addresses') a
  where a ->> 'address_type' = p_type and a ->> 'valid_to' is null $$;
grant execute on function pg_temp.addr(uuid, text) to authenticated;
create function pg_temp.sees(p_devotee uuid) returns boolean language plpgsql as $$
begin
  perform public.devotee_get(p_devotee);
  return true;
exception when no_data_found then
  return false;
end $$;
grant execute on function pg_temp.sees(uuid) to authenticated;
create function pg_temp.audit_count(p_record uuid, p_key text) returns int language sql security definer as $$
  select count(*)::int from audit.audit_log
  where table_name = 'core.devotee_address' and record_id = p_record::text and diff ? p_key $$;
grant execute on function pg_temp.audit_count(uuid, text) to authenticated;

-- Places: Ahmedabad district > Ahmedabad city > Maninagar; Mumbai under
-- Maharashtra. Branch AMD covers Ahmedabad district; branch SRT has none.
-- Editor P has the place Ahmedabad (district); editor B has branch SRT.
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e1');
insert into t values ('amd_city', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Ahmedabad City'));
insert into t values ('maninagar', public.admin_geo_create(pg_temp.v('amd_city'), 'area', 'Maninagar'));
insert into t values ('mumbai_d', public.admin_geo_create(pg_temp.geo('Maharashtra'), 'district', 'Mumbai Suburban'));
insert into t values ('mumbai', public.admin_geo_create(pg_temp.v('mumbai_d'), 'city', 'Mumbai'));
insert into t values ('amd_b', public.admin_branch_create('AMD5', 'Ahmedabad Branch'));
insert into t values ('srt_b', public.admin_branch_create('SRT5', 'Surat Branch'));
select public.admin_branch_add_coverage(pg_temp.v('amd_b'), pg_temp.geo('Ahmedabad'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000e3', array[pg_temp.geo('Ahmedabad')], '{}');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000e4', '{}', array[pg_temp.v('srt_b')]);

insert into t values ('kiran', public.devotee_create(jsonb_build_object(
  'first_name', 'Kiran', 'surname', 'Shah', 'gender', 'female', 'branch_id', pg_temp.v('srt_b'))));
insert into t values ('anil', public.devotee_create(jsonb_build_object(
  'first_name', 'Anil', 'surname', 'Joshi', 'gender', 'male', 'branch_id', pg_temp.v('amd_b'))));

-- ---------------------------------------------------------------------------
-- 1. Adding addresses
-- ---------------------------------------------------------------------------
select throws_ok($$ select public.devotee_address_add(pg_temp.v('kiran'), jsonb_build_object(
    'address_type', 'current_residential', 'geo_unit_id', pg_temp.v('maninagar'))) $$,
  '22023', 'house ownership is required for this address', 'house ownership is required for a home address');
select throws_ok($$ select public.devotee_address_add(pg_temp.v('kiran'), jsonb_build_object(
    'address_type', 'current_residential', 'house_ownership', 'owned')) $$,
  '22023', 'choose the place of the address', 'a place is required');
select throws_ok($$ select public.devotee_address_add(pg_temp.v('kiran'), jsonb_build_object(
    'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('maninagar'),
    'latitude', 95, 'longitude', 72)) $$,
  '22023', 'the map point is not valid', 'an impossible map point is refused');

-- ---------------------------------------------------------------------------
-- 2. Scope through the home address (Q8)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e3');
select is(pg_temp.sees(pg_temp.v('kiran')), false, 'editor P does not see Kiran: Surat branch, no address yet');
select is(pg_temp.sees(pg_temp.v('anil')), false, 'a branch covering the place does not give place editors the devotee');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000e1');
insert into t values ('kiran_home', public.devotee_address_add(pg_temp.v('kiran'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'rented', 'geo_unit_id', pg_temp.v('maninagar'),
  'full_address', '12 Shanti Society', 'postal_code', '380008',
  'valid_from', (current_date - 400)::text,
  'latitude', 22.9962, 'longitude', 72.6036, 'location_source', 'map_pin')));
select throws_ok($$ select public.devotee_address_add(pg_temp.v('kiran'), jsonb_build_object(
    'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mumbai'))) $$,
  '23505', NULL, 'a second current home address is refused; it must be a change');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000e3');
select is(pg_temp.sees(pg_temp.v('kiran')), true, 'editor P sees Kiran once her home address is in their place');
select is((select count(*)::int from public.devotee_search('shah')), 1, 'and finds her in search');
select is((pg_temp.addr(pg_temp.v('kiran'), 'current_residential') ->> 'has_location')::boolean, true,
  'editor P is told a map point exists');
select is(pg_temp.addr(pg_temp.v('kiran'), 'current_residential') -> 'latitude', 'null'::jsonb,
  'but editors do not get the coordinates');
select is((public.devotee_addresses(pg_temp.v('kiran')) ->> 'can_edit')::boolean, true, 'editor P may edit her addresses');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000e4');
select is(pg_temp.sees(pg_temp.v('kiran')), true, 'editor B still sees her through the branch');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000e2');
select is(round((pg_temp.addr(pg_temp.v('kiran'), 'current_residential') ->> 'latitude')::numeric, 4), 22.9962,
  'restricted admin sees the coordinates');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e1');
select is(round((pg_temp.addr(pg_temp.v('kiran'), 'current_residential') ->> 'longitude')::numeric, 4), 72.6036,
  'admin sees the coordinates');

-- A permanent address alone does not bring a devotee into an editor's area.
select public.devotee_address_add(pg_temp.v('anil'), jsonb_build_object(
  'address_type', 'permanent', 'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.v('maninagar')));
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e3');
select is(pg_temp.sees(pg_temp.v('anil')), false, 'a permanent address does not decide the area');

-- ---------------------------------------------------------------------------
-- 3. Scope through a temporary address
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e1');
insert into t values ('anil_home', public.devotee_address_add(pg_temp.v('anil'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mumbai'),
  'valid_from', (current_date - 30)::text)));
insert into t values ('anil_temp', public.devotee_address_add(pg_temp.v('anil'), jsonb_build_object(
  'address_type', 'temporary', 'geo_unit_id', pg_temp.v('amd_city'), 'stay_reason', 'education',
  'valid_from', (current_date - 10)::text, 'expected_return_date', (current_date + 90)::text)));
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e3');
select is(pg_temp.sees(pg_temp.v('anil')), true, 'editor P sees Anil through his temporary address');
select lives_ok($$ select public.devotee_address_correct(pg_temp.v('anil_temp'),
    jsonb_build_object('latitude', 23.0225, 'longitude', 72.5714, 'location_source', 'gps')) $$,
  'an editor can place the map pin');
select is((pg_temp.addr(pg_temp.v('anil'), 'temporary') ->> 'location_source'), 'gps', 'the pin source is kept');
select throws_ok($$ select public.devotee_address_end(pg_temp.v('anil_temp'), '') $$,
  '22023', 'give a reason', 'ending an address needs a reason');
select lives_ok($$ select public.devotee_address_end(pg_temp.v('anil_temp'), 'Course finished') $$,
  'editor P ends the temporary address');
select is(pg_temp.sees(pg_temp.v('anil')), false, 'and with it, editor P no longer sees Anil');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000e1');
select is((select (a ->> 'actual_return_date')::date
           from jsonb_array_elements(public.devotee_addresses(pg_temp.v('anil'), true) -> 'addresses') a
           where a ->> 'id' = pg_temp.v('anil_temp')::text), current_date,
  'ending a temporary address records the return date');
select throws_ok($$ select public.devotee_address_end(pg_temp.v('anil_home'), 'moved') $$,
  '22023', 'a permanent or residential address is changed, not ended', 'a home address cannot just be ended');

-- ---------------------------------------------------------------------------
-- 4. Changing the home address keeps history (BR-10)
-- ---------------------------------------------------------------------------
select is((public.devotee_addresses(pg_temp.v('kiran')) ->> 'outside_home_city'), null,
  'no permanent address: "outside home city" is unknown');
select public.devotee_address_add(pg_temp.v('kiran'), jsonb_build_object(
  'address_type', 'permanent', 'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.v('maninagar')));
select is((public.devotee_addresses(pg_temp.v('kiran')) ->> 'outside_home_city')::boolean, false,
  'home and permanent address in the same city');

select throws_ok($$ select public.devotee_address_change(pg_temp.v('kiran_home'), jsonb_build_object(
    'house_ownership', 'rented', 'geo_unit_id', pg_temp.v('mumbai')), '') $$,
  '22023', 'give a reason for the change', 'a change needs a reason');
select throws_ok($$ select public.devotee_address_change(pg_temp.v('kiran_home'), jsonb_build_object(
    'house_ownership', 'rented', 'geo_unit_id', pg_temp.v('mumbai')), 'Job', current_date - 1000) $$,
  '22023', NULL, 'a change cannot start before the current address');
insert into t values ('kiran_mumbai', public.devotee_address_change(pg_temp.v('kiran_home'), jsonb_build_object(
  'house_ownership', 'rented', 'geo_unit_id', pg_temp.v('mumbai'), 'stay_reason', 'employment',
  'employment_location', 'Andheri'), 'Moved for a job', current_date - 5));

select is((select count(*)::int from jsonb_array_elements(public.devotee_addresses(pg_temp.v('kiran'), true) -> 'addresses') a
           where a ->> 'address_type' = 'current_residential'), 2, 'both home addresses are kept');
select is((select (a ->> 'valid_to')::date
           from jsonb_array_elements(public.devotee_addresses(pg_temp.v('kiran'), true) -> 'addresses') a
           where a ->> 'id' = pg_temp.v('kiran_home')::text), current_date - 5, 'the old address ends on the change date');
select is(pg_temp.addr(pg_temp.v('kiran'), 'current_residential') ->> 'change_reason', 'Moved for a job',
  'the new address carries the reason');
select is((select count(*)::int from jsonb_array_elements(public.devotee_addresses(pg_temp.v('kiran')) -> 'addresses')), 2,
  'without history only current addresses are listed');
select is((public.devotee_addresses(pg_temp.v('kiran')) ->> 'outside_home_city')::boolean, true,
  'Ahmedabad to Mumbai: outside home city');
select is((public.devotee_addresses(pg_temp.v('anil')) ->> 'outside_branch_area')::boolean, true,
  'Anil lives in Mumbai, outside his Ahmedabad branch area');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000e3');
select is(pg_temp.sees(pg_temp.v('kiran')), false, 'after the move, editor P no longer sees Kiran');

-- ---------------------------------------------------------------------------
-- 5. Verification and corrections
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000e1');
select public.devotee_address_verify(pg_temp.v('kiran_mumbai'), 'verified');
select is(pg_temp.addr(pg_temp.v('kiran'), 'current_residential') ->> 'verification_status', 'verified', 'an address can be verified');
select public.devotee_address_correct(pg_temp.v('kiran_mumbai'), '{"full_address": "Flat 4, Sunrise Towers"}');
select is(pg_temp.addr(pg_temp.v('kiran'), 'current_residential') ->> 'verification_status', 'unverified',
  'a corrected address must be verified again');
select is(pg_temp.audit_count(pg_temp.v('kiran_mumbai'), 'full_address'), 1, 'the correction is in the audit log');
select throws_ok($$ select public.devotee_address_correct(pg_temp.v('kiran_home'), '{"landmark": "x"}') $$,
  '22023', 'an ended address cannot be changed', 'ended addresses stay as they were');

-- ---------------------------------------------------------------------------
-- 6. Locked down
-- ---------------------------------------------------------------------------
select public.devotee_archive(pg_temp.v('anil'), 'test');
select throws_ok($$ select public.devotee_address_correct(pg_temp.v('anil_home'), '{"landmark": "x"}') $$,
  '22023', 'only active records can be changed', 'an archived record''s addresses cannot change');
select is((select round(latitude::numeric, 2) from public.geo_centre(pg_temp.v('maninagar'))), 22.26,
  'the map picker opens on the nearest place with a centre (Gujarat)');

reset role;
select set_config('request.jwt.claims', '', true);
select throws_ok($$ delete from core.devotee_address $$, '42501', NULL, 'addresses are never deleted');
select is((select count(*)::int from information_schema.role_table_grants
           where table_schema = 'core' and table_name = 'devotee_address' and grantee in ('anon', 'authenticated')), 0,
  'no client role has direct access to addresses');

select * from finish();
rollback;
