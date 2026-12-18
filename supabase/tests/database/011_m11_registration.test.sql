-- pgTAP tests for M11: self-registration, approval, change requests and the
-- devotee's own views. A pending applicant sees nothing else, changes reach
-- the record only through approval, and a devotee sees family only through
-- verified relationships, without contact details.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(82);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000001a1', 'admin11@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000001a2', 'editor11a@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000001a3', 'editor11b@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000001a4', 'bhavesh11@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000001a5', 'ramesh11@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000001a6', 'tarun11@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000001a7', 'editor11c@test.local', '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000001a1', 'admin'),
             ('00000000-0000-0000-0000-0000000001a2', 'editor'),
             ('00000000-0000-0000-0000-0000000001a3', 'editor'),
             ('00000000-0000-0000-0000-0000000001a7', 'editor')) v(uid, code)
join core.role r on r.code = v.code;
-- Editors A and B review; editor C does not (Q22: approvals are per user).
insert into core.user_permission (user_id, permission_code)
select u::uuid, p
from unnest(array['00000000-0000-0000-0000-0000000001a2', '00000000-0000-0000-0000-0000000001a3']) u
cross join unnest(array['registration.review', 'change_request.review']) p;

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
create function pg_temp.rel(p_code text) returns uuid language sql security definer as $$
  select id from core.relationship_type where code = p_code $$;
create function pg_temp.req(p_id uuid) returns core.change_request language sql security definer as $$
  select * from core.change_request where id = p_id $$;
create function pg_temp.app(p_uid uuid) returns core.app_user language sql security definer as $$
  select * from core.app_user where id = p_uid $$;
create function pg_temp.devotee(p_id uuid) returns core.devotee language sql security definer as $$
  select * from core.devotee where id = p_id $$;
create function pg_temp.devotee_count() returns bigint language sql security definer as $$
  select count(*) from core.devotee $$;
create function pg_temp.has_role(p_uid uuid, p_code text) returns boolean language sql security definer as $$
  select exists (select 1 from core.user_role ur join core.role r on r.id = ur.role_id
                 where ur.user_id = p_uid and r.code = p_code) $$;
create function pg_temp.home(p_dev uuid) returns core.devotee_address language sql security definer as $$
  select * from core.devotee_address
  where devotee_id = p_dev and address_type = 'current_residential' and valid_to is null $$;
create function pg_temp.closed_homes(p_dev uuid) returns bigint language sql security definer as $$
  select count(*) from core.devotee_address
  where devotee_id = p_dev and address_type = 'current_residential' and valid_to is not null $$;
create function pg_temp.branch_of(p_dev uuid) returns uuid language sql security definer as $$
  select branch_id from core.devotee_branch_assignment where devotee_id = p_dev and valid_to is null $$;
grant execute on function pg_temp.geo(text), pg_temp.rel(text), pg_temp.req(uuid), pg_temp.app(uuid),
  pg_temp.devotee(uuid), pg_temp.devotee_count(), pg_temp.has_role(uuid, text), pg_temp.home(uuid),
  pg_temp.closed_homes(uuid), pg_temp.branch_of(uuid) to authenticated;
create function pg_temp.reg(p_first text, p_surname text, p_mobile text) returns jsonb language sql as $$
  select jsonb_build_object(
    'first_name', p_first, 'surname', p_surname, 'gender', 'male', 'date_of_birth', '1990-02-01',
    'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', p_mobile, 'is_primary', true)),
    'languages', jsonb_build_array('gu'),
    'address', jsonb_build_object('house_ownership', 'rented', 'full_address', '12 Shanti Nagar'),
    'family_note', 'My father Ramesh is already a devotee') $$;
grant execute on function pg_temp.reg(text, text, text) to authenticated;

-- Setup by the admin. Branch AMD11 covers Ahmedabad, SRT11 covers Surat.
-- Editor A works in Ahmedabad (place and branch), editors B and C in Surat.
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a1');
insert into t values ('city', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Ahmedabad City 11'));
insert into t values ('mani', public.admin_geo_create(pg_temp.v('city'), 'area', 'Maninagar 11'));
insert into t values ('vastral', public.admin_geo_create(pg_temp.v('city'), 'area', 'Vastral 11'));
insert into t values ('amd', public.admin_branch_create('AMD11', 'Ahmedabad Branch 11'));
insert into t values ('srt', public.admin_branch_create('SRT11', 'Surat Branch 11'));
select public.admin_branch_add_coverage(pg_temp.v('amd'), pg_temp.geo('Ahmedabad'), '2000-01-01');
select public.admin_branch_add_coverage(pg_temp.v('srt'), pg_temp.geo('Surat'), '2000-01-01');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000001a2', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000001a3', '{}', array[pg_temp.v('srt')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000001a7', '{}', array[pg_temp.v('srt')]);
insert into t values ('ramesh', public.devotee_create(jsonb_build_object(
  'first_name', 'Ramesh', 'surname', 'Patel', 'gender', 'male', 'date_of_birth', '1962-03-01',
  'notes', 'Staff note about Ramesh', 'branch_id', pg_temp.v('amd'),
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '+91 98250 11111', 'is_primary', true)))));
insert into t values ('kokila', public.devotee_create(jsonb_build_object(
  'first_name', 'Kokila', 'surname', 'Patel', 'gender', 'female', 'branch_id', pg_temp.v('amd'))));
insert into t values ('bhav_amd', public.devotee_create(jsonb_build_object(
  'first_name', 'Bhavesh', 'surname', 'Patel', 'gender', 'male', 'date_of_birth', '1971-01-01',
  'branch_id', pg_temp.v('amd'))));
insert into t values ('amit', public.devotee_create(jsonb_build_object(
  'first_name', 'Bhavesh', 'surname', 'Patel', 'gender', 'male', 'branch_id', pg_temp.v('srt'))));
select public.devotee_address_add(pg_temp.v('ramesh'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('mani'),
  'full_address', '4 Pushpak Society', 'latitude', 23.0, 'longitude', 72.6, 'valid_from', '2000-01-01'));

-- ---------------------------------------------------------------------------
-- Bhavesh signs in for the first time and registers.
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select is(public.my_registration(), null, 'a new sign-in has no registration yet');
select throws_ok($$ select public.devotee_find('{}'::jsonb) $$, '42501', null,
  'a new sign-in cannot search devotees');
select throws_ok($$ select public.my_profile() $$, '42501', null,
  'a new sign-in has no devotee profile');
select ok(exists (select 1 from public.registration_branches() where code = 'AMD11'),
  'applicants can choose from the branches');
select throws_ok($$ select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333'),
                     pg_temp.v('vastral'), null, '') $$, '22023', 'please agree to how your details are used',
  'consent is required');
select throws_ok($$ select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333') - 'contacts',
                     pg_temp.v('vastral'), null, '2026-12-v1') $$, '22023', 'give a mobile number',
  'a mobile number is required');
select throws_ok($$ select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '12'),
                     pg_temp.v('vastral'), null, '2026-12-v1') $$, '22023', null,
  'a bad mobile number is refused');
select throws_ok($$ select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333') || '{"notes":"x"}',
                     pg_temp.v('vastral'), null, '2026-12-v1') $$, '22023', 'unknown field notes',
  'applicants cannot fill staff fields');
select throws_ok($$ select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333'),
                     null, null, '2026-12-v1') $$, '22023', 'choose the place where you live',
  'the place they live is required');
insert into t values ('reg1', public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333'),
  pg_temp.v('vastral'), null, '2026-12-v1'));
select is(public.my_registration() ->> 'status', 'pending', 'the registration waits for review');
select is(public.my_registration() #>> '{proposed,contacts,0,value}', '+919825033333',
  'the mobile number is stored normalized');
select is((pg_temp.app('00000000-0000-0000-0000-0000000001a4')).consent_version, '2026-12-v1',
  'the consent version is recorded');
select is(public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333'),
  pg_temp.v('vastral'), pg_temp.v('amd'), '2026-12-v1'), pg_temp.v('reg1'),
  'sending it again updates the same registration');
select throws_ok($$ select * from public.registration_list() $$, '42501', null,
  'applicants cannot see the review list');
select throws_ok($$ select count(*) from core.change_request $$, '42501', null,
  'the requests table cannot be read directly');
select throws_ok($$ select public.devotee_get(pg_temp.v('ramesh')) $$, '42501', null,
  'a pending applicant cannot open devotee records');

-- ---------------------------------------------------------------------------
-- Review by area.
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a3');
select is((select count(*) from public.registration_list() where id = pg_temp.v('reg1')), 0::bigint,
  'a reviewer in another area does not see the registration');
select throws_ok($$ select public.registration_get(pg_temp.v('reg1')) $$, 'P0002', null,
  'a reviewer in another area cannot open it');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a7');
select throws_ok($$ select * from public.registration_list() $$, '42501', null,
  'an editor without the review permission cannot see registrations');
select is(public.review_counts(), '{"changes": 0, "registrations": 0}'::jsonb,
  'an editor without review permissions sees no counts');

select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select is((select full_name from public.registration_list() where id = pg_temp.v('reg1')), 'Bhavesh Patel',
  'the reviewer for the area sees the registration');
select is((public.review_counts() ->> 'registrations')::int, 1, 'the menu counts it');
select is(public.registration_get(pg_temp.v('reg1')) ->> 'email', 'bhavesh11@test.local',
  'the reviewer sees the sign-in email');
select ok(exists (select 1 from jsonb_array_elements(public.registration_get(pg_temp.v('reg1')) -> 'matches') m
                  where (m ->> 'id')::uuid = pg_temp.v('bhav_amd') and m -> 'reasons' ? 'name'),
  'a devotee with the same name in the area shows as a possible duplicate');
select is(public.registration_get(pg_temp.v('reg1')) -> 'outside_matches', '1'::jsonb,
  'a same-name record outside the area is counted, not shown');
select ok(not exists (select 1 from jsonb_array_elements(public.registration_get(pg_temp.v('reg1')) -> 'matches') m
                      where (m ->> 'id')::uuid = pg_temp.v('amit')),
  'records outside the area are not listed');
select throws_ok($$ select public.registration_review(pg_temp.v('reg1'), 'approve', '{}') $$, '22023',
  'check the possible duplicates first', 'approval needs the duplicate check (BR-4)');
select throws_ok($$ select public.registration_review(pg_temp.v('reg1'), 'correct', '{}') $$, '22023',
  'write a note for the applicant', 'a correction needs a note');
select is(public.registration_review(pg_temp.v('reg1'), 'correct', '{"note":"Please add your father''s name"}') ->> 'status',
  'needs_correction', 'the reviewer asks for a correction');
select throws_ok($$ select public.registration_review(pg_temp.v('reg1'), 'approve', '{"duplicates_checked":true}') $$,
  '22023', 'this registration is not waiting for review', 'it cannot be approved while being corrected');

select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select is(public.my_registration() ->> 'review_note', 'Please add your father''s name',
  'the applicant sees what to fix');
select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333') || '{"father_name":"Ramesh"}',
  pg_temp.v('vastral'), pg_temp.v('amd'), '2026-12-v1');
select is(public.my_registration() ->> 'status', 'pending', 'sending the fix puts it back in the queue');

select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select lives_ok($$ select public.registration_review(pg_temp.v('reg1'), 'approve', jsonb_build_object(
    'duplicates_checked', true, 'relative_id', pg_temp.v('ramesh'), 'relationship_type_id', pg_temp.rel('father'))) $$,
  'the reviewer approves and links Ramesh as the father');
select isnt((pg_temp.req(pg_temp.v('reg1'))).devotee_id, null, 'approval makes a devotee record');
insert into t values ('bhavesh', (pg_temp.req(pg_temp.v('reg1'))).devotee_id);
select is((pg_temp.app('00000000-0000-0000-0000-0000000001a4')).devotee_id, pg_temp.v('bhavesh'),
  'the sign-in is linked to the new record');
select ok(pg_temp.has_role('00000000-0000-0000-0000-0000000001a4', 'devotee'), 'the applicant gets the Devotee role');
select is(pg_temp.branch_of(pg_temp.v('bhavesh')), pg_temp.v('amd'), 'the record is in the chosen branch');
select is((pg_temp.home(pg_temp.v('bhavesh'))).geo_unit_id, pg_temp.v('vastral'), 'the home address is where they live');
select is((pg_temp.devotee(pg_temp.v('bhavesh'))).father_name, 'Ramesh', 'the corrected details are kept');
select is((select count(*) from public.registration_list('approved') where id = pg_temp.v('reg1')), 1::bigint,
  'approved registrations stay listed as approved');

-- ---------------------------------------------------------------------------
-- The new devotee's own views.
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select is(public.my_registration() ->> 'status', 'approved', 'the applicant sees the approval');
select is(public.my_profile() #>> '{devotee,full_name}', 'Bhavesh Patel', 'the devotee sees their own record');
select ok(not (public.my_profile() -> 'devotee') ? 'notes', 'the devotee does not see staff notes');
select is(public.my_family() #>> '{relatives,0,full_name}', 'Ramesh Patel', 'the verified father shows in My Family');
select is(public.my_family() #>> '{relatives,0,relationship,code}', 'father', 'with the relationship');
select ok(not (public.my_family() -> 'relatives' -> 0) ?| array['primary_mobile', 'contacts', 'addresses', 'notes'],
  'family members show no phone, address or notes');
select throws_ok($$ select public.devotee_get(pg_temp.v('ramesh')) $$, '42501', null,
  'a devotee cannot open a relative''s full record');
select throws_ok($$ select public.registration_submit(pg_temp.reg('Bhavesh', 'Patel', '+91 98250 33333'),
                     pg_temp.v('vastral'), null, '2026-12-v1') $$, '22023', 'your account is already linked to a devotee record',
  'a linked account cannot register again');

-- A claimed relationship that nobody verified stays hidden (BR-37).
reset role;
insert into core.devotee_relationship (pair_id, from_devotee_id, to_devotee_id, relationship_type_id, verification_status, source)
values (gen_random_uuid(), pg_temp.v('kokila'), pg_temp.v('bhavesh'), pg_temp.rel('mother'), 'claimed', 'self_registration');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select is(jsonb_array_length(public.my_family() -> 'relatives'), 1, 'an unverified relationship is not shown');

-- ---------------------------------------------------------------------------
-- Ramesh signs in and asks to be linked to his existing record.
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a5');
insert into t values ('reg2', public.registration_submit(pg_temp.reg('Ramesh', 'Patel', '98250 11111'),
  pg_temp.v('mani'), null, '2026-12-v1'));
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select ok(exists (select 1 from jsonb_array_elements(public.registration_get(pg_temp.v('reg2')) -> 'matches') m
                  where (m ->> 'id')::uuid = pg_temp.v('ramesh') and m -> 'reasons' ? 'phone'),
  'the existing record matches by mobile number');
select pg_temp.devotee_count() as n \gset
select is(public.registration_review(pg_temp.v('reg2'), 'approve', jsonb_build_object(
    'duplicates_checked', true, 'devotee_id', pg_temp.v('ramesh'))) ->> 'linked', 'true',
  'the reviewer links the sign-in to the existing record');
select is(pg_temp.devotee_count(), :n::bigint, 'linking makes no new record (BR-5)');
select is((pg_temp.app('00000000-0000-0000-0000-0000000001a5')).devotee_id, pg_temp.v('ramesh'),
  'Ramesh''s sign-in now opens his record');

-- Tarun tries to claim Ramesh's record too.
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a6');
insert into t values ('reg3', public.registration_submit(pg_temp.reg('Tarun', 'Joshi', '+91 98250 44444'),
  pg_temp.v('mani'), null, '2026-12-v1'));
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select throws_ok($$ select public.registration_review(pg_temp.v('reg3'), 'approve', jsonb_build_object(
    'duplicates_checked', true, 'devotee_id', pg_temp.v('ramesh'))) $$, '23505',
  'this devotee record already has a sign-in', 'a record can have only one sign-in');
select is(public.registration_review(pg_temp.v('reg3'), 'reject', '{"note":"We could not confirm who you are"}') ->> 'status',
  'rejected', 'the reviewer rejects with a reason');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a6');
select is(public.my_registration() ->> 'review_note', 'We could not confirm who you are', 'the applicant sees the reason');
insert into t values ('reg4', public.registration_submit(pg_temp.reg('Tarun', 'Joshi', '+91 98250 44444'),
  pg_temp.v('mani'), null, '2026-12-v1'));
select isnt(pg_temp.v('reg4'), pg_temp.v('reg3'), 'after a rejection a new registration can be sent');
select lives_ok($$ select public.registration_withdraw() $$, 'the applicant can withdraw it');
select is(public.my_registration() ->> 'status', 'withdrawn', 'it shows as withdrawn');

-- ---------------------------------------------------------------------------
-- Change requests from Bhavesh.
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select throws_ok($$ select public.change_request_submit('profile_update', '{"gender":"female"}') $$, '22023',
  'that cannot be changed by request: gender', 'gender cannot be changed by request');
select throws_ok($$ select public.change_request_submit('profile_update', '{"note":"hello"}') $$, '22023',
  'say what should change', 'a request must change something');
insert into t values ('cr1', public.change_request_submit('profile_update', jsonb_build_object(
  'occupation', 'Teacher', 'home_address', jsonb_build_object(
    'geo_unit_id', pg_temp.v('mani'), 'house_ownership', 'owned', 'full_address', '7 Lake View'))));
select throws_ok($$ select public.change_request_submit('profile_update', '{"occupation":"Doctor"}') $$, '23505',
  'you already have a change waiting for review', 'only one profile change waits at a time');
select is((pg_temp.devotee(pg_temp.v('bhavesh'))).occupation, null, 'nothing changes before approval');
select is(public.my_requests() -> 0 ->> 'status', 'pending', 'the devotee sees the request waiting');

select pg_temp.login_as('00000000-0000-0000-0000-0000000001a3');
select throws_ok($$ select public.change_request_get(pg_temp.v('cr1')) $$, 'P0002', null,
  'a reviewer in another area cannot open the request');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select ok(exists (select 1 from jsonb_array_elements(public.change_request_get(pg_temp.v('cr1')) -> 'changes') c
                  where c ->> 'field' = 'occupation' and c -> 'old' = 'null'::jsonb and c ->> 'new' = 'Teacher'),
  'the reviewer sees the old and new value');
select lives_ok($$ select public.change_request_review(pg_temp.v('cr1'), 'approve') $$, 'the reviewer approves');
select is((pg_temp.devotee(pg_temp.v('bhavesh'))).occupation, 'Teacher', 'approval applies the change');
select is((pg_temp.home(pg_temp.v('bhavesh'))).full_address, '7 Lake View', 'the new home address is current');
select is(pg_temp.closed_homes(pg_temp.v('bhavesh')), 1::bigint, 'the old home address is kept as history');

-- Family link: "Kokila is my mother".
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select ok(exists (select 1 from public.relationship_type_list() where code = 'mother'),
  'a devotee can list relationship types for a link request');
insert into t values ('cr2', public.change_request_submit('family_link', jsonb_build_object(
  'relationship_type_id', pg_temp.rel('mother'), 'relative_name', 'Kokila Patel')));
select is(jsonb_array_length(public.my_family() -> 'pending_links'), 1, 'the link waits in My Family');
-- The claimed edge from before is ended, so staff add a verified one.
reset role;
update core.devotee_relationship set valid_to = current_date, end_kind = 'mistake', end_reason = 'Test cleanup',
  ended_at = now() where from_devotee_id = pg_temp.v('kokila') and to_devotee_id = pg_temp.v('bhavesh');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select ok(exists (select 1 from jsonb_array_elements(public.change_request_get(pg_temp.v('cr2')) -> 'matches') m
                  where (m ->> 'id')::uuid = pg_temp.v('kokila')),
  'the reviewer is offered Kokila as the relative');
select throws_ok($$ select public.change_request_review(pg_temp.v('cr2'), 'approve') $$, '22023',
  'choose who the relative is', 'approving a link needs the relative');
select lives_ok($$ select public.change_request_review(pg_temp.v('cr2'), 'approve',
                     jsonb_build_object('relative_id', pg_temp.v('kokila'))) $$, 'the reviewer approves the link');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select ok(exists (select 1 from jsonb_array_elements(public.my_family() -> 'relatives') r
                  where r ->> 'full_name' = 'Kokila Patel' and r #>> '{relationship,code}' = 'mother'),
  'the verified mother shows in My Family');

-- Correction and withdrawal of a change.
insert into t values ('cr3', public.change_request_submit('profile_update', '{"education":"B.Ed"}'));
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a2');
select public.change_request_review(pg_temp.v('cr3'), 'correct', '{"note":"Please give the full degree name"}');
select pg_temp.login_as('00000000-0000-0000-0000-0000000001a4');
select lives_ok($$ select public.change_request_resubmit(pg_temp.v('cr3'), '{"education":"Bachelor of Education"}') $$,
  'the devotee sends the correction');
select is((pg_temp.req(pg_temp.v('cr3'))).proposed ->> 'education', 'Bachelor of Education', 'the request holds the fix');
select lives_ok($$ select public.change_request_withdraw(pg_temp.v('cr3')) $$, 'the devotee withdraws it');
select is((pg_temp.devotee(pg_temp.v('bhavesh'))).education, null, 'a withdrawn change is never applied');

-- Requests are never deleted, and anon cannot use the functions.
reset role;
select throws_ok($$ delete from core.change_request where id = pg_temp.v('cr3') $$, null, null,
  'requests cannot be deleted');
set local role anon;
select throws_ok($$ select public.my_registration() $$, '42501', null, 'signed-out callers cannot use registration');

select * from finish();
rollback;
