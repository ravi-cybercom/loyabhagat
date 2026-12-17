-- pgTAP tests for M6: devotee photos and the Restricted Admin rule (BR-41).
-- As the Restricted Admin, try to (a) get the path, (b) sign a URL,
-- (c) download the object, (d) list the folder, for both genders: only the
-- male photo may come back. Signing and downloading are both a SELECT on
-- storage.objects under the user's role, which is what the storage service
-- runs, so (b) and (c) are the same check.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(41);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', 'admin6@test.local',   '{}'),
  ('00000000-0000-0000-0000-0000000000f2', 'radmin6@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000f3', 'editor6@test.local',  '{}'),
  ('00000000-0000-0000-0000-0000000000f4', 'editor6b@test.local', '{}'),
  ('00000000-0000-0000-0000-0000000000f5', 'self6@test.local',    '{}');

insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-0000000000f1', 'admin'),
             ('00000000-0000-0000-0000-0000000000f2', 'restricted_admin'),
             ('00000000-0000-0000-0000-0000000000f3', 'editor'),
             ('00000000-0000-0000-0000-0000000000f4', 'editor'),
             ('00000000-0000-0000-0000-0000000000f5', 'devotee')) v(uid, code)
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
grant execute on function pg_temp.geo(text) to authenticated;

-- Object names for a devotee and photo.
create function pg_temp.full(p_devotee uuid, p_photo uuid) returns text language sql immutable as $$
  select p_devotee::text || '/' || p_photo::text || '.jpg' $$;
create function pg_temp.thumb(p_devotee uuid, p_photo uuid) returns text language sql immutable as $$
  select p_devotee::text || '/' || p_photo::text || '_thumb.jpg' $$;
grant execute on function pg_temp.full(uuid, uuid), pg_temp.thumb(uuid, uuid) to authenticated;

-- What the storage service does for the signed-in user.
create function pg_temp.can_read(p_name text) returns boolean language sql as $$
  select exists (select 1 from storage.objects where bucket_id = 'devotee-photos' and name = p_name) $$;
create function pg_temp.listed(p_devotee uuid) returns int language sql as $$
  select count(*)::int from storage.objects
  where bucket_id = 'devotee-photos' and name like p_devotee::text || '/%' $$;
create function pg_temp.upload(p_name text) returns void language sql as $$
  insert into storage.objects (bucket_id, name) values ('devotee-photos', p_name) $$;
grant execute on function pg_temp.can_read(text), pg_temp.listed(uuid), pg_temp.upload(text) to authenticated;

-- Setup by the admin: Ahmedabad branch; editor A has it, editor B has Surat.
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f1');
insert into t values ('amd_b', public.admin_branch_create('AMD6', 'Ahmedabad Branch 6'));
insert into t values ('srt_b', public.admin_branch_create('SRT6', 'Surat Branch 6'));
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000f3', '{}', array[pg_temp.v('amd_b')]);
select public.admin_set_user_scopes('00000000-0000-0000-0000-0000000000f4', '{}', array[pg_temp.v('srt_b')]);
insert into t values ('meena', public.devotee_create(jsonb_build_object(
  'first_name', 'Meena', 'surname', 'Patel', 'gender', 'female', 'branch_id', pg_temp.v('amd_b'))));
insert into t values ('raj', public.devotee_create(jsonb_build_object(
  'first_name', 'Raj', 'surname', 'Patel', 'gender', 'male', 'branch_id', pg_temp.v('amd_b'))));
insert into t values ('p_meena', gen_random_uuid()), ('p_raj', gen_random_uuid()),
                     ('p_meena2', gen_random_uuid()), ('p_stray', gen_random_uuid());
reset role;
update core.app_user set devotee_id = pg_temp.v('meena') where id = '00000000-0000-0000-0000-0000000000f5';

-- ---------------------------------------------------------------------------
-- 1. Bucket and policies
-- ---------------------------------------------------------------------------
select is((select public from storage.buckets where id = 'devotee-photos'), false, 'the photo bucket is private');
select is((select count(*)::int from pg_policies
           where schemaname = 'storage' and tablename = 'objects'
             and policyname in ('devotee_photos_read', 'devotee_photos_upload')), 2,
  'storage has the read and upload policies');
select is((select count(*)::int from pg_policies
           where schemaname = 'storage' and tablename = 'objects'
             and cmd in ('UPDATE', 'DELETE') and policyname like 'devotee_photos%'), 0,
  'no policy lets clients overwrite or delete photo files');

-- ---------------------------------------------------------------------------
-- 2. Uploading
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f2');
select throws_ok($$ select pg_temp.upload(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))) $$,
  '42501', NULL, 'restricted admin cannot upload a photo for a female devotee');
select is(core.photo_object_writable(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))), true,
  'restricted admin may upload for a male devotee');
select is(core.photo_object_writable('../' || pg_temp.v('raj')::text || '.jpg'), false, 'odd object names are refused');
select is(core.photo_object_writable(pg_temp.v('raj')::text || '/' || pg_temp.v('p_raj')::text || '.png'), false,
  'only .jpg names are accepted');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000f4');
select is(core.photo_object_writable(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))), false,
  'an editor cannot upload for a devotee outside their area');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000f5');
select is(core.photo_object_writable(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))), false,
  'a devotee cannot upload their own photo yet (self service comes later)');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000f3');
select throws_ok($$ select public.devotee_photo_register(pg_temp.v('meena'), pg_temp.v('p_meena')) $$,
  '22023', 'upload the photo and its thumbnail first', 'a photo is registered only after both files are uploaded');
select lives_ok($$ select pg_temp.upload(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))) $$,
  'editor A uploads Meena''s photo');
select lives_ok($$ select pg_temp.upload(pg_temp.thumb(pg_temp.v('meena'), pg_temp.v('p_meena'))) $$,
  'and its thumbnail');
select lives_ok($$ select pg_temp.upload(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))) $$, 'and Raj''s photo');
select lives_ok($$ select pg_temp.upload(pg_temp.thumb(pg_temp.v('raj'), pg_temp.v('p_raj'))) $$, 'and thumbnail');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))), false,
  'an uploaded file cannot be read until it is registered');
select is(public.devotee_photo_register(pg_temp.v('meena'), pg_temp.v('p_meena')), pg_temp.v('p_meena'),
  'editor A registers Meena''s photo');
select is(public.devotee_photo_register(pg_temp.v('raj'), pg_temp.v('p_raj')), pg_temp.v('p_raj'),
  'and Raj''s');
select throws_ok($$ select pg_temp.upload(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))) $$,
  '42501', NULL, 'a registered photo file cannot be uploaded again');

-- ---------------------------------------------------------------------------
-- 3. The four routes for the Restricted Admin, both genders
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f2');
select is(public.devotee_photo(pg_temp.v('meena')) -> 'photo', 'null'::jsonb,
  '(a) restricted admin gets no path for a female photo');
select is((public.devotee_photo(pg_temp.v('meena')) ->> 'can_view')::boolean, false, 'and is told they cannot view it');
select is(public.devotee_photo(pg_temp.v('raj')) -> 'photo' ->> 'path', pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj')),
  '(a) but gets the path for a male photo');
select is((select count(*)::int from public.devotee_thumbs(array[pg_temp.v('meena'), pg_temp.v('raj')])), 1,
  'list thumbnails leave the female photo out');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))), false,
  '(b, c) restricted admin cannot sign or download the female photo');
select is(pg_temp.can_read(pg_temp.thumb(pg_temp.v('meena'), pg_temp.v('p_meena'))), false,
  '(b, c) nor its thumbnail');
select is(pg_temp.listed(pg_temp.v('meena')), 0, '(d) listing the female devotee''s folder shows nothing');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))), true,
  '(b, c) the male photo can be signed and downloaded');
select is(pg_temp.listed(pg_temp.v('raj')), 2, '(d) and listed');

select pg_temp.login_as('00000000-0000-0000-0000-0000000000f1');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena'))), true, 'the admin sees the female photo');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f4');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))), false,
  'an editor outside the area cannot read the photo');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f5');
select is(public.devotee_photo(pg_temp.v('meena')) -> 'photo' ->> 'thumb_path',
  pg_temp.thumb(pg_temp.v('meena'), pg_temp.v('p_meena')), 'Meena sees her own photo');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))), false, 'but not other devotees'' photos');

-- ---------------------------------------------------------------------------
-- 4. A gender correction changes access at once
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f1');
select public.devotee_update(pg_temp.v('raj'), jsonb_build_object('gender', 'female'));
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f2');
select is(pg_temp.can_read(pg_temp.full(pg_temp.v('raj'), pg_temp.v('p_raj'))), false,
  'after Raj''s gender is corrected to female, the restricted admin loses the photo');
select is(public.devotee_photo(pg_temp.v('raj')) -> 'photo', 'null'::jsonb, 'and its path');

-- ---------------------------------------------------------------------------
-- 5. Replacing and removing keep the history
-- ---------------------------------------------------------------------------
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f3');
select pg_temp.upload(pg_temp.full(pg_temp.v('meena'), pg_temp.v('p_meena2')));
select pg_temp.upload(pg_temp.thumb(pg_temp.v('meena'), pg_temp.v('p_meena2')));
select public.devotee_photo_register(pg_temp.v('meena'), pg_temp.v('p_meena2'));
select is(public.devotee_photo(pg_temp.v('meena')) -> 'photo' ->> 'id', pg_temp.v('p_meena2')::text,
  'a new photo replaces the old one on the profile');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f2');
select throws_ok($$ select public.devotee_photo_remove(pg_temp.v('meena'), 'Old photo') $$,
  '42501', 'you may not change this photo', 'restricted admin cannot remove a female photo');
select pg_temp.login_as('00000000-0000-0000-0000-0000000000f3');
select throws_ok($$ select public.devotee_photo_remove(pg_temp.v('meena'), ' ') $$,
  '22023', 'give a reason', 'removing needs a reason');
select lives_ok($$ select public.devotee_photo_remove(pg_temp.v('meena'), 'Asked to remove it') $$,
  'editor A removes the photo with a reason');
select is(public.devotee_photo(pg_temp.v('meena')) -> 'photo', 'null'::jsonb, 'the profile has no photo now');

reset role;
select is((select count(*)::int from core.devotee_photo where devotee_id = pg_temp.v('meena')), 2,
  'both of Meena''s photos are kept as history');
select throws_ok($$ delete from core.devotee_photo where devotee_id = pg_temp.v('meena') $$,
  NULL, NULL, 'photo rows cannot be deleted');
select is((select count(*)::int from information_schema.role_table_grants
           where table_schema = 'core' and table_name = 'devotee_photo' and grantee in ('anon', 'authenticated')), 0,
  'clients have no direct access to the photo table');

select * from finish();
rollback;
