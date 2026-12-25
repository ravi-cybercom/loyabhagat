-- pgTAP tests for adding a devotee together with relatives.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select no_plan();

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000181', 'admin18@test.local',   '{}'),
  ('00000000-0000-0000-0000-000000000182', 'editor18@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000183', 'editor18b@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000184', 'nofam18@test.local',   '{}'),
  ('00000000-0000-0000-0000-000000000185', 'self18@test.local',    '{}');

insert into core.role (code, name) values ('adder18', 'Adds devotees only');
insert into core.role_permission (role_id, permission_code)
select id, p from core.role, unnest(array['devotee.read', 'devotee.create']) p where code = 'adder18';

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-000000000181', 'admin'),
             ('00000000-0000-0000-0000-000000000182', 'editor'),
             ('00000000-0000-0000-0000-000000000183', 'editor'),
             ('00000000-0000-0000-0000-000000000184', 'adder18'),
             ('00000000-0000-0000-0000-000000000185', 'devotee')) v(uid, code)
join core.role r on r.code = v.code;

create function pg_temp.login_as(p_uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end $$;

create temp table t (k text primary key, v uuid);
grant all on t to authenticated;
create function pg_temp.v(p_k text) returns uuid language sql as $$ select v from t where k = p_k $$;
create function pg_temp.rt(p_code text) returns uuid language sql security definer as $$
  select id from core.relationship_type where code = p_code $$;
create function pg_temp.who(p_first text) returns uuid language sql security definer as $$
  select id from core.devotee where first_name = p_first $$;
create function pg_temp.person(p_first text, p_gender text, p_branch text default 'amd') returns jsonb language sql as $$
  select jsonb_build_object('first_name', p_first, 'surname', 'Test18', 'gender', p_gender,
                            'branch_id', pg_temp.v(p_branch)) $$;
-- A relative not recorded yet, and one who is.
create function pg_temp.new_rel(p_code text, p_first text, p_gender text) returns jsonb language sql as $$
  select jsonb_build_object('type_id', pg_temp.rt(p_code),
    'devotee', jsonb_build_object('first_name', p_first, 'surname', 'Test18', 'gender', p_gender)) $$;
create function pg_temp.old_rel(p_code text, p_id uuid) returns jsonb language sql as $$
  select jsonb_build_object('type_id', pg_temp.rt(p_code), 'devotee_id', p_id) $$;
create function pg_temp.rel(p_other text, p_devotee text) returns text language sql security definer as $$
  select k.code from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
  where r.valid_to is null and r.from_devotee_id = pg_temp.who(p_other) and r.to_devotee_id = pg_temp.who(p_devotee) $$;
create function pg_temp.counts() returns text language sql security definer as $$
  select (select count(*) from core.devotee) || '/' || (select count(*) from core.family) || '/' ||
         (select count(*) from core.family_membership) || '/' || (select count(*) from core.devotee_relationship) $$;
create function pg_temp.branch_of(p_first text) returns uuid language sql security definer as $$
  select branch_id from core.devotee_branch_assignment
  where devotee_id = pg_temp.who(p_first) and valid_to is null $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.login_as('00000000-0000-0000-0000-000000000181');
insert into t values ('amd', public.admin_branch_create('AMD18', 'Ahmedabad 18'));
insert into t values ('srt', public.admin_branch_create('SRT18', 'Surat 18'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000182', '{}', array[pg_temp.v('amd')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000183', '{}', array[pg_temp.v('srt')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000184', '{}', array[pg_temp.v('amd')]);

-- ---------------------------------------------------------------------------
-- 1. New parents, a brother and a sister, linked to each other
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000182');
insert into t select 'kiran', public.devotee_create_with_relatives(pg_temp.person('Kiran', 'male'), jsonb_build_array(
    pg_temp.new_rel('father', 'Ramesh', 'male'), pg_temp.new_rel('mother', 'Kokila', 'female'),
    pg_temp.new_rel('brother', 'Nilesh', 'male'), pg_temp.new_rel('sister', 'Priya', 'female')), true);
select is(pg_temp.v('kiran'), pg_temp.who('Kiran'), 'the new devotee''s id comes back');
select is(pg_temp.branch_of('Priya'), pg_temp.v('amd'), 'a new relative is in the devotee''s branch');
select is(pg_temp.rel('Ramesh', 'Kiran'), 'father', 'the father is linked');
select is(pg_temp.rel('Kiran', 'Kokila'), 'son', 'with the reverse');
select is(pg_temp.rel('Kiran', 'Priya'), 'brother', 'and to the sister');
select is(pg_temp.rel('Ramesh', 'Kokila'), 'husband', 'the parents are husband and wife');
select is(pg_temp.rel('Kokila', 'Nilesh'), 'mother', 'the mother is the brother''s mother');
select is(pg_temp.rel('Priya', 'Ramesh'), 'daughter', 'the sister is the father''s daughter');
select is(pg_temp.rel('Nilesh', 'Priya'), NULL, 'brother and sister are worked out through the parents, not stored');
select is((select count(*)::int from jsonb_array_elements(public.devotee_family(pg_temp.who('Kiran')) -> 'relationships')),
  4, 'the profile shows all four');
select is(split_part(pg_temp.counts(), '/', 2) || split_part(pg_temp.counts(), '/', 3), '00',
  'no family and no membership is made');

-- ---------------------------------------------------------------------------
-- 2. Relatives already recorded, and linking only when asked
-- ---------------------------------------------------------------------------
select lives_ok($$ select public.devotee_create_with_relatives(pg_temp.person('Hetal', 'female'),
  jsonb_build_array(pg_temp.old_rel('husband', pg_temp.who('Kiran')))) $$, 'a wife is added to a recorded husband');
select is(pg_temp.rel('Hetal', 'Kiran'), 'wife', 'and linked');
select lives_ok($$ select public.devotee_create_with_relatives(pg_temp.person('Asha', 'female'),
  jsonb_build_array(pg_temp.old_rel('father', pg_temp.who('Ramesh')),
                    pg_temp.old_rel('brother', pg_temp.who('Kiran'))), true) $$,
  'linking skips a father already recorded');
select is(pg_temp.rel('Ramesh', 'Asha'), 'father', 'the new daughter is linked');
select lives_ok($$ select public.devotee_create_with_relatives(pg_temp.person('Suresh', 'male'), jsonb_build_array(
    pg_temp.new_rel('wife', 'Lata', 'female'), pg_temp.new_rel('son', 'Dev', 'male'))) $$, 'a wife and a son');
select is(pg_temp.rel('Lata', 'Dev'), NULL, 'relatives are not linked to each other unless asked');
select lives_ok($$ select public.devotee_create_with_relatives(pg_temp.person('Meena', 'female'), jsonb_build_array(
    pg_temp.new_rel('husband', 'Amit', 'male'), pg_temp.new_rel('son', 'Yash', 'male')), true) $$, 'a husband and a son');
select is(pg_temp.rel('Amit', 'Yash'), 'father', 'the husband is the son''s father');
select lives_ok($$ select public.devotee_create_with_relatives(pg_temp.person('Om', 'male'), jsonb_build_array(
    pg_temp.new_rel('brother', 'Jay', 'male'), pg_temp.new_rel('sister', 'Rupa', 'female')), true) $$, 'siblings only');
select is(pg_temp.rel('Jay', 'Rupa'), 'brother', 'siblings without a parent are linked to each other');
select lives_ok($$ select public.devotee_create_with_relatives(pg_temp.person('Solo', 'male'), '[]') $$,
  'an empty list is fine');

-- ---------------------------------------------------------------------------
-- 3. Refusals save nothing at all
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000183');
insert into t values ('far', public.devotee_create(pg_temp.person('Faraway', 'male', 'srt')));
select pg_temp.login_as('00000000-0000-0000-0000-000000000182');
create temp table before_counts as select pg_temp.counts() c;

select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'), null) $$,
  '22023', 'the relatives must be a list', 'a list is needed');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'), jsonb_build_array(
    pg_temp.new_rel('father', 'Y', 'male'), pg_temp.new_rel('mother', 'Z', 'male'))) $$,
  '22023', NULL, 'a mother cannot be a man');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'),
  jsonb_build_array(pg_temp.new_rel('father', ' ', 'male'))) $$,
  '22023', 'first name is required', 'a relative needs a name');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'),
  jsonb_build_array(jsonb_build_object('type_id', pg_temp.rt('father')))) $$,
  '22023', 'choose the relative', 'a relative must be someone');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'female'),
  jsonb_build_array(pg_temp.old_rel('husband', pg_temp.who('Kiran')))) $$,
  '23505', NULL, 'nobody gets a second wife');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'),
  jsonb_build_array(pg_temp.old_rel('father', pg_temp.v('far')))) $$,
  'P0002', NULL, 'a relative outside the user''s areas is refused');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male', 'srt'), '[]') $$,
  '42501', NULL, 'and a branch outside them');
select is(pg_temp.counts(), (select c from before_counts), 'a refused call leaves nothing behind');

select pg_temp.login_as('00000000-0000-0000-0000-000000000184');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'), '[]') $$,
  '42501', NULL, 'family.manage is needed');
select pg_temp.login_as('00000000-0000-0000-0000-000000000185');
select throws_ok($$ select public.devotee_create_with_relatives(pg_temp.person('X', 'male'), '[]') $$,
  '42501', NULL, 'a devotee user cannot do this');
select throws_ok($$ select core.link_relatives_together('{}', '{}') $$, '42501', NULL, 'the helper is not callable');

select * from finish();
rollback;
