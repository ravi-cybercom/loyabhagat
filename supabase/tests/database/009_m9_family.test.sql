-- pgTAP tests for M9: relationships, families and marriage. Acceptance: a
-- Patel family of six; the daughter's marriage to a London family shows both
-- families and both addresses; nothing is deleted; reverses follow gender.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(108);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000091', 'admin9@test.local',   '{}'),
  ('00000000-0000-0000-0000-000000000092', 'radmin9@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000093', 'editor9@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000094', 'editor9b@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000095', 'self9@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-000000000091', 'admin'),
             ('00000000-0000-0000-0000-000000000092', 'restricted_admin'),
             ('00000000-0000-0000-0000-000000000093', 'editor'),
             ('00000000-0000-0000-0000-000000000094', 'editor'),
             ('00000000-0000-0000-0000-000000000095', 'devotee')) v(uid, code)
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
create function pg_temp.rt(p_code text) returns uuid language sql security definer as $$
  select id from core.relationship_type where code = p_code $$;
grant execute on function pg_temp.geo(text), pg_temp.rt(text) to authenticated;
create function pg_temp.dev(p_first text, p_surname text, p_gender text, p_branch uuid, p_dob date)
  returns uuid language sql as $$
  select public.devotee_create(jsonb_build_object('first_name', p_first, 'surname', p_surname,
    'gender', p_gender, 'branch_id', p_branch, 'date_of_birth', p_dob)) $$;
grant execute on function pg_temp.dev(text, text, text, uuid, date) to authenticated;
-- How p_other is related to p_devotee on p_devotee's profile.
create function pg_temp.rel(p_devotee uuid, p_other uuid) returns text language sql as $$
  select coalesce(
    (select r ->> 'code' from jsonb_array_elements(public.devotee_family(p_devotee) -> 'relationships') r
     where (r -> 'person' ->> 'id')::uuid = p_other),
    (select 'derived:' || (r ->> 'code') from jsonb_array_elements(public.devotee_family(p_devotee) -> 'derived') r
     where (r -> 'person' ->> 'id')::uuid = p_other)) $$;
grant execute on function pg_temp.rel(uuid, uuid) to authenticated;
create function pg_temp.member(p_family uuid, p_devotee uuid, p_for uuid default null) returns jsonb language sql as $$
  select m from jsonb_array_elements(public.family_get(p_family, p_for) -> 'members') m
  where (m -> 'person' ->> 'id')::uuid = p_devotee $$;
grant execute on function pg_temp.member(uuid, uuid, uuid) to authenticated;
create function pg_temp.edges(p_a uuid, p_b uuid) returns int language sql security definer as $$
  select count(*)::int from core.devotee_relationship
  where (from_devotee_id, to_devotee_id) in ((p_a, p_b), (p_b, p_a)) $$;
grant execute on function pg_temp.edges(uuid, uuid) to authenticated;

-- Setup by the admin. Places: Ahmedabad (seeded district) and London under
-- a new United Kingdom. Branch AMD9 covers Ahmedabad, LDN9 covers London.
-- Editor A works in AMD9, editor B in LDN9.
select pg_temp.login_as('00000000-0000-0000-0000-000000000091');
insert into t values ('uk', public.admin_geo_create(null, 'country', 'United Kingdom'));
insert into t values ('eng', public.admin_geo_create(pg_temp.v('uk'), 'state', 'England'));
insert into t values ('glon', public.admin_geo_create(pg_temp.v('eng'), 'district', 'Greater London'));
insert into t values ('london', public.admin_geo_create(pg_temp.v('glon'), 'city', 'London'));
insert into t values ('amd_b', public.admin_branch_create('AMD9', 'Ahmedabad Branch 9'));
insert into t values ('ldn_b', public.admin_branch_create('LDN9', 'London Branch 9'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000093', '{}', array[pg_temp.v('amd_b')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000094', '{}', array[pg_temp.v('ldn_b')]);

-- The Patel family of six in Ahmedabad and the Shah family in London.
insert into t values ('dada',   pg_temp.dev('Mohan',   'Patel', 'male',   pg_temp.v('amd_b'), '1940-01-01'));
insert into t values ('dadi',   pg_temp.dev('Savita',  'Patel', 'female', pg_temp.v('amd_b'), '1944-01-01'));
insert into t values ('father', pg_temp.dev('Ramesh',  'Patel', 'male',   pg_temp.v('amd_b'), '1965-01-01'));
insert into t values ('mother', pg_temp.dev('Kokila',  'Patel', 'female', pg_temp.v('amd_b'), '1968-01-01'));
insert into t values ('son',    pg_temp.dev('Kiran',   'Patel', 'male',   pg_temp.v('amd_b'), '1992-01-01'));
insert into t values ('dau',    pg_temp.dev('Priya',   'Patel', 'female', pg_temp.v('amd_b'), '1995-01-01'));
insert into t values ('groom',  pg_temp.dev('Amit',    'Shah',  'male',   pg_temp.v('ldn_b'), '1993-01-01'));
insert into t values ('gdad',   pg_temp.dev('Suresh',  'Shah',  'male',   pg_temp.v('ldn_b'), '1960-01-01'));
insert into t values ('other',  pg_temp.dev('Nita',    'Desai', 'female', pg_temp.v('amd_b'), '1990-01-01'));
insert into t values ('dau_home', public.devotee_address_add(pg_temp.v('dau'), jsonb_build_object(
  'address_type', 'current_residential', 'house_ownership', 'family_owned', 'geo_unit_id', pg_temp.geo('Ahmedabad'),
  'full_address', '12 Shanti Nagar', 'valid_from', '2000-01-01')));
reset role;
update core.app_user set devotee_id = pg_temp.v('son') where id = '00000000-0000-0000-0000-000000000095';

-- ---------------------------------------------------------------------------
-- 1. Seeds and permissions
-- ---------------------------------------------------------------------------
select is((select count(*)::int from core.relationship_type where is_system), 16,
  'sixteen built-in relationships are seeded');
select is((select array_agg(code order by code) from core.relationship_type
           where code in ('father','mother','husband','wife','son','daughter','brother','sister','grandfather','grandmother')),
  array['brother','daughter','father','grandfather','grandmother','husband','mother','sister','son','wife'],
  'including the ten from the spec');
select ok(not exists (select 1 from core.relationship_type
                      where is_system
                        and ((inverse_male_id is null and code <> 'husband')
                          or (inverse_female_id is null and code <> 'wife'))),
  'every built-in relationship has its reverses');
select ok(exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
                  where r.code = 'editor' and rp.permission_code = 'family.manage'),
  'editors manage families in their areas');

select pg_temp.login_as('00000000-0000-0000-0000-000000000095');
select throws_ok($$ select * from public.family_list() $$, '42501', NULL, 'a devotee user cannot list families yet');
select throws_ok($$ select public.devotee_family(pg_temp.v('son')) $$, '42501', NULL,
  'nor read the family part of their own record yet (M11)');
select throws_ok($$ select * from core.devotee_relationship $$, '42501', NULL, 'nor read the tables directly');
select throws_ok($$ select * from core.family $$, '42501', NULL, 'not even the family table');

-- ---------------------------------------------------------------------------
-- 2. Relationships: reverses follow gender
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000093');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('father'), pg_temp.rt('father'), pg_temp.v('son')) $$,
  'editor A records Ramesh as Kiran''s father');
select is(pg_temp.rel(pg_temp.v('son'), pg_temp.v('father')), 'father', 'Kiran''s profile shows his father');
select is(pg_temp.rel(pg_temp.v('father'), pg_temp.v('son')), 'son', 'and Ramesh''s shows his son, added by itself');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('father'), pg_temp.rt('father'), pg_temp.v('dau')) $$,
  'Ramesh is also Priya''s father');
select is(pg_temp.rel(pg_temp.v('father'), pg_temp.v('dau')), 'daughter', 'the reverse for a woman is daughter');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('mother'), pg_temp.rt('wife'), pg_temp.v('father'), '1990-02-10') $$,
  'Kokila is Ramesh''s wife');
select is(pg_temp.rel(pg_temp.v('mother'), pg_temp.v('father')), 'husband', 'and Ramesh her husband');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('son'), pg_temp.rt('son'), pg_temp.v('mother')) $$,
  'a relationship can be entered from either side');
select is(pg_temp.rel(pg_temp.v('son'), pg_temp.v('mother')), 'mother', 'Kiran''s mother');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('mother'), pg_temp.rt('mother'), pg_temp.v('dau')) $$,
  'and Priya''s mother');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('dada'), pg_temp.rt('father'), pg_temp.v('father')) $$,
  'Mohan is Ramesh''s father');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('dadi'), pg_temp.rt('mother'), pg_temp.v('father')) $$,
  'Savita is Ramesh''s mother');

select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('mother'), pg_temp.rt('father'), pg_temp.v('other')) $$,
  '22023', 'this relationship does not match the person''s gender', 'a woman cannot be entered as a father');
select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('son'), pg_temp.rt('brother'), pg_temp.v('son')) $$,
  '22023', 'a person cannot be related to themselves', 'nobody is related to themselves');
select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('son'), pg_temp.rt('brother'), pg_temp.v('father')) $$,
  '23505', 'these two people are already related; end that relationship first', 'two people have one relationship at a time');
select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('other'), pg_temp.rt('wife'), pg_temp.v('father')) $$,
  '23505', 'one of them already has a current husband or wife', 'one current spouse at a time');
select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('son'), pg_temp.rt('son'), pg_temp.v('other'), current_date + 1) $$,
  '22023', 'the date cannot be in the future', 'no future dates');
select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('groom'), pg_temp.rt('brother'), pg_temp.v('son')) $$,
  'P0002', 'devotee not found', 'editor A cannot link someone outside their area');

-- Derived relationships.
select is(pg_temp.rel(pg_temp.v('son'), pg_temp.v('dau')), 'derived:sister', 'Priya is Kiran''s sister through their parents');
select is(pg_temp.rel(pg_temp.v('dau'), pg_temp.v('son')), 'derived:brother', 'and Kiran her brother');
select is(pg_temp.rel(pg_temp.v('son'), pg_temp.v('dada')), 'derived:grandfather', 'Mohan is Kiran''s grandfather');
select is(pg_temp.rel(pg_temp.v('dadi'), pg_temp.v('dau')), 'derived:granddaughter', 'Priya is Savita''s granddaughter');
select is((select r ->> 'via_name' from jsonb_array_elements(public.devotee_family(pg_temp.v('son')) -> 'derived') r
           where r ->> 'code' = 'grandfather'), 'Ramesh Patel', 'a derived relationship says who links them');

-- Ending, and a mistake.
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('other'), pg_temp.rt('sister'), pg_temp.v('son')) $$,
  'Nita entered as Kiran''s sister');
select throws_ok($$ select public.devotee_end_relationship(
    (select (r ->> 'relationship_id')::uuid from jsonb_array_elements(public.devotee_family(pg_temp.v('son')) -> 'relationships') r
     where (r -> 'person' ->> 'id')::uuid = pg_temp.v('other')), 'mistake', '  ') $$,
  '22023', 'give a reason', 'ending needs a reason');
select lives_ok($$ select public.devotee_end_relationship(
    (select (r ->> 'relationship_id')::uuid from jsonb_array_elements(public.devotee_family(pg_temp.v('son')) -> 'relationships') r
     where (r -> 'person' ->> 'id')::uuid = pg_temp.v('other')), 'mistake', 'Not related; wrong person picked') $$,
  'it is ended as entered by mistake');
select is(pg_temp.rel(pg_temp.v('other'), pg_temp.v('son')), null, 'both sides end together');
select is(pg_temp.edges(pg_temp.v('other'), pg_temp.v('son')), 2, 'and both rows are kept');
select is((select h ->> 'end_kind' from jsonb_array_elements(public.devotee_family(pg_temp.v('son')) -> 'history') h
           where (h -> 'person' ->> 'id')::uuid = pg_temp.v('other')), 'mistake', 'the history shows it was a mistake');

reset role;
select throws_ok($$ update core.devotee_relationship set relationship_type_id = pg_temp.rt('brother')
                    where from_devotee_id = pg_temp.v('son') and valid_to is null $$,
  '42501', 'relationship history cannot be changed', 'an entered relationship cannot be rewritten, even directly');
select throws_ok($$ delete from core.devotee_relationship where from_devotee_id = pg_temp.v('son') $$,
  '42501', NULL, 'nor deleted');

-- ---------------------------------------------------------------------------
-- 3. Families
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000093');
select throws_ok($$ select public.family_create('Patel family', null, pg_temp.v('ldn_b')) $$,
  '42501', 'that branch is outside your areas', 'editor A cannot start a family in another branch');
select throws_ok($$ select public.family_create('  ', null, pg_temp.v('amd_b')) $$,
  '22023', 'enter a family name', 'a family needs a name');
insert into t values ('patel', public.family_create('Patel family, Maninagar', 'પટેલ પરિવાર', pg_temp.v('amd_b')));
select ok((select family_code from public.family_list() where id = pg_temp.v('patel')) like 'FAM-%', 'a family gets a code');
select lives_ok($$
  select public.family_add_member(pg_temp.v('patel'), d, 'birth')
  from unnest(array[pg_temp.v('dada'), pg_temp.v('father'), pg_temp.v('son'), pg_temp.v('dau')]) d $$,
  'four members join by birth');
select lives_ok($$
  select public.family_add_member(pg_temp.v('patel'), d, 'marriage', '1990-02-10')
  from unnest(array[pg_temp.v('dadi'), pg_temp.v('mother')]) d $$,
  'two by marriage');
select is((select member_count from public.family_list() where id = pg_temp.v('patel')), 6, 'the Patel family has six members');
select throws_ok($$ select public.family_add_member(pg_temp.v('patel'), pg_temp.v('son'), 'birth') $$,
  '23505', 'this devotee is already in the family', 'nobody joins twice');
select throws_ok($$ select public.family_add_member(pg_temp.v('patel'), pg_temp.v('groom'), 'other') $$,
  'P0002', 'devotee not found', 'editor A cannot add someone outside their area');
select is((pg_temp.member(pg_temp.v('patel'), pg_temp.v('son')) ->> 'is_primary')::boolean, true,
  'a first family becomes the primary one');
select lives_ok($$ select public.family_update(pg_temp.v('patel'), 'Patel family, Maninagar', 'પટેલ પરિવાર',
    pg_temp.v('amd_b'), pg_temp.v('father'), null) $$, 'Ramesh is made the head');
select throws_ok($$ select public.family_update(pg_temp.v('patel'), 'Patel family', null,
    pg_temp.v('amd_b'), pg_temp.v('other'), null) $$,
  '22023', 'the head of the family must be a current member', 'the head must be a member');
select is(pg_temp.member(pg_temp.v('patel'), pg_temp.v('dau')) -> 'relation' ->> 'code', 'daughter',
  'members are shown as related to the head');
select is(pg_temp.member(pg_temp.v('patel'), pg_temp.v('dada'), pg_temp.v('dau')) -> 'relation' ->> 'code', 'grandfather',
  'or to whoever the screen is for, derived where needed');
select is(pg_temp.member(pg_temp.v('patel'), pg_temp.v('dau')) -> 'person' -> 'current_address' ->> 'full_address',
  '12 Shanti Nagar', 'a member''s current address is shown');

select pg_temp.login_as('00000000-0000-0000-0000-000000000094');
select is((select count(*)::int from public.family_list() where id = pg_temp.v('patel')), 0,
  'editor B does not see the Patel family');
select throws_ok($$ select public.family_get(pg_temp.v('patel')) $$, 'P0002', 'family not found', 'nor open it');
insert into t values ('shah', public.family_create('Shah family, Harrow', null, pg_temp.v('ldn_b')));
select lives_ok($$ select public.family_add_member(pg_temp.v('shah'), pg_temp.v('groom'), 'birth') $$, 'Amit joins the Shah family');
select lives_ok($$ select public.family_add_member(pg_temp.v('shah'), pg_temp.v('gdad'), 'birth') $$, 'and his father');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('gdad'), pg_temp.rt('father'), pg_temp.v('groom')) $$,
  'Suresh is Amit''s father');

-- ---------------------------------------------------------------------------
-- 4. Marriage: Priya (Ahmedabad) marries Amit (London)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000093');
select throws_ok($$ select public.devotee_record_marriage(pg_temp.v('dau'), pg_temp.v('groom')) $$,
  'P0002', 'devotee not found', 'editor A cannot record a marriage with someone outside their area');

select pg_temp.login_as('00000000-0000-0000-0000-000000000092');
select throws_ok($$ select public.devotee_record_marriage(pg_temp.v('groom'), pg_temp.v('dau')) $$,
  '22023', 'choose the bride and the groom', 'the bride and groom are checked');
select throws_ok($$ select public.devotee_record_marriage(pg_temp.v('dau'), pg_temp.v('groom'), '2024-11-20', 'bride', 'join') $$,
  '22023', 'choose the family to join', 'joining needs a family');
select lives_ok($$ select public.devotee_record_marriage(pg_temp.v('dau'), pg_temp.v('groom'), '2024-11-20', 'bride', 'join',
    pg_temp.v('shah'), null, null, null, pg_temp.v('ldn_b')) $$,
  'the Restricted Admin records the marriage, Priya joining the Shah family and the London branch');
select is(pg_temp.rel(pg_temp.v('dau'), pg_temp.v('groom')), 'husband', 'Amit is Priya''s husband');
select is(pg_temp.rel(pg_temp.v('groom'), pg_temp.v('dau')), 'wife', 'and Priya his wife');
select is((select r ->> 'valid_from' from jsonb_array_elements(public.devotee_family(pg_temp.v('dau')) -> 'relationships') r
           where r ->> 'code' = 'husband'), '2024-11-20', 'from the marriage date');
select is(pg_temp.rel(pg_temp.v('dau'), pg_temp.v('father')), 'father', 'she is still Ramesh''s daughter');
select is(pg_temp.rel(pg_temp.v('dau'), pg_temp.v('gdad')), 'derived:father_in_law', 'Suresh is her father-in-law');
select is(pg_temp.rel(pg_temp.v('father'), pg_temp.v('groom')), 'derived:son_in_law', 'and Amit is Ramesh''s son-in-law');
select is((select jsonb_agg(m ->> 'family_name' order by m ->> 'family_name')
           from jsonb_array_elements(public.devotee_family(pg_temp.v('dau')) -> 'memberships') m
           where m ->> 'valid_to' is null),
  '["Patel family, Maninagar", "Shah family, Harrow"]'::jsonb, 'she belongs to both families');
select is((select m ->> 'family_name' from jsonb_array_elements(public.devotee_family(pg_temp.v('dau')) -> 'memberships') m
           where (m ->> 'is_primary')::boolean), 'Shah family, Harrow', 'the Shah family is now her primary family');
select is((select m ->> 'membership_type' from jsonb_array_elements(public.devotee_family(pg_temp.v('dau')) -> 'memberships') m
           where m ->> 'family_name' like 'Patel%'), 'birth', 'the Patel family stays as her birth family');
select is((public.devotee_get(pg_temp.v('dau')) -> 'branch' ->> 'branch_id')::uuid, pg_temp.v('ldn_b'),
  'she is now in the London branch');
reset role;
select is((select count(*)::int from core.devotee_branch_assignment where devotee_id = pg_temp.v('dau')), 2,
  'and the Ahmedabad branch is kept as history');
select pg_temp.login_as('00000000-0000-0000-0000-000000000092');
select throws_ok($$ select public.devotee_record_marriage(pg_temp.v('other'), pg_temp.v('groom')) $$,
  '23505', 'one of them already has a current husband or wife', 'a second current marriage is refused');

-- Her new address in London: the old one stays as history.
select lives_ok($$ select public.devotee_address_change(pg_temp.v('dau_home'), jsonb_build_object(
    'house_ownership', 'owned', 'geo_unit_id', pg_temp.v('london'), 'full_address', '4 Station Road, Harrow'),
    'Marriage', '2024-11-20') $$, 'her London address replaces the Ahmedabad one');
select is(pg_temp.member(pg_temp.v('shah'), pg_temp.v('dau')) -> 'person' -> 'current_address' ->> 'full_address',
  '4 Station Road, Harrow', 'the Shah family shows her current address');
select is(pg_temp.member(pg_temp.v('shah'), pg_temp.v('dau')) -> 'person' -> 'previous_address' ->> 'full_address',
  '12 Shanti Nagar', 'and her previous one');

-- Priya has left editor A's area. Editor A still sees her in the Patel
-- family, but without her address, and does not see the Shah family.
select pg_temp.login_as('00000000-0000-0000-0000-000000000093');
select is((pg_temp.member(pg_temp.v('patel'), pg_temp.v('dau')) -> 'person' ->> 'in_scope')::boolean, false,
  'editor A sees Priya in the Patel family as outside their area');
select is(pg_temp.member(pg_temp.v('patel'), pg_temp.v('dau')) -> 'person' -> 'current_address', null,
  'with no address');
select is(pg_temp.member(pg_temp.v('patel'), pg_temp.v('dau')) -> 'person' ->> 'branch_name', 'London Branch 9',
  'but with her current branch');
select is((select count(*)::int from public.family_list() where id = pg_temp.v('shah')), 0,
  'the Shah family stays outside editor A''s area');

-- Editor B sees Priya's family history now that she is in London.
select pg_temp.login_as('00000000-0000-0000-0000-000000000094');
select is((select count(*)::int from public.family_list() where id = pg_temp.v('patel')), 1,
  'editor B now sees the Patel family through Priya');
select is((pg_temp.member(pg_temp.v('patel'), pg_temp.v('father')) -> 'person' ->> 'in_scope')::boolean, false,
  'its Ahmedabad members are shown as outside their area');

-- ---------------------------------------------------------------------------
-- 5. Leaving a family, primary family, deceased members
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000091');
select lives_ok($$ select public.devotee_mark_deceased(pg_temp.v('dada'), '2025-03-01', false, null, null) $$,
  'Mohan passes away');
select pg_temp.login_as('00000000-0000-0000-0000-000000000093');
select is(pg_temp.member(pg_temp.v('patel'), pg_temp.v('dada')) -> 'person' ->> 'life_status', 'deceased',
  'he stays in the family, shown as deceased');
select is(pg_temp.rel(pg_temp.v('son'), pg_temp.v('dada')), 'derived:grandfather', 'and still Kiran''s grandfather');
select throws_ok($$ select public.family_end_membership(
    (pg_temp.member(pg_temp.v('patel'), pg_temp.v('father')) ->> 'membership_id')::uuid, '') $$,
  '22023', 'give a reason', 'leaving a family needs a reason');
select lives_ok($$ select public.family_end_membership(
    (pg_temp.member(pg_temp.v('patel'), pg_temp.v('father')) ->> 'membership_id')::uuid, 'Moved to his own house') $$,
  'Ramesh leaves the family');
select is((public.family_get(pg_temp.v('patel')) ->> 'head_devotee_id'), null, 'a head who leaves is no longer the head');
select is((select jsonb_array_length(public.family_get(pg_temp.v('patel')) -> 'history')), 1, 'and he is kept in its history');
select is(pg_temp.rel(pg_temp.v('son'), pg_temp.v('father')), 'father', 'his relationships are untouched');

insert into t values ('kiran_home2', public.family_create('Kiran Patel household', null, pg_temp.v('amd_b')));
select lives_ok($$ select public.family_add_member(pg_temp.v('kiran_home2'), pg_temp.v('son'), 'other', null, 'New flat', false) $$,
  'Kiran joins a second family without moving his primary one');
select lives_ok($$ select public.family_set_primary((pg_temp.member(pg_temp.v('kiran_home2'), pg_temp.v('son')) ->> 'membership_id')::uuid) $$,
  'then makes it his primary family');
select is((select count(*)::int from jsonb_array_elements(public.devotee_family(pg_temp.v('son')) -> 'memberships') m
           where (m ->> 'is_primary')::boolean), 1, 'one primary family at a time');

reset role;
select throws_ok($$ update core.family_membership set membership_type = 'other' where devotee_id = pg_temp.v('son') $$,
  '42501', 'family history cannot be changed', 'a membership cannot be rewritten');
select throws_ok($$ delete from core.family where id = pg_temp.v('patel') $$, '42501', NULL, 'families are never deleted');
select throws_ok($$ delete from core.family_membership where devotee_id = pg_temp.v('dau') $$, '42501', NULL,
  'nor memberships');
select ok((select count(*) > 0 from audit.audit_log where table_name = 'core.devotee_relationship'),
  'relationship changes are in the audit log');

-- ---------------------------------------------------------------------------
-- 6. Relationship types
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000093');
select is((select count(*)::int from public.relationship_type_list()), 16, 'editors see the relationship types');
select throws_ok($$ select public.admin_relationship_type_create('Uncle') $$, '42501', NULL, 'but cannot add one');

select pg_temp.login_as('00000000-0000-0000-0000-000000000091');
insert into t values ('cousin', public.admin_relationship_type_create('Cousin', 'પિતરાઈ'));
select throws_ok($$ select public.devotee_add_relationship(pg_temp.v('other'), pg_temp.v('cousin'), pg_temp.v('son')) $$,
  '22023', 'this relationship has no reverse for a man; ask an admin to set one', 'a new type needs its reverse first');
select lives_ok($$ select public.admin_relationship_type_update(pg_temp.v('cousin'), 'Cousin', 'પિતરાઈ', null,
    pg_temp.v('cousin'), pg_temp.v('cousin'), true) $$, 'cousin is its own reverse');
select lives_ok($$ select public.devotee_add_relationship(pg_temp.v('other'), pg_temp.v('cousin'), pg_temp.v('son')) $$,
  'Nita is Kiran''s cousin');
select is(pg_temp.rel(pg_temp.v('other'), pg_temp.v('son')), (select code from public.relationship_type_list() where id = pg_temp.v('cousin')),
  'and he hers');
select throws_ok($$ select public.admin_relationship_type_update(pg_temp.rt('father'), 'Father', 'પિતા', null,
    pg_temp.rt('son'), pg_temp.rt('daughter'), true) $$,
  '42501', 'only the names of a built-in relationship can change', 'built-in relationships keep their rules');
select lives_ok($$ select public.admin_relationship_type_update(pg_temp.rt('father'), 'Father', 'બાપુજી', 'male',
    pg_temp.rt('son'), pg_temp.rt('daughter'), true) $$, 'but their names can change');
select throws_ok($$ select public.admin_relationship_type_create('father') $$, '23505',
  'a relationship with this name already exists', 'names are unique');
select throws_ok($$ select public.admin_relationship_type_create('Aunt', null, 'female', pg_temp.rt('mother')) $$, '22023',
  'the reverse for a man must be a relationship a man can have', 'a reverse must fit the gender');

select * from finish();
rollback;
