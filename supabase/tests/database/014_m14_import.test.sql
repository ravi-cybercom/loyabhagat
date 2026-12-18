-- pgTAP tests for M14: bulk import from a spreadsheet.
-- Only people allowed to import can, rows are checked on the server, bad
-- rows are reported and never dropped, duplicates are found inside the file
-- and against existing records, and saving a row that fails leaves the rest.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(69);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000014a1', 'admin14@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000014a2', 'radmin14@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000014a3', 'editor14a@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000014a4', 'editor14b@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000014a6', 'self14@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000014a1', 'admin'),
             ('00000000-0000-0000-0000-0000000014a2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000014a3', 'editor'),
             ('00000000-0000-0000-0000-0000000014a4', 'editor'),
             ('00000000-0000-0000-0000-0000000014a6', 'devotee')) v(uid, code)
join core.role r on r.code = v.code;
-- Editor A may import; editor B may not.
insert into core.user_permission (user_id, permission_code) values
  ('00000000-0000-0000-0000-0000000014a3', 'import.run');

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
create function pg_temp.dev(p jsonb) returns uuid language sql as $$ select public.devotee_create(p) $$;
grant execute on function pg_temp.dev(jsonb) to authenticated;

-- Owner-side look at a row, past RLS.
create function pg_temp.row_of(p_job uuid, p_n int) returns core.import_row language sql security definer as $$
  select * from core.import_row where job_id = p_job and row_number = p_n $$;
create function pg_temp.dev_by_name(p_first text, p_surname text) returns int language sql security definer as $$
  select count(*)::int from core.devotee where first_name = p_first and surname = p_surname $$;
grant execute on function pg_temp.row_of(uuid, int), pg_temp.dev_by_name(text, text) to authenticated;

-- Setup by the admin: branch AMD14 covers Ahmedabad; SRT14 covers Surat.
-- Editor A works in AMD14 and Ahmedabad.
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a1');
insert into t values ('amdcity', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Ahmedabad City 14'));
insert into t values ('mani', public.admin_geo_create(pg_temp.v('amdcity'), 'area', 'Maninagar 14'));
insert into t values ('srtcity', public.admin_geo_create(pg_temp.geo('Surat'), 'city', 'Surat City 14'));
-- Two villages with the same name in different districts.
insert into t values ('twin1', public.admin_geo_create(pg_temp.geo('Ahmedabad'), 'city', 'Twinpur 14'));
insert into t values ('twin2', public.admin_geo_create(pg_temp.geo('Surat'), 'city', 'Twinpur 14'));
insert into t values ('amd', public.admin_branch_create('AMD14', 'Ahmedabad Branch 14'));
insert into t values ('srt', public.admin_branch_create('SRT14', 'Surat Branch 14'));
select public.admin_branch_add_coverage(pg_temp.v('amd'), pg_temp.geo('Ahmedabad'), '2000-01-01');
select public.admin_branch_add_coverage(pg_temp.v('srt'), pg_temp.geo('Surat'), '2000-01-01');
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000014a3', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000014a4', array[pg_temp.geo('Ahmedabad')], array[pg_temp.v('amd')]);

-- Existing records: Hari (Ahmedabad, mobile 9876500001) and Mira (Surat).
insert into t values ('hari', pg_temp.dev(jsonb_build_object(
  'first_name', 'Hari', 'surname', 'Patel14', 'gender', 'male', 'branch_id', pg_temp.v('amd'),
  'date_of_birth', '1980-05-01',
  'contacts', jsonb_build_array(jsonb_build_object('type', 'mobile', 'value', '9876500001')))));
insert into t values ('mira', pg_temp.dev(jsonb_build_object(
  'first_name', 'Mira', 'surname', 'Shah14', 'gender', 'female', 'branch_id', pg_temp.v('srt'),
  'date_of_birth', '1990-02-02', 'father_name', 'Kanti')));

-- ---------------------------------------------------------------------------
-- Who may import
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a4');
select throws_ok($$ select public.import_job_list() $$, '42501', null,
  'an editor without the import permission cannot see imports');
select throws_ok($$ select public.import_job_create('{"file_type":"csv","headers":["a"],"total_rows":1}') $$,
  '42501', null, 'an editor without the import permission cannot start one');
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a6');
select throws_ok($$ select public.import_template_list() $$, '42501', null,
  'a devotee cannot use imports');

select pg_temp.login_as('00000000-0000-0000-0000-0000000014a3');
select throws_ok($$ select public.import_job_create('{"file_type":"pdf","headers":["a"],"total_rows":1}') $$,
  '22023', 'choose a CSV or Excel (.xlsx) file', 'only CSV and Excel files');
select throws_ok($$ select public.import_job_create('{"file_type":"csv","headers":["a"],"total_rows":60000}') $$,
  '22023', null, 'at most 50,000 rows a file');
select throws_ok($$ select public.import_job_create(jsonb_build_object('file_type','csv','headers',jsonb_build_array('a'),
                     'total_rows',1,'file_path','00000000-0000-0000-0000-0000000014a1/x.csv')) $$,
  '42501', null, 'the file must be in your own folder');

-- ---------------------------------------------------------------------------
-- Storage: one folder per person, only with the import permission
-- ---------------------------------------------------------------------------
select ok(core.import_object_allowed('00000000-0000-0000-0000-0000000014a3/f.csv'),
  'an importer may use their own folder');
select ok(not core.import_object_allowed('00000000-0000-0000-0000-0000000014a1/f.csv'),
  'not someone else''s folder');
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a4');
select ok(not core.import_object_allowed('00000000-0000-0000-0000-0000000014a4/f.csv'),
  'a user without the import permission has no folder');
reset role;
select is((select public from storage.buckets where id = 'imports'), false, 'the imports bucket is private');

-- ---------------------------------------------------------------------------
-- Templates
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a3');
select throws_ok($$ select public.import_template_save('Bad', '{"shoe_size":"Shoe"}') $$, '22023', null,
  'a mapping with an unknown field is refused');
insert into t values ('tpl', public.import_template_save('Branch sheet', '{"first_name":"First","surname":"Surname"}'));
select is(public.import_template_save('branch sheet', '{"first_name":"Name","surname":"Surname"}'), pg_temp.v('tpl'),
  'saving the same name replaces the mapping');
select is(public.import_template_list() -> 0 -> 'mapping' ->> 'first_name', 'Name', 'the saved mapping is listed');

-- ---------------------------------------------------------------------------
-- A file with good, bad and duplicate rows
-- ---------------------------------------------------------------------------
insert into t values ('job', public.import_job_create(jsonb_build_object(
  'file_name', 'devotees.csv', 'file_type', 'csv', 'total_rows', 12,
  'file_path', '00000000-0000-0000-0000-0000000014a3/devotees.csv',
  'headers', jsonb_build_array('First', 'Surname', 'Father', 'Gender', 'DOB', 'Mobile', 'WhatsApp',
                               'Branch', 'City', 'Area', 'Address', 'Owned', 'Blood'))));
select is(public.import_job_get(pg_temp.v('job')) ->> 'status', 'mapping', 'a new import waits for its columns');

select throws_ok($$ select public.import_job_set_mapping(pg_temp.v('job'), '{"first_name":"First","surname":"Nope","gender":"Gender","branch":"Branch"}') $$,
  '22023', null, 'a mapping must use the file''s headings');
select throws_ok($$ select public.import_job_set_mapping(pg_temp.v('job'), '{"first_name":"First","surname":"Surname","branch":"Branch"}') $$,
  '22023', null, 'first name, surname and gender must be mapped');
select throws_ok($$ select public.import_job_set_mapping(pg_temp.v('job'), '{"first_name":"First","surname":"Surname","gender":"Gender"}') $$,
  '22023', null, 'a branch column or one branch for all rows is needed');
select throws_ok($$ select public.import_job_set_mapping(pg_temp.v('job'),
                     '{"first_name":"First","surname":"Surname","gender":"Gender"}', pg_temp.v('srt')) $$,
  '42501', null, 'the branch for all rows must be in the importer''s areas');

select is(public.import_job_set_mapping(pg_temp.v('job'), jsonb_build_object(
  'first_name', 'First', 'surname', 'Surname', 'father_name', 'Father', 'gender', 'Gender',
  'date_of_birth', 'DOB', 'mobile', 'Mobile', 'mobile_is_whatsapp', 'WhatsApp', 'branch', 'Branch',
  'home_city', 'City', 'home_area', 'Area', 'home_address', 'Address', 'home_ownership', 'Owned',
  'blood_group', 'Blood'), pg_temp.v('amd')) ->> 'status', 'validating', 'the columns are chosen');

select throws_ok($$ select public.import_validate(pg_temp.v('job')) $$, '22023', 'not all rows have been sent yet',
  'checks wait until every row is sent');

-- Rows: 1 good; 2 good in Gujarati gender + Excel date; 3 missing surname and bad date;
-- 4 bad mobile; 5 same mobile as Hari; 6 same as row 1 by mobile; 7 unknown branch;
-- 8 ambiguous village; 9 out-of-scope branch; 10 unknown city; 11 close to Mira (father);
-- 12 good with blank branch (default) and no address.
select is((public.import_stage_batch(pg_temp.v('job'), jsonb_build_array(
  jsonb_build_object('row_number', 1, 'values', jsonb_build_object('First', 'Ravi', 'Surname', 'Desai14', 'Gender', 'M',
    'DOB', '15-03-1985', 'Mobile', '98765 00010', 'WhatsApp', 'yes', 'Branch', 'amd14', 'City', 'Ahmedabad City 14',
    'Area', 'Maninagar 14', 'Address', '12 Lake Road', 'Owned', 'Rented', 'Blood', 'b+ve')),
  jsonb_build_object('row_number', 2, 'values', jsonb_build_object('First', 'Gita', 'Surname', 'Desai14', 'Gender', 'સ્ત્રી',
    'DOB', '32874', 'Mobile', '9876500011', 'Branch', 'Ahmedabad Branch 14', 'City', 'Ahmedabad City 14')),
  jsonb_build_object('row_number', 3, 'values', jsonb_build_object('First', 'Nobody', 'Surname', '', 'Gender', 'M',
    'DOB', '31-31-1990', 'Branch', 'AMD14')),
  jsonb_build_object('row_number', 4, 'values', jsonb_build_object('First', 'Bad', 'Surname', 'Phone14', 'Gender', 'F',
    'Mobile', '123', 'Branch', 'AMD14')),
  jsonb_build_object('row_number', 5, 'values', jsonb_build_object('First', 'Harilal', 'Surname', 'Patel14', 'Gender', 'M',
    'Mobile', '+91 98765 00001', 'Branch', 'AMD14')),
  jsonb_build_object('row_number', 6, 'values', jsonb_build_object('First', 'Ravibhai', 'Surname', 'Desai14', 'Gender', 'M',
    'Mobile', '09876500010', 'Branch', 'AMD14'))
)) ->> 'staged')::int, 6, 'the first batch is staged');
select is((public.import_stage_batch(pg_temp.v('job'), jsonb_build_array(
  jsonb_build_object('row_number', 7, 'values', jsonb_build_object('First', 'Ajay', 'Surname', 'Nobranch14', 'Gender', 'M',
    'Branch', 'XYZ')),
  jsonb_build_object('row_number', 8, 'values', jsonb_build_object('First', 'Twin', 'Surname', 'Village14', 'Gender', 'M',
    'Branch', 'AMD14', 'City', 'Twinpur 14')),
  jsonb_build_object('row_number', 9, 'values', jsonb_build_object('First', 'Out', 'Surname', 'Scope14', 'Gender', 'M',
    'Branch', 'SRT14')),
  jsonb_build_object('row_number', 10, 'values', jsonb_build_object('First', 'Lost', 'Surname', 'City14', 'Gender', 'M',
    'Branch', 'AMD14', 'City', 'Atlantis')),
  jsonb_build_object('row_number', 11, 'values', jsonb_build_object('First', 'Meera', 'Surname', 'Shah14', 'Gender', 'F',
    'Father', 'kanti', 'Branch', 'AMD14')),
  jsonb_build_object('row_number', 12, 'values', jsonb_build_object('First', 'Default', 'Surname', 'Branch14', 'Gender', 'female'))
)) ->> 'staged')::int, 12, 'every row is staged');
-- Sending a row again replaces it rather than adding one.
select is((public.import_stage_batch(pg_temp.v('job'), jsonb_build_array(
  jsonb_build_object('row_number', 12, 'values', jsonb_build_object('First', 'Default', 'Surname', 'Branch14', 'Gender', 'F'))
)) ->> 'staged')::int, 12, 'sending a row again replaces it');
select throws_ok($$ select public.import_stage_batch(pg_temp.v('job'), '[{"row_number":13,"values":{}}]') $$,
  '22023', null, 'a row number past the file''s size is refused');

-- Check in two chunks, as the app does.
select is((public.import_validate(pg_temp.v('job'), 5) ->> 'unchecked')::int, 7, 'checks run in chunks');
select is(public.import_job_get(pg_temp.v('job')) ->> 'status', 'validating', 'still checking after the first chunk');
select is((public.import_validate(pg_temp.v('job'), 100) ->> 'unchecked')::int, 0, 'all rows checked');
select is(public.import_job_get(pg_temp.v('job')) ->> 'status', 'ready', 'the import is ready for the preview');

select is((pg_temp.row_of(pg_temp.v('job'), 1)).state, 'valid', 'a good row is valid');
select is((pg_temp.row_of(pg_temp.v('job'), 1)).normalized #>> '{devotee,date_of_birth}', '1985-03-15',
  'DD-MM-YYYY dates are read');
select is((pg_temp.row_of(pg_temp.v('job'), 1)).normalized #>> '{devotee,blood_group}', 'B+', 'b+ve becomes B+');
select is((pg_temp.row_of(pg_temp.v('job'), 1)).normalized #>> '{home,geo_unit_id}', pg_temp.v('mani')::text,
  'the place is matched city then area');
select is((pg_temp.row_of(pg_temp.v('job'), 1)).normalized #>> '{home,house_ownership}', 'rented',
  'house ownership is read');
select is((pg_temp.row_of(pg_temp.v('job'), 2)).normalized #>> '{devotee,gender}', 'female', 'Gujarati gender is read');
select is((pg_temp.row_of(pg_temp.v('job'), 2)).normalized #>> '{devotee,date_of_birth}', '1990-01-01',
  'Excel day numbers are read');
select is((pg_temp.row_of(pg_temp.v('job'), 3)).state, 'invalid', 'a row with errors is invalid');
select ok('surname is missing' = any ((pg_temp.row_of(pg_temp.v('job'), 3)).errors)
          and cardinality((pg_temp.row_of(pg_temp.v('job'), 3)).errors) = 2,
  'every error of a row is listed, not only the first');
select ok((pg_temp.row_of(pg_temp.v('job'), 4)).errors[1] like 'mobile "123"%', 'a bad mobile is reported');
select is((pg_temp.row_of(pg_temp.v('job'), 5)).state, 'duplicate', 'same mobile as a record is a duplicate');
select is((pg_temp.row_of(pg_temp.v('job'), 5)).dup_devotee_ids, array[pg_temp.v('hari')], 'and names that record');
select is((pg_temp.row_of(pg_temp.v('job'), 6)).dup_row, 1, 'same mobile as an earlier row is a duplicate in the file');
select ok((pg_temp.row_of(pg_temp.v('job'), 7)).errors[1] like 'branch "XYZ" was not found', 'an unknown branch is reported');
select ok((pg_temp.row_of(pg_temp.v('job'), 8)).errors[1] like 'home address: more than one city%',
  'two places with the same name ask for more detail');
select ok((pg_temp.row_of(pg_temp.v('job'), 9)).errors[1] like '%outside your areas', 'a branch outside the importer''s areas is refused');
select ok((pg_temp.row_of(pg_temp.v('job'), 10)).errors[1] like 'home address: city "Atlantis" was not found',
  'an unknown place is reported');
select is((pg_temp.row_of(pg_temp.v('job'), 11)).dup_devotee_ids, array[pg_temp.v('mira')],
  'a close name with the same surname and father is a duplicate, even outside the importer''s areas');
select is((pg_temp.row_of(pg_temp.v('job'), 12)).normalized #>> '{devotee,branch_id}', pg_temp.v('amd')::text,
  'a blank branch uses the branch chosen for all rows');
select ok('no home address' = any ((pg_temp.row_of(pg_temp.v('job'), 12)).warnings), 'a missing address is a warning');

-- The preview.
select is((public.import_rows(pg_temp.v('job'), 'invalid') ->> 'total')::int, 6, 'six rows are invalid');
select is((public.import_rows(pg_temp.v('job'), 'duplicate') ->> 'total')::int, 3, 'three rows may be duplicates');
select is(public.import_rows(pg_temp.v('job'), 'duplicate') -> 'rows' -> 2 -> 'duplicates' -> 0 ->> 'in_scope', 'false',
  'a duplicate outside the importer''s areas shows no details');
select is(public.import_rows(pg_temp.v('job'), 'duplicate') -> 'rows' -> 0 -> 'duplicates' -> 0 ->> 'name', 'Hari Patel14',
  'a duplicate inside the importer''s areas shows who it is');

-- Another importer cannot see or touch this import.
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a1');
select throws_ok($$ select public.import_job_get(pg_temp.v('job')) $$, 'P0002', null,
  'an import belongs to the person who started it');
select is(jsonb_array_length(public.import_job_list()), 1, 'someone who sees all areas sees it in the history');

-- Decide: import row 11 as new, skip the rest.
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a3');
select is((public.import_decide(pg_temp.v('job'), array[11], 'import') ->> 'to_import')::int, 4,
  'choosing to import a duplicate adds it to the rows to save');

-- A row that breaks between the checks and the save fails alone: spoil
-- row 2's saved values behind the importer's back.
reset role;
update core.import_row set normalized = jsonb_set(normalized, '{devotee,gender}', '"other"')
where job_id = (select v from t where k = 'job') and row_number = 2;
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a3');

select is((public.import_commit_batch(pg_temp.v('job'), 2) ->> 'remaining')::int, 2, 'saving runs in batches');
select is(public.import_job_get(pg_temp.v('job')) ->> 'status', 'importing', 'the import is saving');
select throws_ok($$ select public.import_job_set_mapping(pg_temp.v('job'), '{"first_name":"First","surname":"Surname","gender":"Gender","branch":"Branch"}') $$,
  '22023', null, 'columns cannot change once saving starts');
select is((public.import_commit_batch(pg_temp.v('job')) ->> 'remaining')::int, 0, 'all rows saved');

select is(public.import_job_get(pg_temp.v('job')) -> 'counts',
  '{"staged":12,"unchecked":0,"valid":0,"invalid":6,"duplicate":0,"to_import":0,"imported":3,"skipped":2,"failed":1}'::jsonb,
  'the summary counts every row');
select is((pg_temp.row_of(pg_temp.v('job'), 2)).state, 'failed', 'the broken row failed');
select ok((pg_temp.row_of(pg_temp.v('job'), 2)).failure like '%gender%', 'and says why');
select is(pg_temp.dev_by_name('Ravi', 'Desai14'), 1, 'a good row became a devotee');
select is(pg_temp.dev_by_name('Meera', 'Shah14'), 1, 'a duplicate chosen for import became a devotee');
select is(pg_temp.dev_by_name('Harilal', 'Patel14'), 0, 'a skipped duplicate was not saved');
reset role;
select is((select count(*)::int from core.devotee_address a
           where a.devotee_id = (pg_temp.row_of((select v from t where k = 'job'), 1)).devotee_id
             and a.address_type = 'current_residential' and a.location is null), 1,
  'the home address is saved without map coordinates');
select is((select count(*)::int from audit.audit_log
           where action = 'imported' and context ->> 'import_job_id' = (select v from t where k = 'job')::text), 3,
  'each saved row is tagged with the import in the audit log');
select pg_temp.login_as('00000000-0000-0000-0000-0000000014a3');

-- Nothing is silently dropped.
select is(jsonb_array_length(public.import_failed_rows(pg_temp.v('job')) -> 'rows'), 9,
  'the failed-rows file has every row that was not saved');
select is(public.import_failed_rows(pg_temp.v('job')) -> 'rows' -> 3 ->> 'reason',
  'skipped: may already be in the records', 'a skipped duplicate says why');

select * from finish();
rollback;
