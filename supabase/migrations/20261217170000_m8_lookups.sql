-- =============================================================================
-- M8 · Lookups: devotee categories, Sadhu/Sant and seva types, and their links
-- to devotees (docs/02-database-design.md 3.6 and 3.8).
--
-- Categories (Good, Better, Best, Fresher, plus any an admin adds) are
-- admin-only data. They are kept in their own lookup table, never hardcoded,
-- and every assignment is kept as history in devotee_category_assignment.
-- devotee_admin_profile.current_category_id follows the open assignment, for
-- fast filtering. Reading needs category.read, changing category.manage
-- (Admin and Restricted Admin by default). Devotee users hold neither, and
-- nobody reads or changes the category on their own record (BR-31).
--
-- Sants: the sant list with branches (with history) and an optional photo in
-- the private sant-photos bucket. Managing the list needs sant.manage; any
-- staff user who reads devotees may see it, so the profile can show and pick
-- Sants. Sant records are not devotee records, so the female-photo rule
-- (BR-41) does not apply to them.
--
-- Seva types: a lookup admins can extend (seva.manage), seeded with the nine
-- examples in the spec.
--
-- Devotee links: devotee_sant and devotee_seva. Adding or ending a link needs
-- devotee.update on a devotee in the user's area. Ending a link keeps the row
-- (valid_to, reason); nothing here is ever deleted.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Categories
-- -----------------------------------------------------------------------------
create table core.category (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(btrim(name)) between 1 and 60),
  name_gu     text check (name_gu is null or length(btrim(name_gu)) between 1 and 60),
  sort_order  integer not null,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);
create unique index category_name on core.category (lower(btrim(name)));

insert into core.category (name, name_gu, sort_order) values
  ('Good',    'સારા',     1),
  ('Better',  'વધુ સારા', 2),
  ('Best',    'શ્રેષ્ઠ',   3),
  ('Fresher', 'નવા',      4);

create table core.devotee_category_assignment (
  id           uuid primary key default gen_random_uuid(),
  devotee_id   uuid not null references core.devotee (id),
  category_id  uuid not null references core.category (id),
  valid_from   date not null default current_date,
  valid_to     date,
  reason       text not null check (length(btrim(reason)) between 1 and 500),
  assigned_by  uuid default auth.uid(),
  assigned_at  timestamptz not null default clock_timestamp(),
  ended_by     uuid,
  ended_at     timestamptz,
  end_reason   text check (end_reason is null or length(btrim(end_reason)) between 1 and 500),
  check (valid_to is null or valid_to >= valid_from),
  check ((valid_to is null) = (ended_at is null))
);
create unique index devotee_category_one_open on core.devotee_category_assignment (devotee_id) where valid_to is null;
create index devotee_category_history on core.devotee_category_assignment (devotee_id, assigned_at desc);

alter table core.devotee_admin_profile add column current_category_id uuid references core.category (id);
create index devotee_admin_profile_category on core.devotee_admin_profile (current_category_id);

-- -----------------------------------------------------------------------------
-- Sants
-- -----------------------------------------------------------------------------
create table core.sant (
  id          uuid primary key default gen_random_uuid(),
  title       text check (title is null or length(btrim(title)) between 1 and 60),
  name        text not null check (length(btrim(name)) between 1 and 120),
  name_gu     text check (name_gu is null or length(btrim(name_gu)) between 1 and 120),
  notes       text check (notes is null or length(notes) <= 2000),
  photo_id    uuid,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);
create index sant_name_trgm on core.sant using gin (name extensions.gin_trgm_ops);

create table core.sant_branch (
  id          uuid primary key default gen_random_uuid(),
  sant_id     uuid not null references core.sant (id),
  branch_id   uuid not null references core.branch (id),
  valid_from  date not null default current_date,
  valid_to    date,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default clock_timestamp(),
  check (valid_to is null or valid_to >= valid_from)
);
create unique index sant_branch_one_open on core.sant_branch (sant_id, branch_id) where valid_to is null;

-- -----------------------------------------------------------------------------
-- Seva types
-- -----------------------------------------------------------------------------
create table core.seva_type (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(btrim(name)) between 1 and 80),
  name_gu     text check (name_gu is null or length(btrim(name_gu)) between 1 and 80),
  sort_order  integer not null,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);
create unique index seva_type_name on core.seva_type (lower(btrim(name)));

insert into core.seva_type (name, name_gu, sort_order) values
  ('Temple Seva',         'મંદિર સેવા',         1),
  ('Food Seva',           'ભોજન સેવા',          2),
  ('Medical Seva',        'તબીબી સેવા',          3),
  ('Educational Seva',    'શૈક્ષણિક સેવા',       4),
  ('Technical Seva',      'ટેકનિકલ સેવા',        5),
  ('Financial Seva',      'નાણાકીય સેવા',        6),
  ('Event Management',    'કાર્યક્રમ વ્યવસ્થા',   7),
  ('Transportation Seva', 'વાહન વ્યવહાર સેવા',   8),
  ('Administrative Seva', 'વહીવટી સેવા',         9);

-- -----------------------------------------------------------------------------
-- Devotee links
-- -----------------------------------------------------------------------------
create table core.devotee_sant (
  id          uuid primary key default gen_random_uuid(),
  devotee_id  uuid not null references core.devotee (id),
  sant_id     uuid not null references core.sant (id),
  valid_from  date not null default current_date,
  valid_to    date,
  added_by    uuid default auth.uid(),
  added_at    timestamptz not null default clock_timestamp(),
  ended_by    uuid,
  end_reason  text check (end_reason is null or length(btrim(end_reason)) between 1 and 500),
  check (valid_to is null or valid_to >= valid_from),
  check ((valid_to is null) = (end_reason is null))
);
create unique index devotee_sant_one_open on core.devotee_sant (devotee_id, sant_id) where valid_to is null;
create index devotee_sant_by_sant on core.devotee_sant (sant_id) where valid_to is null;

create table core.devotee_seva (
  id            uuid primary key default gen_random_uuid(),
  devotee_id    uuid not null references core.devotee (id),
  seva_type_id  uuid not null references core.seva_type (id),
  level         text check (level in ('can_help', 'experienced')),
  valid_from    date not null default current_date,
  valid_to      date,
  added_by      uuid default auth.uid(),
  added_at      timestamptz not null default clock_timestamp(),
  ended_by      uuid,
  end_reason    text check (end_reason is null or length(btrim(end_reason)) between 1 and 500),
  check (valid_to is null or valid_to >= valid_from),
  check ((valid_to is null) = (end_reason is null))
);
create unique index devotee_seva_one_open on core.devotee_seva (devotee_id, seva_type_id) where valid_to is null;
create index devotee_seva_by_type on core.devotee_seva (seva_type_id) where valid_to is null;

-- -----------------------------------------------------------------------------
-- Triggers: updated_at, audit, never delete
-- -----------------------------------------------------------------------------
create trigger category_set_updated before update on core.category
  for each row execute function core.tg_set_updated();
create trigger sant_set_updated before update on core.sant
  for each row execute function core.tg_set_updated();
create trigger seva_type_set_updated before update on core.seva_type
  for each row execute function core.tg_set_updated();

create trigger category_audit after insert or update or delete on core.category
  for each row execute function audit.tg_log_change();
create trigger devotee_category_assignment_audit after insert or update or delete on core.devotee_category_assignment
  for each row execute function audit.tg_log_change();
create trigger sant_audit after insert or update or delete on core.sant
  for each row execute function audit.tg_log_change();
create trigger sant_branch_audit after insert or update or delete on core.sant_branch
  for each row execute function audit.tg_log_change();
create trigger seva_type_audit after insert or update or delete on core.seva_type
  for each row execute function audit.tg_log_change();
create trigger devotee_sant_audit after insert or update or delete on core.devotee_sant
  for each row execute function audit.tg_log_change();
create trigger devotee_seva_audit after insert or update or delete on core.devotee_seva
  for each row execute function audit.tg_log_change();

create trigger category_no_delete before delete on core.category
  for each row execute function core.tg_block_delete();
create trigger devotee_category_assignment_no_delete before delete on core.devotee_category_assignment
  for each row execute function core.tg_block_delete();
create trigger sant_no_delete before delete on core.sant
  for each row execute function core.tg_block_delete();
create trigger sant_branch_no_delete before delete on core.sant_branch
  for each row execute function core.tg_block_delete();
create trigger seva_type_no_delete before delete on core.seva_type
  for each row execute function core.tg_block_delete();
create trigger devotee_sant_no_delete before delete on core.devotee_sant
  for each row execute function core.tg_block_delete();
create trigger devotee_seva_no_delete before delete on core.devotee_seva
  for each row execute function core.tg_block_delete();

-- A category assignment may only be closed after it is written; what was
-- assigned, to whom, from when and why never changes.
create or replace function core.tg_category_assignment_close_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.valid_to is not null
     or new.devotee_id <> old.devotee_id or new.category_id <> old.category_id
     or new.valid_from <> old.valid_from or new.reason <> old.reason
     or new.assigned_by is distinct from old.assigned_by or new.assigned_at <> old.assigned_at then
    raise exception 'category history cannot be changed' using errcode = 'insufficient_privilege';
  end if;
  return new;
end;
$$;
create trigger devotee_category_assignment_close_only before update on core.devotee_category_assignment
  for each row execute function core.tg_category_assignment_close_only();

-- Keep devotee_admin_profile.current_category_id equal to the open assignment.
create or replace function core.tg_sync_current_category()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update core.devotee_admin_profile p
  set current_category_id = (select a.category_id from core.devotee_category_assignment a
                             where a.devotee_id = new.devotee_id and a.valid_to is null)
  where p.devotee_id = new.devotee_id;
  return null;
end;
$$;
create trigger devotee_category_assignment_sync after insert or update on core.devotee_category_assignment
  for each row execute function core.tg_sync_current_category();

alter table core.category                    enable row level security;
alter table core.devotee_category_assignment enable row level security;
alter table core.sant                        enable row level security;
alter table core.sant_branch                 enable row level security;
alter table core.seva_type                   enable row level security;
alter table core.devotee_sant                enable row level security;
alter table core.devotee_seva                enable row level security;
revoke all on core.category, core.devotee_category_assignment, core.sant, core.sant_branch,
              core.seva_type, core.devotee_sant, core.devotee_seva
  from public, anon, authenticated;
revoke execute on function core.tg_category_assignment_close_only() from public, anon, authenticated;
revoke execute on function core.tg_sync_current_category()          from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Sant photos: private bucket sant-photos, objects {sant_id}/{photo_id}.jpg
-- and {sant_id}/{photo_id}_thumb.jpg. Any staff user who may read devotees or
-- manage Sants may read them; only sant.manage may upload. No update or
-- delete policy, so a replaced photo stays as history in storage.
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('sant-photos', 'sant-photos', false, 2097152, array['image/jpeg'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create or replace function core.can_see_sants()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.is_active_user()
     and (core.has_permission('devotee.read') or core.has_permission('sant.manage'));
$$;

create or replace function core.sant_object_readable(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.can_see_sants()
     and exists (select 1 from core.photo_object_parts(p_name) o
                 join core.sant s on s.id = o.devotee_id
                 where o.photo_id is not null);
$$;

create or replace function core.sant_object_writable(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.is_active_user()
     and core.has_permission('sant.manage')
     and exists (select 1 from core.photo_object_parts(p_name) o
                 join core.sant s on s.id = o.devotee_id
                 where o.photo_id is not null and s.photo_id is distinct from o.photo_id);
$$;

revoke execute on function core.can_see_sants()             from public, anon;
revoke execute on function core.sant_object_readable(text)  from public, anon;
revoke execute on function core.sant_object_writable(text)  from public, anon;
grant execute on function core.can_see_sants()             to authenticated;
grant execute on function core.sant_object_readable(text)  to authenticated;
grant execute on function core.sant_object_writable(text)  to authenticated;

drop policy if exists sant_photos_read on storage.objects;
create policy sant_photos_read on storage.objects
  for select to authenticated
  using (bucket_id = 'sant-photos' and core.sant_object_readable(name));

drop policy if exists sant_photos_upload on storage.objects;
create policy sant_photos_upload on storage.objects
  for insert to authenticated
  with check (bucket_id = 'sant-photos' and core.sant_object_writable(name));

-- -----------------------------------------------------------------------------
-- API: categories
-- -----------------------------------------------------------------------------

-- The category list. Needs category.read or category.manage. The number of
-- devotees in each category is given only to users with an all-areas role,
-- so a count never reaches beyond a user's area.
create or replace function public.category_list(p_include_inactive boolean default false)
returns table (id uuid, name text, name_gu text, sort_order integer, is_active boolean, devotee_count bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_counts boolean := core.has_global_scope();
begin
  perform core.require_active_user();
  if not (core.has_permission('category.read') or core.has_permission('category.manage')) then
    raise exception 'you may not see categories' using errcode = 'insufficient_privilege';
  end if;
  return query
  select c.id, c.name, c.name_gu, c.sort_order, c.is_active,
         case when v_counts then
           (select count(*) from core.devotee_admin_profile p
            join core.devotee d on d.id = p.devotee_id
            where p.current_category_id = c.id and d.record_status = 'active') end
  from core.category c
  where p_include_inactive or c.is_active
  order by c.sort_order, c.name;
end;
$$;

create or replace function public.admin_category_create(p_name text, p_name_gu text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('category.manage');
  if length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'enter a name' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.category (name, name_gu, sort_order)
  values (btrim(p_name), nullif(btrim(p_name_gu), ''),
          coalesce((select max(sort_order) from core.category), 0) + 1)
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'a category with this name already exists' using errcode = 'unique_violation';
end;
$$;

-- Rename or switch a category on or off. A switched-off category stays on the
-- devotees who have it and in history; it just cannot be given to anyone new.
create or replace function public.admin_category_update(p_id uuid, p_name text, p_name_gu text, p_is_active boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('category.manage');
  if length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'enter a name' using errcode = 'invalid_parameter_value';
  end if;
  update core.category
  set name = btrim(p_name), name_gu = nullif(btrim(p_name_gu), ''), is_active = coalesce(p_is_active, true)
  where id = p_id;
  if not found then
    raise exception 'category not found' using errcode = 'no_data_found';
  end if;
exception
  when unique_violation then
    raise exception 'a category with this name already exists' using errcode = 'unique_violation';
end;
$$;

-- Put the categories in the order given. The list must name every category
-- exactly once.
create or replace function public.admin_category_reorder(p_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('category.manage');
  if p_ids is null
     or cardinality(p_ids) <> (select count(*) from core.category)
     or cardinality(p_ids) <> (select count(distinct x) from unnest(p_ids) x)
     or exists (select 1 from unnest(p_ids) x where not exists (select 1 from core.category c where c.id = x)) then
    raise exception 'list every category exactly once' using errcode = 'invalid_parameter_value';
  end if;
  update core.category c
  set sort_order = o.pos
  from unnest(p_ids) with ordinality as o(id, pos)
  where c.id = o.id and c.sort_order <> o.pos;
end;
$$;

-- A devotee's category and its history, or null when the user may not see
-- it (no category.read, outside their area, or their own record).
create or replace function public.devotee_category(p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  if not (core.can_read_admin_data(p_devotee_id, 'category.read')
          or core.can_read_admin_data(p_devotee_id, 'category.manage')) then
    return null;
  end if;
  return jsonb_build_object(
    'current', (select jsonb_build_object(
                  'assignment_id', a.id, 'category_id', c.id, 'name', c.name, 'name_gu', c.name_gu,
                  'is_active', c.is_active, 'valid_from', a.valid_from)
                from core.devotee_category_assignment a join core.category c on c.id = a.category_id
                where a.devotee_id = p_devotee_id and a.valid_to is null),
    'history', coalesce((select jsonb_agg(jsonb_build_object(
                  'assignment_id', a.id, 'category_id', c.id, 'name', c.name, 'name_gu', c.name_gu,
                  'valid_from', a.valid_from, 'valid_to', a.valid_to, 'reason', a.reason,
                  'end_reason', a.end_reason,
                  'assigned_at', a.assigned_at, 'assigned_by', core.user_name(a.assigned_by))
                  order by a.assigned_at desc)
                from core.devotee_category_assignment a join core.category c on c.id = a.category_id
                where a.devotee_id = p_devotee_id), '[]'::jsonb),
    'can_change', core.can_read_admin_data(p_devotee_id, 'category.manage')
                  and (select record_status from core.devotee where id = p_devotee_id) = 'active'
  );
end;
$$;

-- Give a devotee a category, change it, or take it off (p_category_id null).
-- The open assignment is closed on p_valid_from and a new one starts that day.
create or replace function public.devotee_set_category(
  p_devotee_id uuid,
  p_category_id uuid,
  p_reason text,
  p_valid_from date default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_from date := coalesce(p_valid_from, current_date);
  v_open core.devotee_category_assignment;
begin
  perform core.require_devotee_access(p_devotee_id, 'category.manage');
  perform core.require_not_own_record(p_devotee_id);
  if not core.can_read_admin_data(p_devotee_id, 'category.manage') then
    raise exception 'devotee not found' using errcode = 'no_data_found';
  end if;
  if (select record_status from core.devotee where id = p_devotee_id) <> 'active' then
    raise exception 'restore the record first' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason for the change' using errcode = 'invalid_parameter_value';
  end if;
  if v_from > current_date then
    raise exception 'the start date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if p_category_id is not null
     and not exists (select 1 from core.category where id = p_category_id and is_active) then
    raise exception 'category not found or switched off' using errcode = 'invalid_parameter_value';
  end if;

  select * into v_open from core.devotee_category_assignment
  where devotee_id = p_devotee_id and valid_to is null for update;

  if v_open.id is null and p_category_id is null then
    raise exception 'this devotee has no category' using errcode = 'invalid_parameter_value';
  end if;
  if v_open.category_id = p_category_id then
    raise exception 'the devotee already has this category' using errcode = 'invalid_parameter_value';
  end if;
  if v_open.id is not null then
    if v_from < v_open.valid_from then
      raise exception 'the start date is before the current category began' using errcode = 'invalid_parameter_value';
    end if;
    update core.devotee_category_assignment
    set valid_to = v_from, ended_by = auth.uid(), ended_at = clock_timestamp(), end_reason = btrim(p_reason)
    where id = v_open.id;
  end if;
  if p_category_id is not null then
    insert into core.devotee_category_assignment (devotee_id, category_id, valid_from, reason)
    values (p_devotee_id, p_category_id, v_from, btrim(p_reason));
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- API: Sants
-- -----------------------------------------------------------------------------
create or replace function core.sant_photo_paths(p_sant_id uuid, p_photo_id uuid)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when p_photo_id is null then null else jsonb_build_object(
    'path', p_sant_id::text || '/' || p_photo_id::text || '.jpg',
    'thumb_path', p_sant_id::text || '/' || p_photo_id::text || '_thumb.jpg') end;
$$;

-- The Sant list for pickers and the admin screen, with each Sant's current
-- branches. Notes are given only to sant.manage holders.
create or replace function public.sant_list(p_include_inactive boolean default false)
returns table (id uuid, title text, name text, name_gu text, notes text, is_active boolean,
               photo jsonb, branches jsonb)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_manage boolean := core.has_permission('sant.manage');
begin
  if not core.can_see_sants() then
    raise exception 'you may not see the Sant list' using errcode = 'insufficient_privilege';
  end if;
  return query
  select s.id, s.title, s.name, s.name_gu, case when v_manage then s.notes end, s.is_active,
         core.sant_photo_paths(s.id, s.photo_id),
         coalesce((select jsonb_agg(jsonb_build_object(
                     'sant_branch_id', sb.id, 'branch_id', b.id, 'name', b.name, 'name_gu', b.name_gu,
                     'valid_from', sb.valid_from)
                     order by b.name)
                   from core.sant_branch sb join core.branch b on b.id = sb.branch_id
                   where sb.sant_id = s.id and sb.valid_to is null), '[]'::jsonb)
  from core.sant s
  where (p_include_inactive and v_manage) or s.is_active
  order by s.name;
end;
$$;

-- Every branch the Sant has served, open and ended (sant.manage).
create or replace function public.sant_branch_history(p_sant_id uuid)
returns table (sant_branch_id uuid, branch_id uuid, name text, valid_from date, valid_to date)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('sant.manage');
  return query
  select sb.id, b.id, b.name, sb.valid_from, sb.valid_to
  from core.sant_branch sb join core.branch b on b.id = sb.branch_id
  where sb.sant_id = p_sant_id
  order by sb.valid_to nulls first, sb.valid_from desc;
end;
$$;

create or replace function core.check_sant_fields(p_title text, p_name text)
returns void
language plpgsql
immutable
set search_path = ''
as $$
begin
  if length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'enter a name' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(p_name)) > 120 or length(btrim(coalesce(p_title, ''))) > 60 then
    raise exception 'the name or title is too long' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

create or replace function public.admin_sant_create(
  p_title text,
  p_name text,
  p_name_gu text default null,
  p_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('sant.manage');
  perform core.check_sant_fields(p_title, p_name);
  insert into core.sant (title, name, name_gu, notes)
  values (nullif(btrim(p_title), ''), btrim(p_name), nullif(btrim(p_name_gu), ''), nullif(btrim(p_notes), ''))
  returning id into v_id;
  return v_id;
end;
$$;

-- A switched-off Sant stays on devotees who are linked to them and in
-- history; they just cannot be picked for anyone new.
create or replace function public.admin_sant_update(
  p_id uuid,
  p_title text,
  p_name text,
  p_name_gu text,
  p_notes text,
  p_is_active boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('sant.manage');
  perform core.check_sant_fields(p_title, p_name);
  update core.sant
  set title = nullif(btrim(p_title), ''), name = btrim(p_name), name_gu = nullif(btrim(p_name_gu), ''),
      notes = nullif(btrim(p_notes), ''), is_active = coalesce(p_is_active, true)
  where id = p_id;
  if not found then
    raise exception 'Sant not found' using errcode = 'no_data_found';
  end if;
end;
$$;

create or replace function public.admin_sant_add_branch(p_sant_id uuid, p_branch_id uuid, p_valid_from date default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('sant.manage');
  if not exists (select 1 from core.sant where id = p_sant_id) then
    raise exception 'Sant not found' using errcode = 'no_data_found';
  end if;
  if not exists (select 1 from core.branch where id = p_branch_id and is_active) then
    raise exception 'branch not found or archived' using errcode = 'invalid_parameter_value';
  end if;
  if coalesce(p_valid_from, current_date) > current_date then
    raise exception 'the start date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.sant_branch (sant_id, branch_id, valid_from)
  values (p_sant_id, p_branch_id, coalesce(p_valid_from, current_date))
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'the Sant is already linked to this branch' using errcode = 'unique_violation';
end;
$$;

-- Ending a branch link keeps the row as history.
create or replace function public.admin_sant_end_branch(p_sant_branch_id uuid, p_valid_to date default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('sant.manage');
  update core.sant_branch
  set valid_to = coalesce(p_valid_to, current_date)
  where id = p_sant_branch_id and valid_to is null;
  if not found then
    raise exception 'open branch link not found' using errcode = 'no_data_found';
  end if;
exception
  when check_violation then
    raise exception 'the end date cannot be before the start date' using errcode = 'invalid_parameter_value';
end;
$$;

-- Make an uploaded photo the Sant's current one. Both objects must already
-- be in the sant-photos bucket. The old files stay in storage as history.
create or replace function public.admin_sant_photo_register(p_sant_id uuid, p_photo_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_paths jsonb := core.sant_photo_paths(p_sant_id, p_photo_id);
begin
  perform core.require_permission('sant.manage');
  if p_photo_id is null or not exists (select 1 from core.sant where id = p_sant_id) then
    raise exception 'Sant not found' using errcode = 'no_data_found';
  end if;
  if (select count(*) from storage.objects o
      where o.bucket_id = 'sant-photos'
        and o.name in (v_paths ->> 'path', v_paths ->> 'thumb_path')) <> 2 then
    raise exception 'upload the photo and its thumbnail first' using errcode = 'invalid_parameter_value';
  end if;
  update core.sant set photo_id = p_photo_id where id = p_sant_id;
end;
$$;

create or replace function public.admin_sant_photo_remove(p_sant_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('sant.manage');
  update core.sant set photo_id = null where id = p_sant_id and photo_id is not null;
  if not found then
    raise exception 'this Sant has no photo' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- API: seva types
-- -----------------------------------------------------------------------------
create or replace function public.seva_type_list(p_include_inactive boolean default false)
returns table (id uuid, name text, name_gu text, sort_order integer, is_active boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (core.is_active_user() and (core.has_permission('devotee.read') or core.has_permission('seva.manage'))) then
    raise exception 'you may not see seva types' using errcode = 'insufficient_privilege';
  end if;
  return query
  select t.id, t.name, t.name_gu, t.sort_order, t.is_active
  from core.seva_type t
  where (p_include_inactive and core.has_permission('seva.manage')) or t.is_active
  order by t.sort_order, t.name;
end;
$$;

create or replace function public.admin_seva_type_create(p_name text, p_name_gu text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('seva.manage');
  if length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'enter a name' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.seva_type (name, name_gu, sort_order)
  values (btrim(p_name), nullif(btrim(p_name_gu), ''),
          coalesce((select max(sort_order) from core.seva_type), 0) + 1)
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'a seva type with this name already exists' using errcode = 'unique_violation';
end;
$$;

create or replace function public.admin_seva_type_update(p_id uuid, p_name text, p_name_gu text, p_is_active boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('seva.manage');
  if length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'enter a name' using errcode = 'invalid_parameter_value';
  end if;
  update core.seva_type
  set name = btrim(p_name), name_gu = nullif(btrim(p_name_gu), ''), is_active = coalesce(p_is_active, true)
  where id = p_id;
  if not found then
    raise exception 'seva type not found' using errcode = 'no_data_found';
  end if;
exception
  when unique_violation then
    raise exception 'a seva type with this name already exists' using errcode = 'unique_violation';
end;
$$;

-- -----------------------------------------------------------------------------
-- API: a devotee's Sants and seva
-- -----------------------------------------------------------------------------
create or replace function public.devotee_sant_seva(p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_edit boolean;
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  v_edit := core.has_permission('devotee.update')
            and (select record_status from core.devotee where id = p_devotee_id) = 'active';
  return jsonb_build_object(
    'sants', coalesce((select jsonb_agg(jsonb_build_object(
                'link_id', l.id, 'sant_id', s.id, 'title', s.title, 'name', s.name, 'name_gu', s.name_gu,
                'is_active', s.is_active, 'photo', core.sant_photo_paths(s.id, s.photo_id),
                'valid_from', l.valid_from, 'valid_to', l.valid_to, 'end_reason', l.end_reason)
                order by l.valid_to nulls first, s.name)
              from core.devotee_sant l join core.sant s on s.id = l.sant_id
              where l.devotee_id = p_devotee_id), '[]'::jsonb),
    'sevas', coalesce((select jsonb_agg(jsonb_build_object(
                'link_id', l.id, 'seva_type_id', t.id, 'name', t.name, 'name_gu', t.name_gu,
                'is_active', t.is_active, 'level', l.level,
                'valid_from', l.valid_from, 'valid_to', l.valid_to, 'end_reason', l.end_reason)
                order by l.valid_to nulls first, t.sort_order)
              from core.devotee_seva l join core.seva_type t on t.id = l.seva_type_id
              where l.devotee_id = p_devotee_id), '[]'::jsonb),
    'can_edit', v_edit
  );
end;
$$;

create or replace function core.require_devotee_editable(p_devotee_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.update');
  if (select record_status from core.devotee where id = p_devotee_id) <> 'active' then
    raise exception 'restore the record first' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

create or replace function public.devotee_add_sant(p_devotee_id uuid, p_sant_id uuid, p_valid_from date default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_devotee_editable(p_devotee_id);
  if not exists (select 1 from core.sant where id = p_sant_id and is_active) then
    raise exception 'Sant not found or switched off' using errcode = 'invalid_parameter_value';
  end if;
  if coalesce(p_valid_from, current_date) > current_date then
    raise exception 'the start date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.devotee_sant (devotee_id, sant_id, valid_from)
  values (p_devotee_id, p_sant_id, coalesce(p_valid_from, current_date))
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'the devotee is already linked to this Sant' using errcode = 'unique_violation';
end;
$$;

create or replace function public.devotee_end_sant(p_link_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_devotee uuid;
begin
  select devotee_id into v_devotee from core.devotee_sant where id = p_link_id and valid_to is null;
  if v_devotee is null then
    raise exception 'link not found' using errcode = 'no_data_found';
  end if;
  perform core.require_devotee_editable(v_devotee);
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_sant
  set valid_to = greatest(current_date, valid_from), ended_by = auth.uid(), end_reason = btrim(p_reason)
  where id = p_link_id;
end;
$$;

create or replace function public.devotee_add_seva(
  p_devotee_id uuid,
  p_seva_type_id uuid,
  p_level text default null,
  p_valid_from date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_devotee_editable(p_devotee_id);
  if not exists (select 1 from core.seva_type where id = p_seva_type_id and is_active) then
    raise exception 'seva type not found or switched off' using errcode = 'invalid_parameter_value';
  end if;
  if p_level is not null and p_level not in ('can_help', 'experienced') then
    raise exception 'unknown level' using errcode = 'invalid_parameter_value';
  end if;
  if coalesce(p_valid_from, current_date) > current_date then
    raise exception 'the start date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.devotee_seva (devotee_id, seva_type_id, level, valid_from)
  values (p_devotee_id, p_seva_type_id, p_level, coalesce(p_valid_from, current_date))
  returning id into v_id;
  return v_id;
exception
  when unique_violation then
    raise exception 'the devotee already has this seva' using errcode = 'unique_violation';
end;
$$;

-- Changing the level keeps the old value in the audit log.
create or replace function public.devotee_set_seva_level(p_link_id uuid, p_level text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_devotee uuid;
begin
  select devotee_id into v_devotee from core.devotee_seva where id = p_link_id and valid_to is null;
  if v_devotee is null then
    raise exception 'seva not found' using errcode = 'no_data_found';
  end if;
  perform core.require_devotee_editable(v_devotee);
  if p_level is not null and p_level not in ('can_help', 'experienced') then
    raise exception 'unknown level' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_seva set level = p_level where id = p_link_id;
end;
$$;

create or replace function public.devotee_end_seva(p_link_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_devotee uuid;
begin
  select devotee_id into v_devotee from core.devotee_seva where id = p_link_id and valid_to is null;
  if v_devotee is null then
    raise exception 'seva not found' using errcode = 'no_data_found';
  end if;
  perform core.require_devotee_editable(v_devotee);
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_seva
  set valid_to = greatest(current_date, valid_from), ended_by = auth.uid(), end_reason = btrim(p_reason)
  where id = p_link_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- Grants: the app calls only the public functions, as a signed-in user.
-- -----------------------------------------------------------------------------
revoke execute on function core.sant_photo_paths(uuid, uuid)      from public, anon;
revoke execute on function core.check_sant_fields(text, text)     from public, anon, authenticated;
revoke execute on function core.require_devotee_editable(uuid)    from public, anon, authenticated;

do $$
declare
  f text;
begin
  foreach f in array array[
    'public.category_list(boolean)',
    'public.admin_category_create(text, text)',
    'public.admin_category_update(uuid, text, text, boolean)',
    'public.admin_category_reorder(uuid[])',
    'public.devotee_category(uuid)',
    'public.devotee_set_category(uuid, uuid, text, date)',
    'public.sant_list(boolean)',
    'public.sant_branch_history(uuid)',
    'public.admin_sant_create(text, text, text, text)',
    'public.admin_sant_update(uuid, text, text, text, text, boolean)',
    'public.admin_sant_add_branch(uuid, uuid, date)',
    'public.admin_sant_end_branch(uuid, date)',
    'public.admin_sant_photo_register(uuid, uuid)',
    'public.admin_sant_photo_remove(uuid)',
    'public.seva_type_list(boolean)',
    'public.admin_seva_type_create(text, text)',
    'public.admin_seva_type_update(uuid, text, text, boolean)',
    'public.devotee_sant_seva(uuid)',
    'public.devotee_add_sant(uuid, uuid, date)',
    'public.devotee_end_sant(uuid, text)',
    'public.devotee_add_seva(uuid, uuid, text, date)',
    'public.devotee_set_seva_level(uuid, text)',
    'public.devotee_end_seva(uuid, text)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end;
$$;
