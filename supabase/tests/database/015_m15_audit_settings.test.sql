-- pgTAP tests for M15: the activity log, a devotee's change history and app
-- settings. Each viewer sees only what their permissions allow elsewhere:
-- no female photo entries for the Restricted Admin, no map points without
-- the coordinate permission, nothing outside an editor's areas.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(50);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000015a1', 'admin15@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000015a2', 'radmin15@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000015a3', 'editor15@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000015a6', 'self15@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000015a1', 'admin'),
             ('00000000-0000-0000-0000-0000000015a2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000015a3', 'editor')) v(uid, code)
join core.role r on r.code = v.code;
update core.app_user set display_name = 'Admin Fifteen' where id = '00000000-0000-0000-0000-0000000015a1';
-- The editor may read history (granted per user) but has no coordinates.
insert into core.user_permission (user_id, permission_code) values
  ('00000000-0000-0000-0000-0000000015a3', 'devotee.history.read');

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
grant execute on function pg_temp.geo(text) to authenticated;
create function pg_temp.rt(p_code text) returns uuid language sql security definer as $$
  select id from core.relationship_type where code = p_code $$;
grant execute on function pg_temp.rt(text) to authenticated;
-- Entries of a history or log page as text, for matching.
create function pg_temp.tables_of(p jsonb) returns text[] language sql as $$
  select coalesce(array_agg(e ->> 'table_name'), '{}') from jsonb_array_elements(p -> 'entries') e $$;
grant execute on function pg_temp.tables_of(jsonb) to authenticated;

-- Setup by the admin: branch AMD15 covers Ahmedabad, SRT15 covers Surat.
-- The editor works in AMD15 and Ahmedabad.
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a1');
insert into t values ('amd', public.admin_branch_create('AMD15', 'Ahmedabad Branch 15'));
insert into t values ('srt', public.admin_branch_create('SRT15', 'Surat Branch 15'));
select public.admin_branch_add_coverage(pg_temp.v('amd'), pg_temp.geo('Ahmedabad'), '2000-01-01');
select public.admin_branch_add_coverage(pg_temp.v('srt'), pg_temp.geo('Surat'), '2000-01-01');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000015a3', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);

insert into t values ('ravi', public.devotee_create(jsonb_build_object(
  'first_name', 'Ravi', 'surname', 'Patel15', 'gender', 'male', 'branch_id', pg_temp.v('amd'))));
insert into t values ('sita', public.devotee_create(jsonb_build_object(
  'first_name', 'Sita', 'surname', 'Patel15', 'gender', 'female', 'branch_id', pg_temp.v('amd'))));
insert into t values ('mohan', public.devotee_create(jsonb_build_object(
  'first_name', 'Mohan', 'surname', 'Shah15', 'gender', 'male', 'branch_id', pg_temp.v('srt'))));
select public.devotee_update(pg_temp.v('ravi'), jsonb_build_object('occupation', 'Teacher'));
select public.devotee_add_relationship(pg_temp.v('sita'), pg_temp.rt('wife'), pg_temp.v('ravi'));

-- Entries that would leak if shown to the wrong person, written as the
-- database writes them.
reset role;
insert into audit.audit_log (actor_id, action, table_name, record_id, devotee_id, diff) values
  ('00000000-0000-0000-0000-0000000015a1', 'insert', 'core.devotee_photo', 'p-sita', (select v from t where k = 'sita'),
   '{"new": {"storage_path": "x/sita.jpg", "thumb_path": "x/sita_thumb.jpg", "is_current": true}}'),
  ('00000000-0000-0000-0000-0000000015a1', 'insert', 'core.devotee_photo', 'p-ravi', (select v from t where k = 'ravi'),
   '{"new": {"storage_path": "x/ravi.jpg", "thumb_path": "x/ravi_thumb.jpg", "is_current": true}}'),
  ('00000000-0000-0000-0000-0000000015a1', 'insert', 'core.devotee_address', 'a-ravi', (select v from t where k = 'ravi'),
   '{"new": {"full_address": "12 Temple Road", "location": "0101000020E6100000", "location_source": "map_pin"}}'),
  ('00000000-0000-0000-0000-0000000015a1', 'insert', 'core.admin_note', 'n-ravi', (select v from t where k = 'ravi'),
   '{"new": {"body": "private note"}}');

-- ---------------------------------------------------------------------------
-- Who may read
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a2');
select throws_ok($$ select public.audit_list() $$, '42501', null,
  'the Restricted Admin cannot open the activity log');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a3');
select throws_ok($$ select public.audit_list() $$, '42501', null, 'an editor cannot open the activity log');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a6');
select throws_ok($$ select public.devotee_history(pg_temp.v('ravi')) $$, '42501', null,
  'a devotee cannot read history');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a3');
select throws_ok($$ select public.devotee_history(pg_temp.v('mohan')) $$, 'P0002', 'devotee not found',
  'an editor cannot read the history of someone outside their area');
select throws_ok($$ select public.devotee_history('00000000-0000-0000-0000-000000000000') $$, 'P0002', null,
  'an unknown devotee is not found');

-- ---------------------------------------------------------------------------
-- The admin's history of Ravi: record, update, relationship, photo,
-- address with its map point, admin note
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a1');
create temp table h (who text primary key, page jsonb);
grant all on h to authenticated;
insert into h values ('admin', public.devotee_history(pg_temp.v('ravi')));
select ok('core.devotee' = any (pg_temp.tables_of((select page from h where who = 'admin'))),
  'the record itself is in its history');
select ok('core.devotee_relationship' = any (pg_temp.tables_of((select page from h where who = 'admin'))),
  'a family link made from the other side is in the history');
select ok('core.admin_note' = any (pg_temp.tables_of((select page from h where who = 'admin'))),
  'the admin sees admin note entries');
select is((select count(*)::int from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e -> 'diff' ? 'occupation'), 1, 'the occupation change is listed with old and new');
select is((select e -> 'diff' -> 'occupation' ->> 'new' from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e -> 'diff' ? 'occupation'), 'Teacher', 'the new value is shown');
select is((select e ->> 'actor_name' from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e -> 'diff' ? 'occupation'), 'Admin Fifteen', 'the entry names who made the change');
select is((select e -> 'diff' -> 'new' ->> 'location' from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e ->> 'table_name' = 'core.devotee_address'), '0101000020E6100000',
  'the admin sees the map point');
select is((select count(*)::int from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e::text like '%storage_path%' or e::text like '%thumb_path%'), 0,
  'photo storage paths are never returned');
select is((select e -> 'diff' -> 'new' ->> 'is_current' from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e ->> 'table_name' = 'core.devotee_photo'), 'true', 'the rest of a photo entry is shown');
select is((select count(*)::int from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e
           where e ->> 'devotee_id' is distinct from pg_temp.v('ravi')::text
             and e ->> 'table_name' <> 'core.devotee_relationship'), 0,
  'nothing about other devotees is mixed in');

-- Newest first, and pages do not overlap.
select ok((select bool_and(a.id > b.id) from (
            select (e ->> 'id')::bigint id, row_number() over () n
            from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e) a
          join (select (e ->> 'id')::bigint id, row_number() over () n
                from jsonb_array_elements((select page from h where who = 'admin') -> 'entries') e) b on b.n = a.n + 1),
  'newest first');
insert into h values ('p1', public.devotee_history(pg_temp.v('ravi'), null, 2));
select is(jsonb_array_length((select page from h where who = 'p1') -> 'entries'), 2, 'a page holds the limit');
select isnt((select page ->> 'next_before' from h where who = 'p1'), null, 'and says where the next page starts');
insert into h values ('p2', public.devotee_history(pg_temp.v('ravi'), (select (page ->> 'next_before')::bigint from h where who = 'p1'), 100));
select is((select count(*)::int from jsonb_array_elements((select page from h where who = 'p1') -> 'entries') a
           join jsonb_array_elements((select page from h where who = 'p2') -> 'entries') b on a ->> 'id' = b ->> 'id'), 0,
  'the next page starts after the first');
select is(jsonb_array_length((select page from h where who = 'p1') -> 'entries')
          + jsonb_array_length((select page from h where who = 'p2') -> 'entries'),
          jsonb_array_length((select page from h where who = 'admin') -> 'entries'),
  'the two pages hold every entry');
select is((select page -> 'next_before' from h where who = 'p2'), 'null'::jsonb, 'the last page says there is no more');

-- ---------------------------------------------------------------------------
-- The Restricted Admin: no female photo entries, male ones are fine
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a2');
insert into h values ('ra_sita', public.devotee_history(pg_temp.v('sita')));
insert into h values ('ra_ravi', public.devotee_history(pg_temp.v('ravi')));
select ok(not ('core.devotee_photo' = any (pg_temp.tables_of((select page from h where who = 'ra_sita')))),
  'the Restricted Admin does not see photo entries of a female devotee');
select ok('core.devotee' = any (pg_temp.tables_of((select page from h where who = 'ra_sita'))),
  'but does see the rest of her history');
select ok('core.devotee_photo' = any (pg_temp.tables_of((select page from h where who = 'ra_sita'))) is false
          and 'core.devotee_photo' = any (pg_temp.tables_of((select page from h where who = 'ra_ravi'))),
  'and sees photo entries of a male devotee');
select ok('core.admin_note' = any (pg_temp.tables_of((select page from h where who = 'ra_ravi'))),
  'the Restricted Admin may read admin notes, so sees those entries');

-- ---------------------------------------------------------------------------
-- The editor: no map point, no admin notes, no family without family.read
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a3');
insert into h values ('ed', public.devotee_history(pg_temp.v('ravi')));
select is((select count(*)::int from jsonb_array_elements((select page from h where who = 'ed') -> 'entries') e
           where e::text like '%0101000020E6100000%' or e::text like '%location%'), 0,
  'an editor without coordinates sees no map point');
select is((select e -> 'diff' -> 'new' ->> 'full_address' from jsonb_array_elements((select page from h where who = 'ed') -> 'entries') e
           where e ->> 'table_name' = 'core.devotee_address'), '12 Temple Road', 'but does see the address text');
select ok(not ('core.admin_note' = any (pg_temp.tables_of((select page from h where who = 'ed')))),
  'an editor without admin_note.read does not see admin note entries');
select ok('core.devotee_relationship' = any (pg_temp.tables_of((select page from h where who = 'ed'))),
  'an editor with family.read sees family links');

-- ---------------------------------------------------------------------------
-- The activity log
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a1');
insert into h values ('log', public.audit_list('{"limit": 100}'));
select ok(jsonb_array_length((select page from h where who = 'log') -> 'entries') > 5, 'the admin sees the log');
insert into h values ('log_dev', public.audit_list(jsonb_build_object('devotee_id', pg_temp.v('ravi'), 'table_name', 'core.devotee')));
select ok((select bool_and(e ->> 'devotee_id' = pg_temp.v('ravi')::text and e ->> 'table_name' = 'core.devotee')
           from jsonb_array_elements((select page from h where who = 'log_dev') -> 'entries') e),
  'filters by devotee and table');
select is((select e ->> 'devotee_name' from jsonb_array_elements((select page from h where who = 'log_dev') -> 'entries') e limit 1),
  'Ravi Patel15', 'entries name the devotee');
insert into h values ('log_act', public.audit_list('{"action": "update", "actor_id": "00000000-0000-0000-0000-0000000015a1"}'));
select ok((select bool_and(e ->> 'action' = 'update' and e ->> 'actor_id' = '00000000-0000-0000-0000-0000000015a1')
           from jsonb_array_elements((select page from h where who = 'log_act') -> 'entries') e)
          and jsonb_array_length((select page from h where who = 'log_act') -> 'entries') >= 1,
  'filters by action and person');
select is(jsonb_array_length(public.audit_list(jsonb_build_object('from', current_date + 1)) -> 'entries'), 0,
  'filters by date');
select is(jsonb_array_length(public.audit_list(jsonb_build_object('record_id', 'n-ravi')) -> 'entries'), 1,
  'filters by record');
select throws_ok($$ select public.audit_list('{"from": "2026-12-10", "to": "2026-12-01"}') $$, '22023', null,
  'an end date before the start date is refused');

-- A role that may read the log but not female photos still does not see them.
reset role;
insert into core.user_permission (user_id, permission_code) values
  ('00000000-0000-0000-0000-0000000015a2', 'audit.read');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a2');
select is(jsonb_array_length(public.audit_list(jsonb_build_object('record_id', 'p-sita')) -> 'entries'), 0,
  'the log keeps the female photo rule for anyone without photo.view_female');
select is(jsonb_array_length(public.audit_list(jsonb_build_object('record_id', 'p-ravi')) -> 'entries'), 1,
  'male photo entries are shown');

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a6');
select is(public.app_settings() -> 'consent' ->> 'version', '2026-12-v1', 'everyone signed in gets the consent text in force');
select throws_ok($$ select public.app_setting_set('registration_open', 'false') $$, '42501', null,
  'only settings managers change settings');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a2');
select throws_ok($$ select public.consent_publish('v2', repeat('x', 30), repeat('y', 30)) $$, '42501', null,
  'the Restricted Admin cannot publish a consent text');

select pg_temp.login_as('00000000-0000-0000-0000-0000000015a1');
select throws_ok($$ select public.app_setting_set('map_start', '{"lat": 95, "lng": 72, "zoom": 6}') $$, '22023', null,
  'a map start off the globe is refused');
select is((public.app_setting_set('map_start', '{"lat": 21.17, "lng": 72.83, "zoom": 9}') -> 'map_start' ->> 'zoom')::numeric, 9::numeric,
  'the map start is changed');
select throws_ok($$ select public.consent_publish('2026-12-v1', repeat('x', 30), repeat('y', 30)) $$, '22023', null,
  'a version cannot be published twice');
select is(public.consent_publish('2027-01-v2', 'New consent text for registrations.', 'નવી સંમતિ લખાણ નોંધણી માટે છે.') -> 0 ->> 'version',
  '2027-01-v2', 'a new version is published and listed first');
select is(public.app_settings() -> 'consent' ->> 'version', '2027-01-v2', 'and is the one in force');
reset role;
select throws_ok($$ update core.consent_text set body_en = 'changed text that is long enough' where version = '2026-12-v1' $$,
  '42501', null, 'a published consent text is never changed');

-- Registration needs the version in force and an open registration.
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a6');
select throws_ok($$ select public.registration_submit(
  '{"first_name": "Self", "surname": "Fifteen", "gender": "male", "contacts": [{"type": "mobile", "value": "9825015015", "is_primary": true}], "address": {"house_ownership": "rented", "full_address": "1 Road"}}', pg_temp.geo('Ahmedabad'), null, '2026-12-v1') $$,
  '22023', 'the consent text has changed; please read it again', 'an old consent version is refused');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a1');
select public.app_setting_set('registration_open', 'false');
select pg_temp.login_as('00000000-0000-0000-0000-0000000015a6');
select throws_ok($$ select public.registration_submit(
  '{"first_name": "Self", "surname": "Fifteen", "gender": "male", "contacts": [{"type": "mobile", "value": "9825015015", "is_primary": true}], "address": {"house_ownership": "rented", "full_address": "1 Road"}}', pg_temp.geo('Ahmedabad'), null, '2027-01-v2') $$,
  '55000', 'registration is closed for now', 'a closed registration is refused');

select pg_temp.login_as('00000000-0000-0000-0000-0000000015a1');
select is((select count(*)::int from jsonb_array_elements(public.audit_list('{"action": "setting_changed"}') -> 'entries')), 2,
  'setting changes are in the log');

select * from finish();
rollback;
