-- pgTAP tests for adding a devotee together with relatives and a family.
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
create function pg_temp.members(p_family uuid) returns text[] language sql security definer as $$
  select array_agg(d.first_name || ':' || m.membership_type || case when m.is_primary then '' else ':second' end
                   order by d.first_name)
  from core.family_membership m join core.devotee d on d.id = m.devotee_id
  where m.family_id = p_family and m.valid_to is null $$;
create function pg_temp.head(p_family uuid) returns text language sql security definer as $$
  select d.first_name from core.family f join core.devotee d on d.id = f.head_devotee_id where f.id = p_family $$;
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
-- 1. A devotee with new parents, a brother and a sister: one new family
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000182');
insert into t select 'fam1', (public.devotee_create_with_family(
  pg_temp.person('Kiran', 'male'),
  jsonb_build_object('new_family_name', ' Test family ', 'link_relatives', true, 'relatives', jsonb_build_array(
    pg_temp.new_rel('father', 'Ramesh', 'male'), pg_temp.new_rel('mother', 'Kokila', 'female'),
    pg_temp.new_rel('brother', 'Nilesh', 'male'), pg_temp.new_rel('sister', 'Priya', 'female')))) ->> 'family_id')::uuid;

select is(pg_temp.members(pg_temp.v('fam1')),
  array['Kiran:birth', 'Kokila:marriage', 'Nilesh:birth', 'Priya:birth', 'Ramesh:birth'],
  'everyone is in the one family, as their main family');
select is((public.family_get(pg_temp.v('fam1')) ->> 'family_name'), 'Test family', 'the family has the name given');
select is(pg_temp.head(pg_temp.v('fam1')), 'Ramesh', 'the father is its head');
select is(pg_temp.branch_of('Priya'), pg_temp.v('amd'), 'a new relative is in the devotee''s branch');
select is(pg_temp.rel('Ramesh', 'Kiran'), 'father', 'the father is linked');
select is(pg_temp.rel('Kiran', 'Kokila'), 'son', 'with the reverse');
select is(pg_temp.rel('Kiran', 'Priya'), 'brother', 'and to the sister');
select is(pg_temp.rel('Ramesh', 'Kokila'), 'husband', 'the parents are husband and wife');
select is(pg_temp.rel('Kokila', 'Nilesh'), 'mother', 'the mother is the brother''s mother');
select is(pg_temp.rel('Priya', 'Ramesh'), 'daughter', 'the sister is the father''s daughter');
select is(pg_temp.rel('Nilesh', 'Priya'), NULL, 'brother and sister are worked out through the parents, not stored');

-- ---------------------------------------------------------------------------
-- 2. Joining the family of someone already recorded
-- ---------------------------------------------------------------------------
select lives_ok($$ select public.devotee_create_with_family(pg_temp.person('Hetal', 'female'),
  jsonb_build_object('family_id', pg_temp.v('fam1'), 'relatives',
    jsonb_build_array(pg_temp.old_rel('husband', pg_temp.who('Kiran'))))) $$, 'a wife joins her husband''s family');
select ok('Hetal:marriage' = any (pg_temp.members(pg_temp.v('fam1'))), 'by marriage');
select is(cardinality(pg_temp.members(pg_temp.v('fam1'))), 6, 'and the husband is not added twice');
select is(pg_temp.head(pg_temp.v('fam1')), 'Ramesh', 'an existing family keeps its head');

select lives_ok($$ select public.devotee_create_with_family(pg_temp.person('Asha', 'female'),
  jsonb_build_object('family_id', pg_temp.v('fam1'), 'link_relatives', true, 'relatives',
    jsonb_build_array(pg_temp.old_rel('father', pg_temp.who('Ramesh')),
                      pg_temp.old_rel('brother', pg_temp.who('Kiran'))))) $$,
  'linking skips a father already recorded');
select is(pg_temp.rel('Ramesh', 'Asha'), 'father', 'the new daughter is linked');

-- No relatives: just into a family, belonging as said.
select lives_ok($$ select public.devotee_create_with_family(pg_temp.person('Guest', 'male'),
  jsonb_build_object('family_id', pg_temp.v('fam1'), 'membership_type', 'adoption')) $$, 'relatives are optional');
select ok('Guest:adoption' = any (pg_temp.members(pg_temp.v('fam1'))), 'the way they belong is kept');

-- Someone in another family is linked but stays where they are.
insert into t select 'fam2', (public.devotee_create_with_family(pg_temp.person('Suresh', 'male'),
  jsonb_build_object('new_family_name', 'Second', 'relatives', jsonb_build_array(
    pg_temp.old_rel('sister', pg_temp.who('Priya')), pg_temp.new_rel('wife', 'Lata', 'female'),
    pg_temp.new_rel('son', 'Dev', 'male')))) ->> 'family_id')::uuid;
select is(pg_temp.members(pg_temp.v('fam2')), array['Dev:birth', 'Lata:marriage', 'Suresh:birth'],
  'a relative who has a family stays in it');
select is(pg_temp.rel('Priya', 'Suresh'), 'sister', 'but is linked');
select is(pg_temp.head(pg_temp.v('fam2')), 'Suresh', 'without a father the devotee is the head');
select is(pg_temp.rel('Lata', 'Dev'), NULL, 'relatives are not linked to each other unless asked');

-- A woman with husband, son and father-in-law; and siblings without parents.
insert into t select 'fam3', (public.devotee_create_with_family(pg_temp.person('Meena', 'female'),
  jsonb_build_object('new_family_name', 'Third', 'link_relatives', true, 'relatives', jsonb_build_array(
    pg_temp.new_rel('husband', 'Amit', 'male'), pg_temp.new_rel('son', 'Yash', 'male'),
    pg_temp.new_rel('father_in_law', 'Mohan', 'male')))) ->> 'family_id')::uuid;
select is(pg_temp.members(pg_temp.v('fam3')), array['Amit:birth', 'Meena:marriage', 'Mohan:birth', 'Yash:birth'],
  'a wife belongs by marriage, her husband''s side by birth');
select is(pg_temp.head(pg_temp.v('fam3')), 'Amit', 'the husband is the head');
select is(pg_temp.rel('Amit', 'Yash'), 'father', 'the husband is the son''s father');
select lives_ok($$ select public.devotee_create_with_family(pg_temp.person('Om', 'male'),
  jsonb_build_object('new_family_name', 'Fourth', 'link_relatives', true, 'relatives', jsonb_build_array(
    pg_temp.new_rel('brother', 'Jay', 'male'), pg_temp.new_rel('sister', 'Rupa', 'female')))) $$, 'siblings only');
select is(pg_temp.rel('Jay', 'Rupa'), 'brother', 'siblings without a parent are linked to each other');

-- ---------------------------------------------------------------------------
-- 3. Refusals save nothing at all
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000183');
insert into t values ('far', public.devotee_create(pg_temp.person('Faraway', 'male', 'srt')));
insert into t values ('farfam', public.family_create('Far family', null, pg_temp.v('srt')));
select pg_temp.login_as('00000000-0000-0000-0000-000000000182');
create temp table before_counts as select pg_temp.counts() c;

select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'), '{}') $$,
  '22023', 'choose a family or name a new one', 'a family is needed');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('new_family_name', 'N', 'relatives', jsonb_build_array(
    pg_temp.new_rel('father', 'Y', 'male'), pg_temp.new_rel('mother', 'Z', 'male')))) $$,
  '22023', NULL, 'a mother cannot be a man');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('new_family_name', 'N', 'relatives', jsonb_build_array(pg_temp.new_rel('father', ' ', 'male')))) $$,
  '22023', 'first name is required', 'a relative needs a name');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('new_family_name', 'N', 'relatives', jsonb_build_array(
    jsonb_build_object('type_id', pg_temp.rt('father'))))) $$,
  '22023', 'choose the relative', 'a relative must be someone');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'female'),
  jsonb_build_object('new_family_name', 'N', 'relatives', jsonb_build_array(
    pg_temp.old_rel('husband', pg_temp.who('Kiran'))))) $$,
  '23505', NULL, 'nobody gets a second wife');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('new_family_name', 'N', 'relatives', jsonb_build_array(
    pg_temp.old_rel('father', pg_temp.v('far'))))) $$,
  'P0002', NULL, 'a relative outside the user''s areas is refused');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('family_id', pg_temp.v('farfam'))) $$,
  'P0002', 'family not found', 'so is a family outside them');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male', 'srt'),
  jsonb_build_object('new_family_name', 'N')) $$, '42501', NULL, 'and a branch outside them');
select is(pg_temp.counts(), (select c from before_counts), 'a refused call leaves nothing behind');

select pg_temp.login_as('00000000-0000-0000-0000-000000000184');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('new_family_name', 'N')) $$, '42501', NULL, 'family.manage is needed');
select pg_temp.login_as('00000000-0000-0000-0000-000000000185');
select throws_ok($$ select public.devotee_create_with_family(pg_temp.person('X', 'male'),
  jsonb_build_object('new_family_name', 'N')) $$, '42501', NULL, 'a devotee user cannot do this');
select throws_ok($$ select core.link_relatives_together('{}', '{}') $$, '42501', NULL, 'the helper is not callable');

select * from finish();
rollback;
