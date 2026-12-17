-- =============================================================================
-- M6: devotee photographs and the Restricted Admin rule (BR-41).
--
-- Female devotees' photos never reach a user without photo.view_female, by
-- any route: the database functions return no path, and the storage policies
-- refuse to read, list or sign the object. Visibility is decided by the
-- devotee's gender at the time of the request, so correcting a wrong gender
-- changes access at once.
--
--   * Private bucket devotee-photos. Object names are
--     {devotee_id}/{photo_id}.jpg and {devotee_id}/{photo_id}_thumb.jpg.
--   * The app compresses the photo (and makes the thumbnail) on the phone,
--     uploads both objects, then registers them with devotee_photo_register.
--   * Clients may not update or delete objects. A replaced or removed photo
--     stays as history (is_current = false); erasing personal data (BR-40)
--     comes later and will remove the files with the service role.
--   * A devotee reading their own record (self.read) sees their own photo.
--     Family members' photos wait for Q11 (M11).
-- =============================================================================

create table core.devotee_photo (
  id             uuid primary key,             -- chosen by the app; part of the object name
  devotee_id     uuid not null references core.devotee (id),
  storage_path   text not null unique,
  thumb_path     text not null unique,
  is_current     boolean not null default true,
  uploaded_by    uuid default auth.uid(),
  uploaded_at    timestamptz not null default now(),
  removed_at     timestamptz,
  removed_by     uuid,
  remove_reason  text check (remove_reason is null or length(btrim(remove_reason)) between 1 and 300),
  check (storage_path = devotee_id::text || '/' || id::text || '.jpg'),
  check (thumb_path = devotee_id::text || '/' || id::text || '_thumb.jpg'),
  check (not is_current or removed_at is null)
);

create unique index devotee_photo_one_current on core.devotee_photo (devotee_id) where is_current;

create trigger devotee_photo_audit after insert or update or delete on core.devotee_photo
  for each row execute function audit.tg_log_change();
create trigger devotee_photo_no_delete before delete on core.devotee_photo
  for each row execute function core.tg_block_delete();

alter table core.devotee_photo enable row level security;
revoke all on core.devotee_photo from public, anon, authenticated;

-- The bucket: private, JPEG only, at most 2 MB a file.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('devotee-photos', 'devotee-photos', false, 2097152, array['image/jpeg'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- -----------------------------------------------------------------------------
-- Who may see and change a devotee's photo
-- -----------------------------------------------------------------------------

-- True when the signed-in user is this devotee and may read their own record.
create or replace function core.is_self(p_devotee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_permission('self.read')
     and exists (select 1 from core.app_user u
                 where u.id = auth.uid() and u.devotee_id = p_devotee_id and u.is_active);
$$;

-- BR-41: the photo of a devotee the user may read, and only if the user may
-- see photos of the devotee's current gender.
create or replace function core.can_view_photo(p_devotee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from core.devotee d
    where d.id = p_devotee_id
      and (
        core.is_self(d.id)
        or (core.has_permission('devotee.read')
            and core.devotee_in_scope(d.id)
            and (d.record_status = 'active' or core.has_permission('devotee.archive'))
            and ((d.gender = 'male'   and core.has_permission('photo.view_male'))
              or (d.gender = 'female' and core.has_permission('photo.view_female'))))
      )
  );
$$;

-- Uploading or removing needs photo.manage, the devotee in the user's area and
-- active, and the right to see the photo (nobody adds a photo they could not
-- look at).
create or replace function core.can_manage_photo(p_devotee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_permission('photo.manage')
     and not core.is_self(p_devotee_id)
     and exists (select 1 from core.devotee d where d.id = p_devotee_id and d.record_status = 'active')
     and core.devotee_in_scope(p_devotee_id)
     and core.can_view_photo(p_devotee_id);
$$;

-- Splits an object name into devotee and photo ids; null for anything that is
-- not exactly {uuid}/{uuid}.jpg or {uuid}/{uuid}_thumb.jpg.
create or replace function core.photo_object_parts(p_name text, out devotee_id uuid, out photo_id uuid)
language plpgsql
immutable
set search_path = ''
as $$
declare
  m text[];
begin
  m := regexp_match(coalesce(p_name, ''),
    '^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/'
    '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(_thumb)?\.jpg$');
  if m is not null then
    devotee_id := m[1]::uuid;
    photo_id := m[2]::uuid;
  end if;
end;
$$;

-- Storage SELECT policy: read, download, list or sign only a registered photo
-- of a devotee whose photo the user may see.
create or replace function core.photo_object_readable(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from core.photo_object_parts(p_name) o
    join core.devotee_photo p on p.id = o.photo_id and p.devotee_id = o.devotee_id
    where core.can_view_photo(o.devotee_id)
  );
$$;

-- Storage INSERT policy: a new, well-formed object for a photo not yet
-- registered, on a devotee whose photo the user may manage.
create or replace function core.photo_object_writable(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from core.photo_object_parts(p_name) o
    where o.devotee_id is not null
      and not exists (select 1 from core.devotee_photo p where p.id = o.photo_id)
      and core.can_manage_photo(o.devotee_id)
  );
$$;

revoke execute on function core.is_self(uuid)                from public, anon;
revoke execute on function core.can_view_photo(uuid)         from public, anon, authenticated;
revoke execute on function core.can_manage_photo(uuid)       from public, anon, authenticated;
revoke execute on function core.photo_object_parts(text)     from public, anon, authenticated;
revoke execute on function core.photo_object_readable(text)  from public, anon;
revoke execute on function core.photo_object_writable(text)  from public, anon;
grant execute on function core.is_self(uuid)               to authenticated;
-- The storage policies run as the signed-in user, so these two must be callable.
grant execute on function core.photo_object_readable(text) to authenticated;
grant execute on function core.photo_object_writable(text) to authenticated;

-- -----------------------------------------------------------------------------
-- Storage policies. No UPDATE or DELETE policy: clients cannot overwrite or
-- remove a photo file.
-- -----------------------------------------------------------------------------
drop policy if exists devotee_photos_read on storage.objects;
create policy devotee_photos_read on storage.objects
  for select to authenticated
  using (bucket_id = 'devotee-photos' and core.photo_object_readable(name));

drop policy if exists devotee_photos_upload on storage.objects;
create policy devotee_photos_upload on storage.objects
  for insert to authenticated
  with check (bucket_id = 'devotee-photos' and core.photo_object_writable(name));

-- -----------------------------------------------------------------------------
-- Functions for the app
-- -----------------------------------------------------------------------------

-- The devotee's current photo: paths only when the user may see it. A user
-- who may not see it is told nothing, not even whether a photo exists.
create or replace function public.devotee_photo(p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_view boolean;
  p core.devotee_photo;
begin
  if not core.is_self(p_devotee_id) then
    perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  end if;
  v_view := core.can_view_photo(p_devotee_id);
  if v_view then
    select * into p from core.devotee_photo where devotee_id = p_devotee_id and is_current;
  end if;
  return jsonb_build_object(
    'can_view', v_view,
    'can_manage', core.can_manage_photo(p_devotee_id),
    'photo', case when p.id is null then null else jsonb_build_object(
      'id', p.id, 'path', p.storage_path, 'thumb_path', p.thumb_path, 'uploaded_at', p.uploaded_at) end);
end;
$$;

-- Thumbnails for a page of the devotee list; devotees whose photo the user
-- may not see are simply left out.
create or replace function public.devotee_thumbs(p_devotee_ids uuid[])
returns table (devotee_id uuid, thumb_path text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.devotee_id, p.thumb_path
  from core.devotee_photo p
  where p.is_current
    and p.devotee_id = any (p_devotee_ids[1:200])
    and core.can_view_photo(p.devotee_id);
$$;

-- After uploading both files, make them the devotee's current photo. The old
-- photo is kept as history.
create or replace function public.devotee_photo_register(p_devotee_id uuid, p_photo_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_path  text := p_devotee_id::text || '/' || p_photo_id::text || '.jpg';
  v_thumb text := p_devotee_id::text || '/' || p_photo_id::text || '_thumb.jpg';
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  if not core.can_manage_photo(p_devotee_id) then
    raise exception 'you may not change this photo' using errcode = 'insufficient_privilege';
  end if;
  if exists (select 1 from core.devotee_photo where id = p_photo_id) then
    raise exception 'this photo is already saved' using errcode = 'unique_violation';
  end if;
  if (select count(*) from storage.objects
      where bucket_id = 'devotee-photos' and name in (v_path, v_thumb)) <> 2 then
    raise exception 'upload the photo and its thumbnail first' using errcode = 'invalid_parameter_value';
  end if;

  update core.devotee_photo set is_current = false
  where devotee_id = p_devotee_id and is_current;
  insert into core.devotee_photo (id, devotee_id, storage_path, thumb_path)
  values (p_photo_id, p_devotee_id, v_path, v_thumb);
  return p_photo_id;
end;
$$;

-- Take the current photo off the profile. The files and the row stay as
-- history; nothing is deleted.
create or replace function public.devotee_photo_remove(p_devotee_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  if not core.can_manage_photo(p_devotee_id) then
    raise exception 'you may not change this photo' using errcode = 'insufficient_privilege';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_photo set
    is_current = false, removed_at = now(), removed_by = auth.uid(), remove_reason = btrim(p_reason)
  where devotee_id = p_devotee_id and is_current;
  if not found then
    raise exception 'there is no photo to remove' using errcode = 'no_data_found';
  end if;
end;
$$;

revoke execute on function public.devotee_photo(uuid)                from public, anon;
revoke execute on function public.devotee_thumbs(uuid[])             from public, anon;
revoke execute on function public.devotee_photo_register(uuid, uuid) from public, anon;
revoke execute on function public.devotee_photo_remove(uuid, text)   from public, anon;
grant execute on function public.devotee_photo(uuid)                to authenticated;
grant execute on function public.devotee_thumbs(uuid[])             to authenticated;
grant execute on function public.devotee_photo_register(uuid, uuid) to authenticated;
grant execute on function public.devotee_photo_remove(uuid, text)   to authenticated;
