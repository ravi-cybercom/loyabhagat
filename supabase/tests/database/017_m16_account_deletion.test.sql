-- pgTAP tests for M16: account deletion requests and legal erasure.
-- Acceptance: a devotee asks for deletion; an Admin erases the record; the
-- personal details, the login and the audit details are gone, the family
-- relationships and an audit tombstone remain.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(63);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000161', 'admin16@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000162', 'admin16b@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000163', 'radmin16@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000164', 'editor16@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000165', 'self16@test.local',   '{"full_name":"Kanu Shah"}'),
  ('00000000-0000-0000-0000-000000000166', 'self16b@test.local',  '{"full_name":"Mira Shah"}'),
  ('00000000-0000-0000-0000-000000000167', 'self16c@test.local',  '{"full_name":"Hari Desai"}'),
  ('00000000-0000-0000-0000-000000000168', 'new16@test.local',    '{"full_name":"New Person"}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-000000000161', 'admin'),
             ('00000000-0000-0000-0000-000000000162', 'admin'),
             ('00000000-0000-0000-0000-000000000163', 'restricted_admin'),
             ('00000000-0000-0000-0000-000000000164', 'editor'),
             ('00000000-0000-0000-0000-000000000165', 'devotee'),
             ('00000000-0000-0000-0000-000000000166', 'devotee'),
             ('00000000-0000-0000-0000-000000000167', 'devotee')) v(uid, code)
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
create temp table j (k text primary key, v jsonb);
grant all on j to authenticated;
create function pg_temp.j(p_k text) returns jsonb language sql as $$ select v from j where k = p_k $$;
grant execute on function pg_temp.j(text) to authenticated;

insert into t values ('husband', (select id from core.relationship_type where code = 'husband'));
insert into t values ('ahmedabad', (select id from core.geo_unit where name = 'Ahmedabad' order by created_at limit 1));

-- Setup by the admin: three devotees with logins, a family link, contacts,
-- a language, an admin note and a photo.
select pg_temp.login_as('00000000-0000-0000-0000-000000000161');
insert into t values ('amd_b', public.admin_branch_create('AMD16', 'Ahmedabad Branch 16'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000164', '{}', array[pg_temp.v('amd_b')]);
insert into t values ('kanu', public.devotee_create(jsonb_build_object(
  'first_name', 'Kanu', 'surname', 'Shah', 'gender', 'male', 'date_of_birth', '1950-03-01',
  'father_name', 'Mohan', 'occupation', 'Teacher', 'blood_group', 'B+', 'notes', 'Sings bhajans',
  'branch_id', pg_temp.v('amd_b'), 'languages', jsonb_build_array('gu'),
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '9898016001', 'is_primary', true)))));
insert into t values ('mira', public.devotee_create(jsonb_build_object(
  'first_name', 'Mira', 'surname', 'Shah', 'gender', 'female', 'branch_id', pg_temp.v('amd_b'))));
insert into t values ('hari', public.devotee_create(jsonb_build_object(
  'first_name', 'Hari', 'surname', 'Desai', 'gender', 'male', 'branch_id', pg_temp.v('amd_b'),
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '9898016003', 'is_primary', true)))));
select public.devotee_add_relationship(pg_temp.v('kanu'),
  pg_temp.v('husband'), pg_temp.v('mira'));
select public.admin_note_add(pg_temp.v('kanu'), 'general', 'Private note about Kanu');
reset role;
update core.app_user set devotee_id = pg_temp.v('kanu') where id = '00000000-0000-0000-0000-000000000165';
update core.app_user set devotee_id = pg_temp.v('mira') where id = '00000000-0000-0000-0000-000000000166';
update core.app_user set devotee_id = pg_temp.v('hari') where id = '00000000-0000-0000-0000-000000000167';
insert into t values ('photo', gen_random_uuid());
insert into core.devotee_photo (id, devotee_id, storage_path, thumb_path)
values (pg_temp.v('photo'), pg_temp.v('kanu'),
        pg_temp.v('kanu')::text || '/' || pg_temp.v('photo')::text || '.jpg',
        pg_temp.v('kanu')::text || '/' || pg_temp.v('photo')::text || '_thumb.jpg');

-- Kanu also has a profile change request waiting.
select pg_temp.login_as('00000000-0000-0000-0000-000000000165', 'aal1');
insert into t values ('kanu_cr', public.change_request_submit('profile_update', '{"occupation":"Retired"}'));

-- ---------------------------------------------------------------------------
-- Asking
-- ---------------------------------------------------------------------------
select is(public.my_account_deletion(), null, 'nothing asked yet');
insert into t values ('kanu_req', public.account_deletion_request('  Moving away  '));
select is(public.my_account_deletion() ->> 'status', 'pending', 'the request shows as pending');
select throws_ok($$ select public.account_deletion_request() $$, '23505',
  'you have already asked for your account to be deleted', 'only one open request at a time');
select lives_ok($$ select public.account_deletion_withdraw() $$, 'a request can be withdrawn');
select is(public.my_account_deletion(), null, 'nothing open after withdrawing');
select throws_ok($$ select public.account_deletion_withdraw() $$, 'P0002',
  'there is no deletion request to withdraw', 'nothing left to withdraw');
select throws_ok($$ select public.account_deletion_request(repeat('x', 501)) $$, '22023',
  'keep the reason under 500 characters', 'the reason has a length limit');
delete from t where k = 'kanu_req';
insert into t values ('kanu_req', public.account_deletion_request('Moving away'));
reset role;
select is((select reason from core.deletion_request where id = pg_temp.v('kanu_req')), 'Moving away',
  'the reason is kept while the request is open');
select is((select reason from core.deletion_request where user_id = '00000000-0000-0000-0000-000000000165'
           and status = 'withdrawn'), null, 'a withdrawn request keeps no reason');

-- Users who are not devotees can ask too (a pending registration).
select pg_temp.login_as('00000000-0000-0000-0000-000000000168', 'aal1');
insert into t values ('new_reg', public.registration_submit(jsonb_build_object(
  'first_name', 'New', 'surname', 'Person', 'gender', 'male',
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '9898016008', 'is_primary', true)),
  'address', jsonb_build_object('house_ownership', 'rented', 'full_address', '5 Test Road')),
  pg_temp.v('ahmedabad'), null, '2026-12-v1'));
insert into t values ('new_req', public.account_deletion_request());
select ok(pg_temp.v('new_req') is not null, 'someone without a devotee record can ask');

-- Mira and Hari ask too.
select pg_temp.login_as('00000000-0000-0000-0000-000000000166', 'aal1');
insert into t values ('mira_req', public.account_deletion_request());
select pg_temp.login_as('00000000-0000-0000-0000-000000000167', 'aal1');
insert into t values ('hari_req', public.account_deletion_request());
reset role;

select throws_ok($$ set local role anon; select public.account_deletion_request() $$, '42501',
  null, 'signed-out callers cannot ask');

-- ---------------------------------------------------------------------------
-- Who may decide
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000164');
select throws_ok($$ select * from public.account_deletion_list() $$, '42501', null, 'an editor cannot see the queue');
select throws_ok($$ select public.account_deletion_review(pg_temp.v('kanu_req'), 'erase') $$, '42501', null,
  'an editor cannot decide');
select is(public.account_deletion_count(), 0, 'an editor sees no count');
select pg_temp.login_as('00000000-0000-0000-0000-000000000163');
select throws_ok($$ select * from public.account_deletion_list() $$, '42501', null,
  'a Restricted Admin cannot see the queue');
select throws_ok($$ select public.devotee_erase(pg_temp.v('hari'), 'Letter 12') $$, '42501', null,
  'a Restricted Admin cannot erase');
select pg_temp.login_as('00000000-0000-0000-0000-000000000161', 'aal1');
select throws_ok($$ select * from public.account_deletion_list() $$, '42501', null,
  'an Admin without the second factor cannot see the queue');
select pg_temp.login_as('00000000-0000-0000-0000-000000000165', 'aal1');
select throws_ok($$ select * from public.account_deletion_list() $$, '42501', null, 'a devotee cannot see the queue');

select pg_temp.login_as('00000000-0000-0000-0000-000000000161');
select is(public.account_deletion_count(), 4, 'the Admin sees four waiting');
select is((select count(*)::int from public.account_deletion_list()), 4, 'the queue lists four');
select is((select devotee_name from public.account_deletion_list() where id = pg_temp.v('kanu_req')),
  'Kanu Shah', 'the queue names the devotee');
select is((select display_name from public.account_deletion_list() where id = pg_temp.v('new_req')),
  'New Person', 'the queue names a user without a record by their account name');
select throws_ok($$ select public.account_deletion_review(pg_temp.v('kanu_req'), 'delete') $$, '22023',
  'action must be erase, account_only or reject', 'only known actions');
select throws_ok($$ select public.account_deletion_review(pg_temp.v('kanu_req'), 'reject') $$, '22023',
  'give a reason', 'rejecting needs a reason');
select throws_ok($$ select public.account_deletion_review(pg_temp.v('kanu_req'), 'account_only', '  ') $$, '22023',
  'give a reason', 'keeping the record needs a reason');

-- An Admin's own request needs another Admin.
reset role;
update core.app_user set devotee_id = null where id = '00000000-0000-0000-0000-000000000167';
select pg_temp.login_as('00000000-0000-0000-0000-000000000162');
insert into t values ('admin_req', public.account_deletion_request());
select throws_ok($$ select public.account_deletion_review(pg_temp.v('admin_req'), 'erase') $$, '42501',
  'another Admin must decide your own request', 'nobody decides their own request');
select ok((select is_mine from public.account_deletion_list() where id = pg_temp.v('admin_req')),
  'the queue marks your own request');
select public.account_deletion_withdraw();
reset role;
update core.app_user set devotee_id = pg_temp.v('hari') where id = '00000000-0000-0000-0000-000000000167';

-- ---------------------------------------------------------------------------
-- Reject
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000161');
select is(public.account_deletion_review(pg_temp.v('mira_req'), 'reject', 'Please call the office first'), null,
  'rejecting leaves nothing to clean up');
reset role;
select is((select array[status, review_note, coalesce(reason, '-')] from core.deletion_request where id = pg_temp.v('mira_req')),
  array['rejected', 'Please call the office first', '-'], 'the rejection is recorded');
select ok(exists (select 1 from core.app_user where id = '00000000-0000-0000-0000-000000000166'),
  'a rejected request keeps the login');

-- ---------------------------------------------------------------------------
-- Erase
-- ---------------------------------------------------------------------------
select ok(exists (select 1 from audit.audit_log where devotee_id = pg_temp.v('kanu') and diff is not null),
  'before erasing, the audit log holds Kanu''s details');
select pg_temp.login_as('00000000-0000-0000-0000-000000000161');
insert into j values ('kanu', public.account_deletion_review(pg_temp.v('kanu_req'), 'erase'));
select is(pg_temp.j('kanu') ->> 'user_id', '00000000-0000-0000-0000-000000000165',
  'the cleanup names the login to remove');
select is(jsonb_array_length(pg_temp.j('kanu') -> 'photo_paths'), 2, 'the cleanup names the photo and thumbnail');
select is(pg_temp.j('kanu') ->> 'request_id', pg_temp.v('kanu_req')::text, 'the cleanup names the request');
select throws_ok($$ select public.devotee_get(pg_temp.v('kanu')) $$, 'P0002', 'devotee not found',
  'an erased record cannot be opened, even by an Admin');
select throws_ok($$ select public.devotee_update(pg_temp.v('kanu'), '{"first_name":"Kanu"}') $$, 'P0002',
  'devotee not found', 'an erased record cannot be edited back');
select is((select count(*)::int from jsonb_array_elements(public.devotee_find('{"q":"Shah"}', null, 200) -> 'rows') r
           where (r ->> 'id')::uuid = pg_temp.v('kanu')), 0, 'an erased record is not found by search');
reset role;

select is((select array[first_name, surname, coalesce(father_name, '-'), coalesce(occupation, '-'),
                        coalesce(blood_group, '-'), coalesce(notes, '-'), coalesce(date_of_birth::text, '-'), record_status]
           from core.devotee where id = pg_temp.v('kanu')),
  array['Erased', 'Devotee', '-', '-', '-', '-', '-', 'erased'], 'the personal fields are cleared');
select ok((select erased_at is not null and devotee_code like 'LB-%' from core.devotee where id = pg_temp.v('kanu')),
  'the code and erasure time remain');
select is((select count(*)::int from core.devotee_contact where devotee_id = pg_temp.v('kanu'))
        + (select count(*)::int from core.devotee_language where devotee_id = pg_temp.v('kanu'))
        + (select count(*)::int from core.admin_note where devotee_id = pg_temp.v('kanu'))
        + (select count(*)::int from core.devotee_photo where devotee_id = pg_temp.v('kanu'))
        + (select count(*)::int from core.devotee_branch_assignment where devotee_id = pg_temp.v('kanu'))
        + (select count(*)::int from core.devotee_admin_profile where devotee_id = pg_temp.v('kanu')),
  0, 'contacts, languages, notes, photos, branch and status are deleted');
select is((select count(*)::int from core.devotee_relationship
           where pg_temp.v('kanu') in (from_devotee_id, to_devotee_id)), 2,
  'the family relationship is kept');
select ok(not exists (select 1 from core.app_user where id = '00000000-0000-0000-0000-000000000165'),
  'the login is removed');
select ok(not exists (select 1 from core.user_role where user_id = '00000000-0000-0000-0000-000000000165'),
  'its roles are removed');
select ok(not exists (select 1 from core.change_request where id = pg_temp.v('kanu_cr')),
  'the waiting change request is removed');
select is((select count(*)::int from audit.audit_log
           where (devotee_id = pg_temp.v('kanu') or (table_name = 'core.devotee' and record_id = pg_temp.v('kanu')::text)
                  or (table_name = 'core.change_request' and record_id = pg_temp.v('kanu_cr')::text)
                  or (table_name = 'core.app_user' and record_id = '00000000-0000-0000-0000-000000000165'))
             and (diff is not null or context is distinct from '{"erased": true}'::jsonb)
             and action <> 'devotee.erase'), 0, 'every audit entry about Kanu is reduced to a tombstone');
select ok(exists (select 1 from audit.audit_log where action = 'account_deletion.erase'
                  and record_id = pg_temp.v('kanu_req')::text
                  and actor_id = '00000000-0000-0000-0000-000000000161'),
  'the erasure itself is logged with who approved it');
select is((select array[status, outcome] from core.deletion_request where id = pg_temp.v('kanu_req')),
  array['completed', 'erased'], 'the request is completed');
select ok(exists (select 1 from audit.audit_log where devotee_id = pg_temp.v('mira') and diff is not null),
  'other devotees'' audit entries are untouched');

-- The audit log is still append-only outside an erasure.
select throws_ok($$ update audit.audit_log set diff = null, context = '{"erased": true}' where id = (select max(id) from audit.audit_log) $$,
  '42501', 'audit_log is append-only', 'audit entries cannot be cleared outside an erasure');
select throws_ok($$ delete from audit.audit_log where id = (select max(id) from audit.audit_log) $$,
  '42501', 'audit_log is append-only', 'audit entries cannot be deleted');
select throws_ok($$ delete from core.devotee where id = pg_temp.v('mira') $$, '42501', null,
  'devotee rows are still never deleted outside an erasure');

-- Cleanup bookkeeping for the server function.
select pg_temp.login_as('00000000-0000-0000-0000-000000000161');
select is(public.account_deletion_cleanup(pg_temp.v('kanu_req')) ->> 'user_id', '00000000-0000-0000-0000-000000000165',
  'the cleanup can be fetched again for a retry');
select ok((select cleanup_pending from public.account_deletion_list('done') where id = pg_temp.v('kanu_req')),
  'the queue shows the cleanup as unfinished');
select public.account_deletion_cleaned(pg_temp.v('kanu_req'));
select is(public.account_deletion_cleanup(pg_temp.v('kanu_req')), null, 'nothing left after it is marked done');

-- ---------------------------------------------------------------------------
-- Keep the record, remove the login
-- ---------------------------------------------------------------------------
insert into j values ('new', public.account_deletion_review(pg_temp.v('new_req'), 'account_only', 'No record to keep'));
select is(pg_temp.j('new') -> 'photo_paths', '[]'::jsonb, 'no photos to remove for a login alone');
reset role;
select ok(not exists (select 1 from core.app_user where id = '00000000-0000-0000-0000-000000000168'),
  'the applicant''s login is removed');
select ok(not exists (select 1 from core.change_request where id = pg_temp.v('new_reg')),
  'their registration is removed with it');

-- ---------------------------------------------------------------------------
-- Erase directly from the profile
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000164');
select throws_ok($$ select public.devotee_erase(pg_temp.v('hari'), 'Letter 12') $$, '42501', null,
  'an editor cannot erase');
select pg_temp.login_as('00000000-0000-0000-0000-000000000161');
select throws_ok($$ select public.devotee_erase(pg_temp.v('hari'), ' ') $$, '22023', null,
  'erasing needs a reason');
insert into j values ('hari', public.devotee_erase(pg_temp.v('hari'), 'Letter 12'));
select is(pg_temp.j('hari') ->> 'user_id', '00000000-0000-0000-0000-000000000167',
  'erasing a record also removes its login');
select throws_ok($$ select public.devotee_erase(pg_temp.v('hari'), 'Letter 12') $$, 'P0002', 'devotee not found',
  'a record cannot be erased twice');
reset role;
select is((select array[status, outcome] from core.deletion_request where id = pg_temp.v('hari_req')),
  array['completed', 'erased'], 'Hari''s own waiting request is answered by the erasure');
select is((select count(*)::int from core.deletion_request where source = 'admin' and devotee_id = pg_temp.v('hari')), 1,
  'the direct erasure is recorded as a request');

select * from finish();
rollback;
