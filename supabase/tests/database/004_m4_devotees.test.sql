-- pgTAP tests for M4: devotee records, contacts, branch history, archive and
-- who may see whom.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(45);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', 'admin4@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000d2', 'radmin4@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000d3', 'editor4a@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000d4', 'editor4b@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000d5', 'self4@test.local', '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000d1', 'admin'),
             ('00000000-0000-0000-0000-0000000000d2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000d3', 'editor'),
             ('00000000-0000-0000-0000-0000000000d4', 'editor'),
             ('00000000-0000-0000-0000-0000000000d5', 'devotee')) v(uid, code)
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
create function pg_temp.count_rows(p_table text, p_devotee uuid) returns int language plpgsql security definer as $$
declare n int;
begin
  execute format('select count(*) from core.%I where devotee_id = $1', p_table) into n using p_devotee;
  return n;
end $$;
grant execute on function pg_temp.count_rows(text, uuid) to authenticated;

-- Two branches; editor A has Ahmedabad branch, editor B has Surat branch.
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d1');
insert into t values ('amd', public.admin_branch_create('AMD', 'Ahmedabad Branch'));
insert into t values ('srt', public.admin_branch_create('SRT', 'Surat Branch'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000d3', '{}', array[pg_temp.v('amd')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000d4', '{}', array[pg_temp.v('srt')]);

-- ---------------------------------------------------------------------------
-- 1. Phone numbers
-- ---------------------------------------------------------------------------
select is(core.normalize_phone('98765 43210'), '+919876543210', '10-digit mobile gets +91');
select is(core.normalize_phone('098765-43210'), '+919876543210', 'leading 0 is dropped');
select is(core.normalize_phone('(079) 2658 1234'), '+917926581234', 'landline with STD code');
select is(core.normalize_phone('0044 20 7946 0958'), '+442079460958', '00 becomes +');
select is(core.normalize_phone('+1 415-555-2671'), '+14155552671', 'foreign number kept');
select throws_ok($$ select core.normalize_phone('12345') $$, '22023', NULL, 'short numbers are refused');

-- ---------------------------------------------------------------------------
-- 2. Create
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d3');
select throws_ok($$ select public.devotee_create(jsonb_build_object(
    'first_name', 'Ramesh', 'surname', 'Patel', 'gender', 'male', 'branch_id', pg_temp.v('srt'))) $$,
  '42501', 'that branch is outside your areas', 'an editor cannot add a devotee to a branch outside their areas');
select throws_ok($$ select public.devotee_create(jsonb_build_object(
    'first_name', 'Ramesh', 'gender', 'male', 'branch_id', pg_temp.v('amd'))) $$,
  '22023', 'surname is required', 'surname is required');
select throws_ok($$ select public.devotee_create(jsonb_build_object(
    'first_name', 'Ramesh', 'surname', 'Patel', 'gender', 'male', 'branch_id', pg_temp.v('amd'),
    'contacts', jsonb_build_array(
      jsonb_build_object('type', 'mobile', 'value', '9876543210', 'is_primary', true),
      jsonb_build_object('type', 'mobile', 'value', '9876500000', 'is_primary', true)))) $$,
  '22023', 'only one main mobile number is allowed', 'only one main mobile');
select throws_ok($$ select public.devotee_create(jsonb_build_object(
    'first_name', 'Ramesh', 'surname', 'Patel', 'gender', 'male', 'branch_id', pg_temp.v('amd'),
    'date_of_birth', (current_date + 1)::text)) $$,
  '22023', 'date of birth is not valid', 'birth date in the future is refused');

insert into t values ('ramesh', public.devotee_create(jsonb_build_object(
  'first_name', 'Ramesh', 'middle_name', 'Kanubhai', 'surname', 'Patel', 'surname_gu', 'પટેલ',
  'father_name', 'Kanubhai Patel', 'gender', 'male', 'branch_id', pg_temp.v('amd'),
  'date_of_birth', (current_date - interval '40 years 2 days')::date::text,
  'joined_sansthan_on', (current_date - interval '10 years')::date::text,
  'contacts', jsonb_build_array(
    jsonb_build_object('type', 'mobile', 'value', '98765 43210', 'is_whatsapp', true),
    jsonb_build_object('type', 'mobile', 'value', '9876500000'),
    jsonb_build_object('type', 'email', 'value', 'Ramesh@Example.org')),
  'languages', jsonb_build_array('gu', 'hi'),
  'vehicles', jsonb_build_array(jsonb_build_object('type', 'bike', 'count', 2)))));

select matches(public.devotee_get(pg_temp.v('ramesh')) ->> 'devotee_code', '^LB-[0-9]{6}$', 'a devotee code is generated');
select is((public.devotee_get(pg_temp.v('ramesh')) ->> 'age')::int, 40, 'age is computed from the birth date');
select is((public.devotee_get(pg_temp.v('ramesh')) ->> 'years_associated')::int, 10, 'years associated is computed');
select is(public.devotee_get(pg_temp.v('ramesh')) -> 'contacts' -> 0 ->> 'value', '+919876543210',
  'the first mobile becomes the main number, stored in E.164');
select is((select count(*)::int from jsonb_array_elements(public.devotee_get(pg_temp.v('ramesh')) -> 'contacts') c
           where (c ->> 'is_primary')::boolean), 1, 'exactly one main number');
select ok(public.devotee_get(pg_temp.v('ramesh')) -> 'contacts' @> '[{"type":"email","value":"ramesh@example.org"}]',
  'email is stored in lower case');
select is(public.devotee_get(pg_temp.v('ramesh')) -> 'languages', '["gu", "hi"]'::jsonb, 'languages are saved');
select is(public.devotee_get(pg_temp.v('ramesh')) -> 'branch' ->> 'code', 'AMD', 'the branch is assigned');

-- ---------------------------------------------------------------------------
-- 3. Who sees whom
-- ---------------------------------------------------------------------------
select is((select count(*)::int from public.devotee_search('patel')), 1, 'editor A finds the devotee by name');
select is((select count(*)::int from public.devotee_search('43210')), 1, 'editor A finds the devotee by mobile digits');
select is((select count(*)::int from public.devotee_search('પટેલ')), 1, 'search works in Gujarati');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000d4');
select is((select count(*)::int from public.devotee_search('patel')), 0, 'editor B does not see a devotee outside their areas');
select throws_ok($$ select public.devotee_get(pg_temp.v('ramesh')) $$, 'P0002', 'devotee not found',
  'editor B cannot open the record');
select throws_ok($$ select public.devotee_update(pg_temp.v('ramesh'), '{"occupation":"x"}') $$, 'P0002', 'devotee not found',
  'editor B cannot edit the record');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000d2');
select is((select count(*)::int from public.devotee_search('patel')), 1, 'restricted admin sees every devotee');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d1', 'aal1');
select throws_ok($$ select * from public.devotee_search('patel') $$, '42501', 'permission denied: devotee.read',
  'an admin without the second factor sees nothing');

reset role;
select set_config('request.jwt.claims', '', true);
select is((select count(*)::int from information_schema.role_table_grants
           where table_schema = 'core' and table_name like 'devotee%' and grantee in ('anon', 'authenticated')), 0,
  'no client role has direct access to devotee tables');

-- A devotee user reads only their own record.
update core.app_user set devotee_id = (select v from t where k = 'ramesh')
where id = '00000000-0000-0000-0000-0000000000d5';
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d5');
select is(public.devotee_get(pg_temp.v('ramesh')) ->> 'first_name', 'Ramesh', 'a devotee reads their own record');
select is((public.devotee_get(pg_temp.v('ramesh')) ->> 'can_edit')::boolean, false, 'but cannot edit it directly');
select throws_ok($$ select * from public.devotee_search('') $$, '42501', 'permission denied: devotee.read',
  'a devotee cannot search other devotees');

-- ---------------------------------------------------------------------------
-- 4. Edit, branch change, archive
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d3');
select lives_ok($$ select public.devotee_update(pg_temp.v('ramesh'), jsonb_build_object(
    'occupation', 'Teacher',
    'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '+91 98765 00000', 'is_primary', true)))) $$,
  'editor A edits the record and its contacts');
select is(public.devotee_get(pg_temp.v('ramesh')) -> 'contacts' -> 0 ->> 'value', '+919876500000',
  'the chosen main number is kept and the others removed');
select is(public.devotee_get(pg_temp.v('ramesh')) ->> 'father_name', 'Kanubhai Patel', 'fields not sent stay as they were');

select throws_ok($$ select public.devotee_change_branch(pg_temp.v('ramesh'), pg_temp.v('srt'), 'Moved') $$,
  '42501', 'that branch is outside your areas', 'an editor cannot move a devotee to a branch outside their areas');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d1');
select throws_ok($$ select public.devotee_change_branch(pg_temp.v('ramesh'), pg_temp.v('srt'), ' ') $$,
  '22023', 'give a reason for the change', 'a reason is required');
select lives_ok($$ select public.devotee_change_branch(pg_temp.v('ramesh'), pg_temp.v('srt'), 'Moved to Surat') $$,
  'admin moves the devotee to Surat');
select is(pg_temp.count_rows('devotee_branch_assignment', pg_temp.v('ramesh')), 2, 'the old branch stays in the history');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000d4');
select is((select count(*)::int from public.devotee_search('patel')), 1, 'editor B now sees the devotee');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d3');
select is((select count(*)::int from public.devotee_search('patel')), 0, 'editor A no longer does');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000d4');
select throws_ok($$ select public.devotee_archive(pg_temp.v('ramesh'), 'Duplicate') $$, '42501',
  'permission denied: devotee.archive', 'an editor cannot archive without the extra permission');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000d2');
select lives_ok($$ select public.devotee_archive(pg_temp.v('ramesh'), 'Duplicate entry') $$, 'restricted admin archives');
select is((select count(*)::int from public.devotee_search('patel')), 0, 'archived devotees are hidden by default');
select is((select count(*)::int from public.devotee_search('patel', null, false, true)), 1,
  'and shown when asked for');
select lives_ok($$ select public.devotee_restore(pg_temp.v('ramesh')) $$, 'restricted admin restores');

reset role;
select throws_ok($$ delete from core.devotee $$, '42501', NULL, 'devotee records are never deleted');

select * from finish();
rollback;
