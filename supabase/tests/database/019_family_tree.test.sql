-- pgTAP tests for the family tree.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select no_plan();

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000191', 'admin19@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000192', 'editor19@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000193', 'nofam19@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000194', 'self19@test.local',   '{}'),
  ('00000000-0000-0000-0000-000000000195', 'nolink19@test.local', '{}');

insert into core.role (code, name) values ('reader19', 'Reads devotees only');
insert into core.role_permission (role_id, permission_code)
select id, 'devotee.read' from core.role where code = 'reader19';

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-000000000191', 'admin'),
             ('00000000-0000-0000-0000-000000000192', 'editor'),
             ('00000000-0000-0000-0000-000000000193', 'reader19'),
             ('00000000-0000-0000-0000-000000000194', 'devotee'),
             ('00000000-0000-0000-0000-000000000195', 'devotee')) v(uid, code)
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
create function pg_temp.add(p_first text, p_gender text, p_branch text default 'amd') returns void language sql as $$
  insert into t select p_first, public.devotee_create(jsonb_build_object(
    'first_name', p_first, 'surname', 'Test19', 'gender', p_gender, 'branch_id', pg_temp.v(p_branch))) $$;
create function pg_temp.rt(p_code text) returns uuid language sql security definer as $$
  select id from core.relationship_type where code = p_code $$;
create function pg_temp.link(p_a text, p_code text, p_b text) returns void language sql as $$
  select public.devotee_add_relationship(pg_temp.v(p_a), pg_temp.rt(p_code), pg_temp.v(p_b)) $$;
create function pg_temp.names(p jsonb) returns text language sql as $$
  select string_agg(split_part(x ->> 'full_name', ' ', 1), ',' order by x ->> 'full_name')
  from jsonb_array_elements(p -> 'people') x $$;
create function pg_temp.who(p jsonb, p_first text) returns jsonb language sql as $$
  select x from jsonb_array_elements(p -> 'people') x where split_part(x ->> 'full_name', ' ', 1) = p_first $$;
create function pg_temp.has_link(p jsonb, p_a text, p_code text, p_b text) returns boolean language sql as $$
  select exists (select 1 from jsonb_array_elements(p -> 'links') x
    where x ->> 'from' = pg_temp.v(p_a)::text and x ->> 'to' = pg_temp.v(p_b)::text and x ->> 'type' = p_code) $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.login_as('00000000-0000-0000-0000-000000000191');
insert into t values ('amd', public.admin_branch_create('AMD19', 'Ahmedabad 19'));
insert into t values ('srt', public.admin_branch_create('SRT19', 'Surat 19'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000192', '{}', array[pg_temp.v('amd')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000193', '{}', array[pg_temp.v('amd')]);

-- Gf > Father, Uncle; Father + Mother > Me; Uncle > Cousin > Coskid > Far.
-- Wife is in the other branch. Alone has nobody.
select pg_temp.add('Gf', 'male'), pg_temp.add('Father', 'male'), pg_temp.add('Mother', 'female'),
       pg_temp.add('Me', 'male'), pg_temp.add('Uncle', 'male'), pg_temp.add('Cousin', 'male'),
       pg_temp.add('Coskid', 'male'), pg_temp.add('Wife', 'female', 'srt'), pg_temp.add('Exwife', 'female'),
       pg_temp.add('Alone', 'female');
select pg_temp.link('Gf', 'father', 'Father'), pg_temp.link('Gf', 'father', 'Uncle'),
       pg_temp.link('Father', 'father', 'Me'), pg_temp.link('Mother', 'mother', 'Me'),
       pg_temp.link('Father', 'husband', 'Mother'), pg_temp.link('Uncle', 'father', 'Cousin'),
       pg_temp.link('Cousin', 'father', 'Coskid'), pg_temp.link('Exwife', 'wife', 'Me');
select public.devotee_end_relationship(
  (select (x ->> 'relationship_id')::uuid from jsonb_array_elements(
     public.devotee_family(pg_temp.v('Me')) -> 'relationships') x where x ->> 'code' = 'wife'),
  'ended', 'Divorce', current_date);
select pg_temp.link('Wife', 'wife', 'Me');

-- ---------------------------------------------------------------------------
-- 1. Staff
-- ---------------------------------------------------------------------------
create temp table tree as select public.family_tree(pg_temp.v('Me')) j;
grant select on tree to authenticated;
select is(pg_temp.names(j), 'Coskid,Cousin,Father,Gf,Me,Mother,Uncle,Wife',
  'everyone connected is in the tree, a former wife is not') from tree;
select is(j ->> 'root_id', pg_temp.v('Me')::text, 'the tree starts at the devotee') from tree;
select is(j #>> '{people,0,id}', pg_temp.v('Me')::text, 'who comes first') from tree;
select ok(pg_temp.has_link(j, 'Gf', 'father', 'Uncle') and pg_temp.has_link(j, 'Uncle', 'son', 'Gf'),
  'links between relatives come in both directions') from tree;
select is(pg_temp.who(j, 'Me') -> 'missing', '["date_of_birth", "mobile", "address"]'::jsonb,
  'details not filled in are named') from tree;
select is(pg_temp.who(j, 'Father') -> 'missing', '["date_of_birth", "mobile", "address", "mother"]'::jsonb,
  'and a parent not recorded') from tree;
select ok((j ->> 'can_manage')::boolean, 'an admin may change relatives') from tree;
select is(pg_temp.names(public.family_tree(pg_temp.v('Alone'))), 'Alone', 'a devotee without relatives is alone');
select is(public.family_tree(pg_temp.v('Alone')) -> 'links', '[]'::jsonb, 'with no links');

select public.devotee_update(pg_temp.v('Gf'), '{"date_of_birth": "1940-01-01"}'::jsonb);
select is(pg_temp.who(public.family_tree(pg_temp.v('Me')), 'Gf') -> 'missing',
  '["mobile", "address", "father", "mother"]'::jsonb, 'a detail filled in is no longer missing');

reset role;
select is(jsonb_array_length(core.family_tree_build(pg_temp.v('Me'), false, 50, 4) -> 'people'), 4,
  'a very large family is cut, nearest first');
select is(pg_temp.who(core.family_tree_build(pg_temp.v('Me'), false, 1), 'Father') -> 'has_more', 'true'::jsonb,
  'someone with relatives beyond the edge is marked');
select is(pg_temp.who((select j from tree), 'Father') -> 'has_more', 'false'::jsonb, 'and nobody in a full tree');

select pg_temp.login_as('00000000-0000-0000-0000-000000000192');
select is(pg_temp.who(public.family_tree(pg_temp.v('Me')), 'Wife') - 'id' - 'devotee_code' - 'full_name_gu' - 'branch_name_gu',
  '{"full_name": "Wife Test19", "gender": "female", "life_status": "alive", "record_status": "active",
    "branch_name": "Surat 19", "in_scope": false, "has_more": false}'::jsonb,
  'someone outside the editor''s areas has no age and no missing details');
select throws_ok($$ select public.family_tree(pg_temp.v('Wife')) $$, 'P0002', NULL,
  'a tree cannot be opened from someone outside the areas');
select pg_temp.login_as('00000000-0000-0000-0000-000000000193');
select throws_ok($$ select public.family_tree(pg_temp.v('Me')) $$, '42501', NULL, 'family.read is needed');

-- ---------------------------------------------------------------------------
-- 2. A devotee's own login
-- ---------------------------------------------------------------------------
reset role;
update core.app_user set devotee_id = pg_temp.v('Me') where id = '00000000-0000-0000-0000-000000000194';
select pg_temp.login_as('00000000-0000-0000-0000-000000000194');
select is(pg_temp.names(public.my_family_tree()), 'Cousin,Father,Gf,Me,Mother,Uncle,Wife',
  'a devotee sees four steps: a cousin, not the cousin''s son');
select is(pg_temp.who(public.my_family_tree(), 'Cousin') -> 'has_more', 'true'::jsonb, 'and that there is more');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.who(public.my_family_tree(), 'Gf')) k),
  'age,branch_name,branch_name_gu,full_name,full_name_gu,gender,has_more,id,in_scope,life_status,missing,record_status',
  'relatives carry no phone, address, code or birth date');
select ok(not (public.my_family_tree() ->> 'can_manage')::boolean, 'and nothing can be changed');
select throws_ok($$ select public.family_tree(pg_temp.v('Me')) $$, '42501', NULL, 'the staff tree is closed to them');

reset role;
update core.devotee_relationship set verification_status = 'claimed'
where from_devotee_id in (pg_temp.v('Gf'), pg_temp.v('Uncle')) and to_devotee_id in (pg_temp.v('Gf'), pg_temp.v('Uncle'));
select pg_temp.login_as('00000000-0000-0000-0000-000000000194');
select is(pg_temp.names(public.my_family_tree()), 'Father,Gf,Me,Mother,Wife', 'unchecked relationships are not followed');
select pg_temp.login_as('00000000-0000-0000-0000-000000000195');
select throws_ok($$ select public.my_family_tree() $$, '42501', NULL, 'a login without a record has no tree');
select throws_ok($$ select core.family_tree_build(null, false, 1) $$, '42501', NULL, 'the helper is not callable');

select * from finish();
rollback;
