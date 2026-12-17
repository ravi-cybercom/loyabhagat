-- pgTAP tests for M7: life status, association status and admin notes.
-- Acceptance: mark a devotee who has a login as deceased; the login is
-- blocked and the profile and family stay intact.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(66);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000071', 'admin7@test.local',   '{}'),
  ('00000000-0000-0000-0000-000000000072', 'radmin7@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000073', 'editor7@test.local',  '{}'),
  ('00000000-0000-0000-0000-000000000074', 'editor7b@test.local', '{}'),
  ('00000000-0000-0000-0000-000000000075', 'self7@test.local',    '{}'),
  ('00000000-0000-0000-0000-000000000076', 'self7b@test.local',   '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-000000000071', 'admin'),
             ('00000000-0000-0000-0000-000000000072', 'restricted_admin'),
             ('00000000-0000-0000-0000-000000000073', 'editor'),
             ('00000000-0000-0000-0000-000000000074', 'editor'),
             ('00000000-0000-0000-0000-000000000075', 'devotee'),
             ('00000000-0000-0000-0000-000000000076', 'devotee')) v(uid, code)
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

-- Setup by the admin. Editor A (73) is a plain editor; editor B (74) has been
-- given the association status and admin note extras. Both work in AMD7.
select pg_temp.login_as('00000000-0000-0000-0000-000000000071');
insert into t values ('amd_b', public.admin_branch_create('AMD7', 'Ahmedabad Branch 7'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000073', '{}', array[pg_temp.v('amd_b')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-000000000074', '{}', array[pg_temp.v('amd_b')]);
select public.admin_set_user_permissions('00000000-0000-0000-0000-000000000074',
  array['devotee.association_status.update', 'admin_note.read', 'admin_note.write']);
insert into t values ('kanu', public.devotee_create(jsonb_build_object(
  'first_name', 'Kanu', 'surname', 'Shah', 'gender', 'male', 'date_of_birth', '1950-03-01',
  'branch_id', pg_temp.v('amd_b'),
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '9898012345', 'is_primary', true)))));
insert into t values ('mira', public.devotee_create(jsonb_build_object(
  'first_name', 'Mira', 'surname', 'Shah', 'gender', 'female', 'branch_id', pg_temp.v('amd_b'))));
insert into t values ('hari', public.devotee_create(jsonb_build_object(
  'first_name', 'Hari', 'surname', 'Desai', 'gender', 'male', 'branch_id', pg_temp.v('amd_b'))));
reset role;
update core.app_user set devotee_id = pg_temp.v('kanu') where id = '00000000-0000-0000-0000-000000000075';
update core.app_user set devotee_id = pg_temp.v('mira') where id = '00000000-0000-0000-0000-000000000076';
update core.app_user set devotee_id = pg_temp.v('hari') where id = '00000000-0000-0000-0000-000000000071';

-- ---------------------------------------------------------------------------
-- 1. Permissions and starting values
-- ---------------------------------------------------------------------------
select ok(exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
                  where r.code = 'admin' and rp.permission_code = 'devotee.life_status.restore'),
  'Admin may restore a devotee to alive');
select ok(not exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
                      where r.code <> 'admin' and rp.permission_code = 'devotee.life_status.restore'),
  'no other role may restore to alive');
select ok(not exists (select 1 from core.role_permission rp join core.role r on r.id = rp.role_id
                      where r.code in ('editor', 'devotee')
                        and rp.permission_code in ('devotee.life_status.update', 'devotee.association_status.read',
                                                   'devotee.association_status.update', 'admin_note.read')),
  'editors and devotees get no lifecycle permissions by default');
select is((select life_status from core.devotee where id = pg_temp.v('kanu')), 'alive', 'BR-20: new devotees are alive');
select is((select association_status from core.devotee_admin_profile where devotee_id = pg_temp.v('kanu')), 'active',
  'a new approved devotee starts with association status active');
select is((select count(*)::int from core.devotee_association_status_history where devotee_id = pg_temp.v('kanu')), 1,
  'the starting status is in the history');

-- ---------------------------------------------------------------------------
-- 2. Marking deceased (BR-21, BR-22)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000073');
select throws_ok($$ select public.devotee_mark_deceased(pg_temp.v('kanu'), date '2026-12-01') $$,
  '42501', NULL, 'an editor cannot mark a devotee deceased');
select is((public.devotee_life_status(pg_temp.v('kanu')) ->> 'can_mark_deceased')::boolean, false,
  'and the profile does not offer it to them');

select pg_temp.login_as('00000000-0000-0000-0000-000000000072');
select is((public.devotee_life_status(pg_temp.v('kanu')) ->> 'can_mark_deceased')::boolean, true,
  'the profile offers it to the Restricted Admin');
select throws_ok($$ select public.devotee_mark_deceased(pg_temp.v('kanu'), null) $$,
  '22023', 'enter the date of death (an approximate date is fine)', 'BR-21: the date of death is required');
select throws_ok($$ select public.devotee_mark_deceased(pg_temp.v('kanu'), current_date + 1) $$,
  '22023', 'the date of death cannot be in the future', 'a future date is refused');
select throws_ok($$ select public.devotee_mark_deceased(pg_temp.v('kanu'), date '1949-01-01') $$,
  '22023', 'the date of death is before the date of birth', 'a date before birth is refused');
select is(public.devotee_mark_deceased(pg_temp.v('kanu'), date '2026-11-01', true, 'Ahmedabad', 'Peacefully'),
  '00000000-0000-0000-0000-000000000075'::uuid,
  'the Restricted Admin marks Kanu deceased and gets his login back to block');
select throws_ok($$ select public.devotee_mark_deceased(pg_temp.v('kanu'), date '2026-11-01') $$,
  '22023', 'this devotee is already marked deceased', 'marking twice is refused');
select is(public.devotee_life_status(pg_temp.v('kanu')) #>> '{death,date_of_death}', '2026-11-01',
  'the date of death is shown');
select is((public.devotee_life_status(pg_temp.v('kanu')) #>> '{death,is_approximate}')::boolean, true,
  'and marked approximate');
select is(public.devotee_life_status(pg_temp.v('kanu')) #>> '{death,location}', 'Ahmedabad', 'with the place');
select is(public.devotee_mark_deceased(pg_temp.v('mira'), date '2026-12-10'), '00000000-0000-0000-0000-000000000076'::uuid,
  'Mira is marked deceased too (her login will be checked below)');

reset role;
select is((select life_status from core.devotee where id = pg_temp.v('kanu')), 'deceased', 'Kanu is deceased');
select is((select is_active from core.app_user where id = '00000000-0000-0000-0000-000000000075'), false,
  'BR-22: his login is switched off');
select is((select deactivation_reason from core.app_user where id = '00000000-0000-0000-0000-000000000075'),
  'Marked deceased', 'with the reason');
select is((select count(*)::int from core.devotee where id = pg_temp.v('kanu') and record_status = 'active'), 1,
  'the record itself is still there and active');
select is((select count(*)::int from core.devotee_contact where devotee_id = pg_temp.v('kanu')), 1,
  'his contacts are untouched');
select is((select count(*)::int from core.devotee_branch_assignment
           where devotee_id = pg_temp.v('kanu') and valid_to is null), 1, 'his branch is untouched');
select is((select association_status from core.devotee_admin_profile where devotee_id = pg_temp.v('kanu')), 'active',
  'BR-15: marking deceased does not change the association status on its own');

-- The deceased devotee's login can no longer do anything.
select pg_temp.login_as('00000000-0000-0000-0000-000000000075');
select is(core.is_active_user(), false, 'Kanu''s login is no longer an active user');
select is(core.has_permission('self.read'), false, 'and holds no permissions');
select throws_ok($$ select public.devotee_get(pg_temp.v('kanu')) $$, '42501', NULL,
  'and cannot read even his own record');

-- BR-23: left out of lists by default.
select pg_temp.login_as('00000000-0000-0000-0000-000000000073');
select is((select count(*)::int from public.devotee_search('Kanu')), 0, 'BR-23: deceased devotees are left out of search');
select is((select count(*)::int from public.devotee_search('Kanu', null, true)), 1, 'unless the deceased filter is on');
select is((select life_status from public.devotee_search('Kanu', null, true)), 'deceased', 'and they are labelled');

select pg_temp.login_as('00000000-0000-0000-0000-000000000071');
select throws_ok($$ select public.admin_set_user_active('00000000-0000-0000-0000-000000000075', true) $$,
  '22023', 'this login belongs to a devotee marked deceased', 'the login cannot be switched back on while deceased');

-- ---------------------------------------------------------------------------
-- 3. Restoring to alive
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000072');
select is((public.devotee_life_status(pg_temp.v('mira')) ->> 'can_restore')::boolean, false,
  'restoring is not offered to the Restricted Admin');
select throws_ok($$ select public.devotee_restore_alive(pg_temp.v('mira'), 'Mistake') $$, '42501', NULL,
  'and the Restricted Admin cannot restore');

select pg_temp.login_as('00000000-0000-0000-0000-000000000071');
select throws_ok($$ select public.devotee_restore_alive(pg_temp.v('mira'), ' ') $$, '22023', 'give a reason',
  'restoring needs a reason');
select lives_ok($$ select public.devotee_restore_alive(pg_temp.v('mira'), 'Marked by mistake') $$,
  'the Admin restores Mira');
select throws_ok($$ select public.devotee_restore_alive(pg_temp.v('mira'), 'Again') $$, '22023',
  'this devotee is not marked deceased', 'only a deceased devotee can be restored');
select is(jsonb_array_length(public.devotee_life_status(pg_temp.v('mira')) -> 'history'), 2,
  'both changes are kept in the history');
select is(public.devotee_life_status(pg_temp.v('mira')) #>> '{history,0,reason}', 'Marked by mistake',
  'with the reason for restoring');
reset role;
select is((select is_active from core.app_user where id = '00000000-0000-0000-0000-000000000076'), false,
  'restoring leaves the login off until an admin turns it on');
select pg_temp.login_as('00000000-0000-0000-0000-000000000071');
select lives_ok($$ select public.admin_set_user_active('00000000-0000-0000-0000-000000000076', true) $$,
  'once alive, the admin can turn the login back on');

-- ---------------------------------------------------------------------------
-- 4. Association status (BR-30, BR-32)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000073');
select is(public.devotee_admin_section(pg_temp.v('mira')) -> 'association', 'null'::jsonb,
  'a plain editor does not see the association status');
select throws_ok($$ select public.devotee_set_association_status(pg_temp.v('mira'), 'inactive', 'Moved') $$,
  '42501', NULL, 'and cannot change it');

select pg_temp.login_as('00000000-0000-0000-0000-000000000074');
select throws_ok($$ select public.devotee_set_association_status(pg_temp.v('mira'), 'inactive', '') $$,
  '22023', 'give a reason for the change', 'BR-30: a reason is required');
select throws_ok($$ select public.devotee_set_association_status(pg_temp.v('mira'), 'active', 'Same') $$,
  '22023', 'the status is already active', 'setting the same status is refused');
select throws_ok($$ select public.devotee_set_association_status(pg_temp.v('mira'), 'gone', 'x') $$,
  '22023', 'unknown association status', 'unknown values are refused');
select lives_ok($$ select public.devotee_set_association_status(pg_temp.v('mira'), 'inactive', 'Not attending', 'Family moved') $$,
  'an editor given the permission changes it');
select is(public.devotee_admin_section(pg_temp.v('mira')) #>> '{association,status}', 'inactive', 'the new status shows');

select pg_temp.login_as('00000000-0000-0000-0000-000000000072');
select is(public.devotee_admin_section(pg_temp.v('mira')) #>> '{association,history,0,previous_status}', 'active',
  'BR-32: history keeps the previous status');
select is(public.devotee_admin_section(pg_temp.v('mira')) #>> '{association,history,0,reason}', 'Not attending',
  'and the reason');
select is(public.devotee_admin_section(pg_temp.v('mira')) #>> '{association,history,0,changed_by}', 'editor7b',
  'and who changed it');

-- ---------------------------------------------------------------------------
-- 5. Nobody sees or changes their own admin data (BR-31)
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000076');
select throws_ok($$ select public.devotee_admin_section(pg_temp.v('mira')) $$, '42501', NULL,
  'BR-31: a devotee cannot read their own admin section');
select throws_ok($$ select * from core.devotee_admin_profile $$, '42501', NULL,
  'nor the admin profile table directly');
select throws_ok($$ select * from core.admin_note $$, '42501', NULL, 'nor the notes table');

select pg_temp.login_as('00000000-0000-0000-0000-000000000071');
select is(public.devotee_admin_section(pg_temp.v('hari')) -> 'association', 'null'::jsonb,
  'even an Admin does not see the association status on their own record');
select throws_ok($$ select public.devotee_set_association_status(pg_temp.v('hari'), 'inactive', 'x') $$,
  '42501', 'you cannot change this on your own record', 'or change it');
select throws_ok($$ select public.devotee_mark_deceased(pg_temp.v('hari'), current_date) $$,
  '42501', 'you cannot change this on your own record', 'or mark themselves deceased');

-- ---------------------------------------------------------------------------
-- 6. Admin notes
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-000000000074');
insert into t values ('n_editor', public.admin_note_add(pg_temp.v('mira'), 'family', 'Lives with her son now', 'admin_and_editor'));
select throws_ok($$ select public.admin_note_add(pg_temp.v('mira'), 'general', 'Secret', 'admin_only') $$,
  '42501', 'only admins can write admin-only notes', 'an editor cannot write admin-only notes');

select pg_temp.login_as('00000000-0000-0000-0000-000000000071');
insert into t values ('n_admin', public.admin_note_add(pg_temp.v('mira'), 'verification', 'Checked papers', 'admin_only'));

select pg_temp.login_as('00000000-0000-0000-0000-000000000074');
select is(jsonb_array_length(public.devotee_admin_section(pg_temp.v('mira')) -> 'notes'), 1,
  'the editor sees only the note shared with editors');
select throws_ok($$ select public.admin_note_remove(pg_temp.v('n_admin'), 'x') $$, 'P0002', 'note not found',
  'and cannot remove the admin-only note');
select lives_ok($$ select public.admin_note_remove(pg_temp.v('n_editor'), 'Out of date') $$,
  'the writer removes their own note');

select pg_temp.login_as('00000000-0000-0000-0000-000000000073');
select is(public.devotee_admin_section(pg_temp.v('mira')) -> 'notes', 'null'::jsonb,
  'a plain editor sees no notes');

select pg_temp.login_as('00000000-0000-0000-0000-000000000072');
select is(jsonb_array_length(public.devotee_admin_section(pg_temp.v('mira')) -> 'notes'), 1,
  'the Restricted Admin sees the remaining admin-only note');

-- ---------------------------------------------------------------------------
-- 7. Nothing is deleted or rewritten
-- ---------------------------------------------------------------------------
reset role;
select is((select count(*)::int from core.admin_note where devotee_id = pg_temp.v('mira')), 2,
  'the removed note is still stored');
select throws_ok($$ delete from core.devotee_life_status_history where devotee_id = pg_temp.v('mira') $$,
  NULL, NULL, 'life status history cannot be deleted');
select throws_ok($$ update core.devotee_association_status_history set reason = 'changed' where devotee_id = pg_temp.v('mira') $$,
  '42501', NULL, 'association history cannot be rewritten');

select * from finish();
rollback;
