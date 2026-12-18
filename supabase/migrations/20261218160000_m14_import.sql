-- M14: bulk import of devotees from a spreadsheet (CSV or XLSX).
--
-- The app reads the file on the phone, uploads the original to the private
-- `imports` bucket, and sends the rows here in batches. Every check runs on
-- the server: required fields, dates, phone numbers, places and branches,
-- and possible duplicates inside the file and against existing records.
-- Nothing is saved as a devotee until the person reviews the preview and
-- starts the import. Rows that fail are kept with the reason, never dropped.
-- Imported addresses never get map coordinates.

-- Sounds-alike matching for names (part of PostgreSQL, free).
create extension if not exists fuzzystrmatch with schema extensions;

-- =============================================================================
-- Tables
-- =============================================================================

-- Saved column mappings: which spreadsheet heading feeds which field.
create table core.import_template (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(btrim(name)) between 1 and 80),
  mapping     jsonb not null check (jsonb_typeof(mapping) = 'object'),
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);
create unique index import_template_name on core.import_template (lower(btrim(name)));

-- One import: a file, its mapping and where it stands.
create table core.import_job (
  id                 uuid primary key default gen_random_uuid(),
  file_name          text not null check (length(btrim(file_name)) between 1 and 255),
  file_path          text,
  file_type          text not null check (file_type in ('csv', 'xlsx')),
  status             text not null default 'mapping'
                       check (status in ('mapping', 'validating', 'ready', 'importing',
                                         'done', 'failed', 'cancelled')),
  headers            text[] not null default '{}',
  column_mapping     jsonb,
  default_branch_id  uuid references core.branch (id),
  total_rows         int not null check (total_rows between 1 and 50000),
  started_by         uuid not null default auth.uid(),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  updated_by         uuid,
  finished_at        timestamptz
);
create index import_job_started_by on core.import_job (started_by, created_at desc);
create index import_job_created on core.import_job (created_at desc);

-- One spreadsheet row. state moves staged -> valid | invalid | duplicate,
-- then on import -> imported | skipped | failed (invalid rows stay invalid).
create table core.import_row (
  job_id           uuid not null references core.import_job (id) on delete cascade,
  row_number       int not null check (row_number >= 1),
  raw              jsonb not null check (jsonb_typeof(raw) = 'object'),
  normalized       jsonb,
  errors           text[] not null default '{}',
  warnings         text[] not null default '{}',
  dup_devotee_ids  uuid[] not null default '{}',
  dup_row          int,
  match_mobile     text,
  match_name       text,
  state            text not null default 'staged'
                     check (state in ('staged', 'valid', 'invalid', 'duplicate',
                                      'imported', 'skipped', 'failed')),
  decision         text not null default 'skip' check (decision in ('skip', 'import')),
  failure          text,
  devotee_id       uuid references core.devotee (id),
  primary key (job_id, row_number)
);
create index import_row_state on core.import_row (job_id, state, row_number);
create index import_row_mobile on core.import_row (job_id, match_mobile) where match_mobile is not null;
create index import_row_name on core.import_row (job_id, match_name) where match_name is not null;

-- Place matching by name, level by level.
create index geo_unit_level_name    on core.geo_unit (level_id, lower(btrim(name)));
create index geo_unit_level_name_gu on core.geo_unit (level_id, lower(btrim(name_gu)));
create index branch_code_lower      on core.branch (lower(code));

create trigger import_template_set_updated before update on core.import_template
  for each row execute function core.tg_set_updated();
create trigger import_job_set_updated before update on core.import_job
  for each row execute function core.tg_set_updated();

alter table core.import_template enable row level security;
alter table core.import_job      enable row level security;
alter table core.import_row      enable row level security;
revoke all on core.import_template, core.import_job, core.import_row from public, anon, authenticated;

-- =============================================================================
-- Storage: the original files, private, one folder per person
-- =============================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('imports', 'imports', false, 20971520,
        array['text/csv', 'text/plain', 'application/csv', 'application/vnd.ms-excel',
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              'application/octet-stream'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- A person who may run imports reads and writes only their own folder.
create or replace function core.import_object_allowed(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
     and split_part(coalesce(p_name, ''), '/', 1) = auth.uid()::text
     and core.has_permission('import.run');
$$;
revoke execute on function core.import_object_allowed(text) from public, anon;
grant execute on function core.import_object_allowed(text) to authenticated;

drop policy if exists imports_read on storage.objects;
create policy imports_read on storage.objects
  for select to authenticated
  using (bucket_id = 'imports' and core.import_object_allowed(name));

drop policy if exists imports_upload on storage.objects;
create policy imports_upload on storage.objects
  for insert to authenticated
  with check (bucket_id = 'imports' and core.import_object_allowed(name));

-- =============================================================================
-- Helpers
-- =============================================================================

-- The fields a column can be mapped to.
create or replace function core.import_fields()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'first_name', 'middle_name', 'surname', 'father_name',
    'first_name_gu', 'middle_name_gu', 'surname_gu',
    'gender', 'date_of_birth', 'blood_group', 'education', 'occupation',
    'joined_sansthan_on', 'notes',
    'mobile', 'mobile_is_whatsapp', 'other_mobile', 'landline', 'email',
    'branch',
    'home_address', 'home_landmark', 'home_postal_code', 'home_ownership',
    'home_country', 'home_state', 'home_district', 'home_city', 'home_area',
    'native_address', 'native_postal_code', 'native_ownership',
    'native_country', 'native_state', 'native_district', 'native_city', 'native_area'];
$$;

-- The trimmed value of a mapped field in a raw row, or null when blank.
create or replace function core.import_value(p_raw jsonb, p_mapping jsonb, p_field text)
returns text
language sql
immutable
set search_path = ''
as $$
  select nullif(btrim(p_raw ->> (p_mapping ->> p_field)), '');
$$;

-- A date from the formats people use in spreadsheets, or null when it
-- cannot be read. Accepts 2024-03-15, 15-03-2024, 15/03/2024, 15.03.2024
-- and Excel day numbers.
create or replace function core.import_date(p text)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := btrim(coalesce(p, ''));
  m text[];
begin
  if v = '' then
    return null;
  end if;
  if v ~ '^\d{4}-\d{1,2}-\d{1,2}' then
    m := regexp_match(v, '^(\d{4})-(\d{1,2})-(\d{1,2})');
    return make_date(m[1]::int, m[2]::int, m[3]::int);
  elsif v ~ '^\d{1,2}[-/.]\d{1,2}[-/.]\d{4}$' then
    m := regexp_match(v, '^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$');
    return make_date(m[3]::int, m[2]::int, m[1]::int);
  elsif v ~ '^\d{4,5}(\.0+)?$' then
    -- Excel stores dates as days since 30 December 1899.
    return date '1899-12-30' + split_part(v, '.', 1)::int;
  end if;
  return null;
exception when others then
  return null;
end;
$$;

-- yes / no from the words people use, or null when it is something else.
create or replace function core.import_yes_no(p text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p is null then null
    when lower(btrim(p)) in ('y', 'yes', 'true', '1', 'હા', 'ha', 'haa') then true
    when lower(btrim(p)) in ('n', 'no', 'false', '0', 'ના', 'na', 'naa') then false
  end;
$$;

-- The place for a row: walk country, state, district, city and area,
-- each matched by English or Gujarati name inside the one before. Skipped
-- levels are fine. Returns {id} or {error}.
create or replace function core.import_match_place(p_names text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  v_labels text[] := array['country', 'state', 'district', 'city', 'area'];
  v_parent ltree;
  v_id uuid;
  v_path ltree;
  v_count int;
  i int;
  v_name text;
  v_any boolean := false;
begin
  for i in 1 .. 5 loop
    v_name := lower(btrim(coalesce(p_names[i], '')));
    continue when v_name = '';
    v_any := true;
    select count(*), (array_agg(g.id))[1], (array_agg(g.path))[1]
      into v_count, v_id, v_path
    from core.geo_unit g
    where g.level_id = i and g.is_active
      and (lower(btrim(g.name)) = v_name or lower(btrim(g.name_gu)) = v_name)
      and (v_parent is null or g.path <@ v_parent);
    if v_count = 0 then
      return jsonb_build_object('error', format('%s "%s" was not found', v_labels[i], btrim(p_names[i])));
    elsif v_count > 1 then
      return jsonb_build_object('error',
        format('more than one %s is called "%s"; add the %s', v_labels[i], btrim(p_names[i]),
               case when i <= 2 then 'country' else 'state or district' end));
    end if;
    v_parent := v_path;
  end loop;
  if not v_any then
    return null;
  end if;
  return jsonb_build_object('id', v_id);
end;
$$;

-- The branch for a row by code or name, active and inside the caller's areas.
create or replace function core.import_match_branch(p_value text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_count int;
begin
  select count(*), (array_agg(b.id))[1] into v_count, v_id
  from core.branch b
  where b.is_active
    and (lower(b.code) = lower(btrim(p_value)) or lower(btrim(b.name)) = lower(btrim(p_value))
         or lower(btrim(b.name_gu)) = lower(btrim(p_value)));
  if v_count = 0 then
    return jsonb_build_object('error', format('branch "%s" was not found', btrim(p_value)));
  elsif v_count > 1 then
    return jsonb_build_object('error', format('more than one branch matches "%s"; use its code', btrim(p_value)));
  elsif not core.branch_in_scope(v_id) then
    return jsonb_build_object('error', format('branch "%s" is outside your areas', btrim(p_value)));
  end if;
  return jsonb_build_object('id', v_id);
end;
$$;

-- The job, after checking the caller may run imports and owns it.
create or replace function core.import_require_job(p_job_id uuid)
returns core.import_job
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  j core.import_job;
begin
  perform core.require_permission('import.run');
  select * into j from core.import_job where id = p_job_id;
  if j.id is null or j.started_by <> auth.uid() then
    raise exception 'import not found' using errcode = 'no_data_found';
  end if;
  return j;
end;
$$;

-- Counts of rows by state.
create or replace function core.import_counts(p_job_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'staged',    count(*),
    'unchecked', count(*) filter (where state = 'staged'),
    'valid',     count(*) filter (where state = 'valid'),
    'invalid',   count(*) filter (where state = 'invalid'),
    'duplicate', count(*) filter (where state = 'duplicate'),
    'to_import', count(*) filter (where state = 'valid' or (state = 'duplicate' and decision = 'import')),
    'imported',  count(*) filter (where state = 'imported'),
    'skipped',   count(*) filter (where state = 'skipped'),
    'failed',    count(*) filter (where state = 'failed'))
  from core.import_row where job_id = p_job_id;
$$;

-- The job as the app sees it.
create or replace function core.import_job_json(j core.import_job)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', j.id, 'file_name', j.file_name, 'file_path', j.file_path, 'file_type', j.file_type,
    'status', j.status, 'headers', to_jsonb(j.headers), 'column_mapping', j.column_mapping,
    'default_branch_id', j.default_branch_id, 'total_rows', j.total_rows,
    'started_by', j.started_by,
    'started_by_name', (select u.display_name from core.app_user u where u.id = j.started_by),
    'created_at', j.created_at, 'finished_at', j.finished_at,
    'counts', core.import_counts(j.id));
$$;

-- Check one staged row and work out what would be saved.
create or replace function core.import_check_row(r core.import_row, j core.import_job)
returns core.import_row
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  m jsonb := j.column_mapping;
  e text[] := '{}';
  w text[] := '{}';
  v text;
  v_first text; v_surname text; v_gender text; v_dob date; v_joined date; v_blood text;
  v_mobile text; v_other text; v_landline text; v_email text;
  v_branch jsonb; v_branch_id uuid;
  v_home jsonb; v_native jsonb; v_place jsonb;
  v_contacts jsonb := '[]'::jsonb;
  v_whatsapp boolean;
  v_own text;
  v_dev jsonb;
begin
  v_first := core.import_value(r.raw, m, 'first_name');
  v_surname := core.import_value(r.raw, m, 'surname');
  if v_first is null then e := e || 'first name is missing'::text; end if;
  if v_surname is null then e := e || 'surname is missing'::text; end if;
  if length(v_first) > 80 or length(v_surname) > 80 then e := e || 'a name is too long'::text; end if;

  v := lower(core.import_value(r.raw, m, 'gender'));
  v_gender := case
    when v in ('m', 'male', 'man', 'boy', 'પુરુષ', 'ભાઈ', 'પુ') then 'male'
    when v in ('f', 'female', 'woman', 'girl', 'સ્ત્રી', 'મહિલા', 'બહેન', 'સ્ત્રી') then 'female'
  end;
  if v is null then
    e := e || 'gender is missing'::text;
  elsif v_gender is null then
    e := e || format('gender "%s" is not male or female', core.import_value(r.raw, m, 'gender'));
  end if;

  v := core.import_value(r.raw, m, 'date_of_birth');
  if v is not null then
    v_dob := core.import_date(v);
    if v_dob is null then
      e := e || format('date of birth "%s" could not be read; use DD-MM-YYYY', v);
    elsif v_dob > current_date or v_dob < date '1900-01-01' then
      e := e || format('date of birth %s is not valid', to_char(v_dob, 'DD-MM-YYYY'));
    end if;
  end if;

  v := core.import_value(r.raw, m, 'joined_sansthan_on');
  if v is not null then
    v_joined := core.import_date(v);
    if v_joined is null then
      e := e || format('joining date "%s" could not be read; use DD-MM-YYYY', v);
    elsif v_joined > current_date then
      e := e || 'joining date cannot be in the future'::text;
    end if;
  end if;

  v := core.import_value(r.raw, m, 'blood_group');
  if v is not null then
    v_blood := regexp_replace(upper(replace(v, ' ', '')), '(VE|IVE)$', '');
    v_blood := replace(replace(v_blood, 'POSITIVE', '+'), 'NEGATIVE', '-');
    if v_blood not in ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') then
      w := w || format('blood group "%s" was not understood and was left out', v);
      v_blood := null;
    end if;
  end if;

  -- Contacts.
  v := core.import_value(r.raw, m, 'mobile');
  if v is not null then
    begin
      v_mobile := core.normalize_phone(v);
    exception when others then
      e := e || format('mobile "%s" is not a valid phone number', v);
    end;
  end if;
  v_whatsapp := core.import_yes_no(core.import_value(r.raw, m, 'mobile_is_whatsapp'));
  v := core.import_value(r.raw, m, 'other_mobile');
  if v is not null then
    begin
      v_other := core.normalize_phone(v);
    exception when others then
      e := e || format('other mobile "%s" is not a valid phone number', v);
    end;
  end if;
  v := core.import_value(r.raw, m, 'landline');
  if v is not null then
    begin
      v_landline := core.normalize_phone(v);
    exception when others then
      e := e || format('landline "%s" is not a valid phone number', v);
    end;
  end if;
  v := core.import_value(r.raw, m, 'email');
  if v is not null then
    v_email := lower(v);
    if v_email !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' then
      e := e || format('email "%s" is not valid', v);
      v_email := null;
    end if;
  end if;
  if v_mobile is not null then
    v_contacts := v_contacts || jsonb_build_object('type', 'mobile', 'value', v_mobile,
                    'is_primary', true, 'is_whatsapp', coalesce(v_whatsapp, false));
  end if;
  if v_other is not null and v_other is distinct from v_mobile then
    v_contacts := v_contacts || jsonb_build_object('type', 'mobile', 'value', v_other,
                    'is_primary', v_mobile is null, 'is_whatsapp', false);
  end if;
  if v_landline is not null then
    v_contacts := v_contacts || jsonb_build_object('type', 'landline', 'value', v_landline);
  end if;
  if v_email is not null then
    v_contacts := v_contacts || jsonb_build_object('type', 'email', 'value', v_email);
  end if;
  if v_mobile is null and v_other is null then
    w := w || 'no mobile number'::text;
  end if;

  -- Branch.
  v := core.import_value(r.raw, m, 'branch');
  if v is not null then
    v_branch := core.import_match_branch(v);
    if v_branch ? 'error' then
      e := e || (v_branch ->> 'error');
    else
      v_branch_id := (v_branch ->> 'id')::uuid;
    end if;
  elsif j.default_branch_id is not null then
    v_branch_id := j.default_branch_id;
  else
    e := e || 'branch is missing'::text;
  end if;

  -- Home address (current residence).
  v_place := core.import_match_place(array[
    core.import_value(r.raw, m, 'home_country'), core.import_value(r.raw, m, 'home_state'),
    core.import_value(r.raw, m, 'home_district'), core.import_value(r.raw, m, 'home_city'),
    core.import_value(r.raw, m, 'home_area')]);
  v_own := lower(replace(coalesce(core.import_value(r.raw, m, 'home_ownership'), 'unknown'), ' ', '_'));
  v_own := case
    when v_own in ('owned', 'own', 'self', 'પોતાનું') then 'owned'
    when v_own in ('rented', 'rent', 'on_rent', 'ભાડે') then 'rented'
    when v_own in ('family_owned', 'family', 'parents', 'કુટુંબનું') then 'family_owned'
    when v_own in ('other') then 'other'
    when v_own in ('unknown', '') then 'unknown'
  end;
  if v_place ? 'error' then
    e := e || ('home address: ' || (v_place ->> 'error'));
  elsif v_place is not null then
    if v_own is null then
      w := w || format('home ownership "%s" was not understood; saved as not known',
                       core.import_value(r.raw, m, 'home_ownership'));
      v_own := 'unknown';
    end if;
    v_home := jsonb_build_object(
      'geo_unit_id', v_place ->> 'id', 'house_ownership', v_own,
      'full_address', left(core.import_value(r.raw, m, 'home_address'), 500),
      'landmark', left(core.import_value(r.raw, m, 'home_landmark'), 200),
      'postal_code', left(core.import_value(r.raw, m, 'home_postal_code'), 12));
  elsif core.import_value(r.raw, m, 'home_address') is not null then
    e := e || 'home address has no city or village; add the place columns'::text;
  else
    w := w || 'no home address'::text;
  end if;

  -- Native (permanent) address.
  v_place := core.import_match_place(array[
    core.import_value(r.raw, m, 'native_country'), core.import_value(r.raw, m, 'native_state'),
    core.import_value(r.raw, m, 'native_district'), core.import_value(r.raw, m, 'native_city'),
    core.import_value(r.raw, m, 'native_area')]);
  if v_place ? 'error' then
    e := e || ('native place: ' || (v_place ->> 'error'));
  elsif v_place is not null then
    v_own := lower(replace(coalesce(core.import_value(r.raw, m, 'native_ownership'), 'unknown'), ' ', '_'));
    v_own := case
      when v_own in ('owned', 'own', 'self', 'પોતાનું') then 'owned'
      when v_own in ('rented', 'rent', 'on_rent', 'ભાડે') then 'rented'
      when v_own in ('family_owned', 'family', 'parents', 'કુટુંબનું') then 'family_owned'
      when v_own in ('other') then 'other'
      else 'unknown'
    end;
    v_native := jsonb_build_object(
      'geo_unit_id', v_place ->> 'id', 'house_ownership', v_own,
      'full_address', left(core.import_value(r.raw, m, 'native_address'), 500),
      'postal_code', left(core.import_value(r.raw, m, 'native_postal_code'), 12));
  end if;

  v_dev := jsonb_strip_nulls(jsonb_build_object(
    'first_name', v_first, 'middle_name', core.import_value(r.raw, m, 'middle_name'),
    'surname', v_surname, 'father_name', left(core.import_value(r.raw, m, 'father_name'), 120),
    'first_name_gu', core.import_value(r.raw, m, 'first_name_gu'),
    'middle_name_gu', core.import_value(r.raw, m, 'middle_name_gu'),
    'surname_gu', core.import_value(r.raw, m, 'surname_gu'),
    'gender', v_gender, 'date_of_birth', v_dob, 'blood_group', v_blood,
    'education', left(core.import_value(r.raw, m, 'education'), 200),
    'occupation', left(core.import_value(r.raw, m, 'occupation'), 200),
    'joined_sansthan_on', v_joined, 'notes', left(core.import_value(r.raw, m, 'notes'), 2000),
    'branch_id', v_branch_id)) || jsonb_build_object('contacts', v_contacts);

  r.errors := e;
  r.warnings := w;
  r.normalized := jsonb_build_object('devotee', v_dev, 'home', v_home, 'native', v_native);
  r.match_mobile := coalesce(v_mobile, v_other);
  r.match_name := case when v_first is not null and v_surname is not null and v_dob is not null
                       then lower(v_surname) || '|' || lower(v_first) || '|' || v_dob::text end;
  r.dup_devotee_ids := '{}';
  r.dup_row := null;
  r.state := case when cardinality(e) > 0 then 'invalid' else 'valid' end;
  return r;
end;
$$;

-- A first name reduced to how it sounds, without the endings bhai and ben,
-- so Mira and Meera, or Nilesh and Nileshbhai, match.
create or replace function core.import_name_sound(p text)
returns text
language sql
immutable
set search_path = extensions
as $$
  select dmetaphone(regexp_replace(lower(btrim(coalesce(p, ''))), '(bhai|ben|bahen|behen)$', ''));
$$;

-- Existing records this row may already be: same mobile, same name and
-- birth date, or the same surname, father's name and gender with a first
-- name that is spelt alike or sounds alike. Brothers with different names
-- do not match.
-- Searches every record, in scope or not, so nobody is added twice.
create or replace function core.import_find_duplicates(r core.import_row)
returns uuid[]
language sql
stable
security definer
set search_path = extensions
as $$
  select coalesce(array_agg(distinct d.id), '{}')
  from (
    select c.devotee_id as id
    from core.devotee_contact c
    where r.match_mobile is not null and c.value = r.match_mobile and c.contact_type = 'mobile'
    union
    select x.id
    from core.devotee x
    where r.match_name is not null
      and lower(x.surname) = split_part(r.match_name, '|', 1)
      and lower(x.first_name) = split_part(r.match_name, '|', 2)
      and x.date_of_birth = split_part(r.match_name, '|', 3)::date
    union
    select x.id
    from core.devotee x
    where nullif(r.normalized #>> '{devotee,father_name}', '') is not null
      and lower(x.surname) = lower(r.normalized #>> '{devotee,surname}')
      and lower(x.father_name) = lower(r.normalized #>> '{devotee,father_name}')
      and x.gender = r.normalized #>> '{devotee,gender}'
      and (similarity(lower(x.first_name), lower(r.normalized #>> '{devotee,first_name}')) >= 0.5
           or core.import_name_sound(x.first_name) = core.import_name_sound(r.normalized #>> '{devotee,first_name}'))
  ) d
  join core.devotee dv on dv.id = d.id
  where dv.record_status in ('active', 'pending', 'archived');
$$;

-- Short summary of a devotee for the duplicate list. Details only when the
-- caller may see the record.
create or replace function core.import_devotee_brief(p_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when core.devotee_in_scope(d.id) then jsonb_build_object(
      'id', d.id, 'in_scope', true,
      'name', concat_ws(' ', d.first_name, d.middle_name, d.surname),
      'father_name', d.father_name, 'date_of_birth', d.date_of_birth,
      'record_status', d.record_status,
      'mobile', (select c.value from core.devotee_contact c
                 where c.devotee_id = d.id and c.is_primary limit 1),
      'branch', (select b.name from core.devotee_branch_assignment a join core.branch b on b.id = a.branch_id
                 where a.devotee_id = d.id and a.valid_to is null limit 1))
    else jsonb_build_object('in_scope', false) end
  from core.devotee d where d.id = p_id;
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'core.import_fields()', 'core.import_value(jsonb, jsonb, text)', 'core.import_date(text)',
    'core.import_yes_no(text)', 'core.import_match_place(text[])', 'core.import_match_branch(text)',
    'core.import_require_job(uuid)', 'core.import_counts(uuid)', 'core.import_job_json(core.import_job)',
    'core.import_check_row(core.import_row, core.import_job)', 'core.import_find_duplicates(core.import_row)',
    'core.import_devotee_brief(uuid)', 'core.import_name_sound(text)']
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
end $$;

-- =============================================================================
-- API: saved mappings
-- =============================================================================

create or replace function public.import_template_list()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('import.run');
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'mapping', t.mapping)
                                    order by lower(t.name))
                   from core.import_template t), '[]'::jsonb);
end;
$$;

-- Save a mapping under a name; the same name replaces the old one.
create or replace function public.import_template_save(p_name text, p_mapping jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('import.run');
  if length(btrim(coalesce(p_name, ''))) not between 1 and 80 then
    raise exception 'give the mapping a name' using errcode = 'invalid_parameter_value';
  end if;
  if p_mapping is null or jsonb_typeof(p_mapping) <> 'object'
     or exists (select 1 from jsonb_object_keys(p_mapping) k where k <> all (core.import_fields())) then
    raise exception 'the mapping has an unknown field' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.import_template (name, mapping)
  values (btrim(p_name), p_mapping)
  on conflict (lower(btrim(name))) do update set mapping = excluded.mapping
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.import_template_delete(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('import.run');
  delete from core.import_template where id = p_id;
  if not found then
    raise exception 'mapping not found' using errcode = 'no_data_found';
  end if;
end;
$$;

-- =============================================================================
-- API: imports
-- =============================================================================

-- Start an import after the file was read on the phone.
create or replace function public.import_job_create(p jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_path text := nullif(btrim(p ->> 'file_path'), '');
  v_headers text[];
begin
  perform core.require_permission('import.run');
  perform core.require_permission('devotee.create');
  if coalesce(p ->> 'file_type', '') not in ('csv', 'xlsx') then
    raise exception 'choose a CSV or Excel (.xlsx) file' using errcode = 'invalid_parameter_value';
  end if;
  if v_path is not null and split_part(v_path, '/', 1) <> auth.uid()::text then
    raise exception 'the file must be in your own folder' using errcode = 'insufficient_privilege';
  end if;
  if jsonb_typeof(p -> 'headers') <> 'array' or jsonb_array_length(p -> 'headers') = 0 then
    raise exception 'the file has no column headings' using errcode = 'invalid_parameter_value';
  end if;
  select array_agg(btrim(h)) into v_headers from jsonb_array_elements_text(p -> 'headers') h;
  if coalesce((p ->> 'total_rows')::int, 0) < 1 then
    raise exception 'the file has no rows' using errcode = 'invalid_parameter_value';
  end if;
  if (p ->> 'total_rows')::int > 50000 then
    raise exception 'a file can have at most 50,000 rows; split it into smaller files'
      using errcode = 'invalid_parameter_value';
  end if;
  insert into core.import_job (file_name, file_path, file_type, headers, total_rows)
  values (left(coalesce(nullif(btrim(p ->> 'file_name'), ''), 'import'), 255), v_path,
          p ->> 'file_type', v_headers, (p ->> 'total_rows')::int)
  returning id into v_id;
  perform audit.log('import_started', 'core.import_job', v_id::text, null, null,
                    jsonb_build_object('file_name', p ->> 'file_name', 'rows', (p ->> 'total_rows')::int));
  return v_id;
end;
$$;

-- Imports, newest first: your own, or everyone's for someone who sees all areas.
create or replace function public.import_job_list(p_limit int default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('import.run');
  return coalesce((
    select jsonb_agg(core.import_job_json(j) || jsonb_build_object('mine', j.started_by = auth.uid())
                     order by j.created_at desc)
    from (select * from core.import_job j
          where j.started_by = auth.uid() or core.has_global_scope()
          order by j.created_at desc
          limit least(greatest(coalesce(p_limit, 50), 1), 200)) j), '[]'::jsonb);
end;
$$;

create or replace function public.import_job_get(p_job_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return core.import_job_json(core.import_require_job(p_job_id));
end;
$$;

-- Choose which heading feeds which field (and a branch for rows with none).
-- Changing it starts the checks again.
create or replace function public.import_job_set_mapping(p_job_id uuid, p_mapping jsonb, p_default_branch_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
  k text;
begin
  if j.status not in ('mapping', 'validating', 'ready') then
    raise exception 'this import can no longer be changed' using errcode = 'invalid_parameter_value';
  end if;
  if p_mapping is null or jsonb_typeof(p_mapping) <> 'object' then
    raise exception 'choose the columns' using errcode = 'invalid_parameter_value';
  end if;
  for k in select jsonb_object_keys(p_mapping) loop
    if k <> all (core.import_fields()) then
      raise exception 'unknown field %', k using errcode = 'invalid_parameter_value';
    end if;
    if not (p_mapping ->> k = any (j.headers)) then
      raise exception 'the file has no column "%"', p_mapping ->> k using errcode = 'invalid_parameter_value';
    end if;
  end loop;
  if not (p_mapping ? 'first_name' and p_mapping ? 'surname' and p_mapping ? 'gender') then
    raise exception 'choose the columns for first name, surname and gender' using errcode = 'invalid_parameter_value';
  end if;
  if not p_mapping ? 'branch' and p_default_branch_id is null then
    raise exception 'choose the branch column, or one branch for every row' using errcode = 'invalid_parameter_value';
  end if;
  if p_default_branch_id is not null then
    if not exists (select 1 from core.branch where id = p_default_branch_id and is_active) then
      raise exception 'branch not found or archived' using errcode = 'invalid_parameter_value';
    end if;
    if not core.branch_in_scope(p_default_branch_id) then
      raise exception 'that branch is outside your areas' using errcode = 'insufficient_privilege';
    end if;
  end if;
  update core.import_job
  set column_mapping = p_mapping, default_branch_id = p_default_branch_id, status = 'validating'
  where id = j.id returning * into j;
  update core.import_row
  set state = 'staged', normalized = null, errors = '{}', warnings = '{}', dup_devotee_ids = '{}',
      dup_row = null, match_mobile = null, match_name = null, decision = 'skip'
  where job_id = j.id and state <> 'staged';
  return core.import_job_json(j);
end;
$$;

-- Add a batch of rows: [{row_number, values: {heading: value}}]. Sending the
-- same rows again replaces them, so a dropped connection can resume.
create or replace function public.import_stage_batch(p_job_id uuid, p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
begin
  if j.status not in ('mapping', 'validating') then
    raise exception 'rows can only be added before the checks finish' using errcode = 'invalid_parameter_value';
  end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 1000 then
    raise exception 'send at most 1,000 rows at a time' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from jsonb_array_elements(p_rows) x
             where coalesce((x ->> 'row_number')::int, 0) not between 1 and j.total_rows
                or jsonb_typeof(x -> 'values') is distinct from 'object') then
    raise exception 'a row has no number or no values' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.import_row (job_id, row_number, raw)
  select j.id, (x ->> 'row_number')::int, x -> 'values'
  from jsonb_array_elements(p_rows) x
  on conflict (job_id, row_number) do update
    set raw = excluded.raw, state = 'staged', normalized = null, errors = '{}', warnings = '{}',
        dup_devotee_ids = '{}', dup_row = null, match_mobile = null, match_name = null, decision = 'skip';
  return core.import_counts(j.id);
end;
$$;

-- Check the next rows in file order. Call until `unchecked` is 0; the job is
-- then ready for the preview.
create or replace function public.import_validate(p_job_id uuid, p_limit int default 1000)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
  r core.import_row;
  v_dup int;
  v_left int;
begin
  if j.status <> 'validating' then
    raise exception 'choose the columns first' using errcode = 'invalid_parameter_value';
  end if;
  if (select count(*) from core.import_row where job_id = j.id) < j.total_rows then
    raise exception 'not all rows have been sent yet' using errcode = 'invalid_parameter_value';
  end if;
  for r in
    select * from core.import_row
    where job_id = j.id and state = 'staged'
    order by row_number
    limit least(greatest(coalesce(p_limit, 1000), 1), 2000)
  loop
    r := core.import_check_row(r, j);
    if r.state = 'valid' then
      -- The same person earlier in this file?
      select x.row_number into v_dup
      from core.import_row x
      where x.job_id = j.id and x.row_number < r.row_number and x.state in ('valid', 'duplicate')
        and ((r.match_mobile is not null and x.match_mobile = r.match_mobile)
          or (r.match_name is not null and x.match_name = r.match_name))
      order by x.row_number limit 1;
      r.dup_row := v_dup;
      r.dup_devotee_ids := core.import_find_duplicates(r);
      if v_dup is not null or cardinality(r.dup_devotee_ids) > 0 then
        r.state := 'duplicate';
      end if;
    end if;
    update core.import_row
    set normalized = r.normalized, errors = r.errors, warnings = r.warnings,
        dup_devotee_ids = r.dup_devotee_ids, dup_row = r.dup_row,
        match_mobile = r.match_mobile, match_name = r.match_name, state = r.state, decision = 'skip'
    where job_id = j.id and row_number = r.row_number;
  end loop;
  select count(*) into v_left from core.import_row where job_id = j.id and state = 'staged';
  if v_left = 0 then
    update core.import_job set status = 'ready' where id = j.id;
  end if;
  return core.import_counts(j.id);
end;
$$;

-- A page of rows for the preview: state is valid, invalid or duplicate.
create or replace function public.import_rows(p_job_id uuid, p_state text, p_offset int default 0, p_limit int default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
begin
  if p_state not in ('valid', 'invalid', 'duplicate', 'imported', 'skipped', 'failed') then
    raise exception 'unknown row group' using errcode = 'invalid_parameter_value';
  end if;
  return jsonb_build_object(
    'total', (select count(*) from core.import_row where job_id = j.id and state = p_state),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
        'row_number', r.row_number,
        'name', nullif(concat_ws(' ', r.normalized #>> '{devotee,first_name}',
                                 r.normalized #>> '{devotee,middle_name}',
                                 r.normalized #>> '{devotee,surname}'), ''),
        'father_name', r.normalized #>> '{devotee,father_name}',
        'date_of_birth', r.normalized #>> '{devotee,date_of_birth}',
        'mobile', r.match_mobile,
        'place', case when r.normalized #>> '{home,geo_unit_id}' is not null
                      then core.geo_full_name((r.normalized #>> '{home,geo_unit_id}')::uuid, false) end,
        'raw', r.raw,
        'errors', to_jsonb(r.errors), 'warnings', to_jsonb(r.warnings),
        'dup_row', r.dup_row,
        'duplicates', coalesce((select jsonb_agg(core.import_devotee_brief(d))
                                from unnest(r.dup_devotee_ids) d), '[]'::jsonb),
        'decision', r.decision, 'failure', r.failure, 'devotee_id', r.devotee_id)
        order by r.row_number)
      from (select * from core.import_row
            where job_id = j.id and state = p_state
            order by row_number
            offset greatest(coalesce(p_offset, 0), 0)
            limit least(greatest(coalesce(p_limit, 50), 1), 200)) r), '[]'::jsonb));
end;
$$;

-- Skip possible duplicates, or import them as new records anyway.
create or replace function public.import_decide(p_job_id uuid, p_row_numbers int[], p_decision text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
begin
  if j.status <> 'ready' then
    raise exception 'finish the checks first' using errcode = 'invalid_parameter_value';
  end if;
  if p_decision not in ('skip', 'import') then
    raise exception 'choose skip or import' using errcode = 'invalid_parameter_value';
  end if;
  update core.import_row set decision = p_decision
  where job_id = j.id and state = 'duplicate'
    and (p_row_numbers is null or row_number = any (p_row_numbers));
  return core.import_counts(j.id);
end;
$$;

-- Save the next rows as devotees. Each row saves on its own: a row that
-- fails is marked with the reason and the others carry on. Call until
-- `remaining` is 0.
create or replace function public.import_commit_batch(p_job_id uuid, p_limit int default 200)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
  r core.import_row;
  v_dev uuid;
  v_imported int := 0;
  v_failed int := 0;
  v_left int;
begin
  perform core.require_permission('devotee.create');
  if j.status = 'ready' then
    update core.import_job set status = 'importing' where id = j.id;
    perform audit.log('import_committing', 'core.import_job', j.id::text, null, null,
                      core.import_counts(j.id));
  elsif j.status <> 'importing' then
    raise exception 'this import is not ready to save' using errcode = 'invalid_parameter_value';
  end if;

  for r in
    select * from core.import_row
    where job_id = j.id and (state = 'valid' or (state = 'duplicate' and decision = 'import'))
    order by row_number
    limit least(greatest(coalesce(p_limit, 200), 1), 500)
  loop
    begin
      v_dev := public.devotee_create(r.normalized -> 'devotee');
      if jsonb_typeof(r.normalized -> 'home') = 'object' then
        perform core.address_insert(v_dev, 'current_residential', r.normalized -> 'home', current_date, 'Imported');
      end if;
      if jsonb_typeof(r.normalized -> 'native') = 'object' then
        perform core.address_insert(v_dev, 'permanent', r.normalized -> 'native', current_date, 'Imported');
      end if;
      perform audit.log('imported', 'core.devotee', v_dev::text, v_dev, null,
                        jsonb_build_object('import_job_id', j.id, 'row_number', r.row_number,
                                           'file_name', j.file_name));
      update core.import_row set state = 'imported', devotee_id = v_dev, failure = null
      where job_id = j.id and row_number = r.row_number;
      v_imported := v_imported + 1;
    exception when others then
      update core.import_row set state = 'failed', failure = sqlerrm
      where job_id = j.id and row_number = r.row_number;
      v_failed := v_failed + 1;
    end;
  end loop;

  select count(*) into v_left from core.import_row
  where job_id = j.id and (state = 'valid' or (state = 'duplicate' and decision = 'import'));
  if v_left = 0 then
    update core.import_row set state = 'skipped'
    where job_id = j.id and state = 'duplicate' and decision = 'skip';
    update core.import_job set status = 'done', finished_at = now() where id = j.id;
    perform audit.log('import_finished', 'core.import_job', j.id::text, null, null, core.import_counts(j.id));
  end if;
  return jsonb_build_object('imported', v_imported, 'failed', v_failed, 'remaining', v_left,
                            'counts', core.import_counts(j.id));
end;
$$;

-- Stop an import. Records already saved stay; nothing more is saved.
create or replace function public.import_job_cancel(p_job_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
begin
  if j.status in ('done', 'cancelled', 'failed') then
    raise exception 'this import has already ended' using errcode = 'invalid_parameter_value';
  end if;
  update core.import_job set status = 'cancelled', finished_at = now() where id = j.id;
  perform audit.log('import_cancelled', 'core.import_job', j.id::text, null, null, core.import_counts(j.id));
end;
$$;

-- Every row that was not saved, with the reason, for the failed-rows file.
create or replace function public.import_failed_rows(p_job_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  j core.import_job := core.import_require_job(p_job_id);
begin
  return jsonb_build_object(
    'headers', to_jsonb(j.headers),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
        'row_number', r.row_number, 'raw', r.raw,
        'reason', case r.state
          when 'invalid' then array_to_string(r.errors, '; ')
          when 'failed' then 'could not be saved: ' || coalesce(r.failure, 'unknown error')
          else case when r.dup_row is not null
                    then format('skipped: may be the same person as row %s', r.dup_row)
                    else 'skipped: may already be in the records' end
        end) order by r.row_number)
      from core.import_row r
      where r.job_id = j.id
        and (r.state in ('invalid', 'failed', 'skipped')
             or (j.status = 'cancelled' and r.state in ('valid', 'duplicate', 'staged')))), '[]'::jsonb));
end;
$$;

-- =============================================================================
-- Grants
-- =============================================================================
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.import_template_list()', 'public.import_template_save(text, jsonb)',
    'public.import_template_delete(uuid)', 'public.import_job_create(jsonb)',
    'public.import_job_list(int)', 'public.import_job_get(uuid)',
    'public.import_job_set_mapping(uuid, jsonb, uuid)', 'public.import_stage_batch(uuid, jsonb)',
    'public.import_validate(uuid, int)', 'public.import_rows(uuid, text, int, int)',
    'public.import_decide(uuid, int[], text)', 'public.import_commit_batch(uuid, int)',
    'public.import_job_cancel(uuid)', 'public.import_failed_rows(uuid)']
  loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
end $$;
