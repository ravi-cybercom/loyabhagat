-- =============================================================================
-- M4 · Devotee core: devotee record, contacts, languages, vehicles, branch
-- assignment with history, archive.
--
-- Who may see a devotee (BR-43, Q8 answered 17 Dec 2026: an editor works on
-- devotees whose home address or temporary address is inside their area).
-- Addresses arrive in M5, which replaces core.devotee_in_scope() to add both
-- address checks. Until then a devotee is inside an editor's area when the
-- devotee's current branch is one of the editor's branches. Admin and
-- Restricted Admin see everyone.
--
-- Clients never touch these tables; every read and write goes through the
-- SECURITY DEFINER functions at the end, which check permission and area.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Lookups
-- -----------------------------------------------------------------------------
create table core.contact_type (
  code      text primary key check (code ~ '^[a-z][a-z_]*$'),
  name      text not null,
  name_gu   text not null,
  is_phone  boolean not null,
  sort      smallint not null
);
insert into core.contact_type (code, name, name_gu, is_phone, sort) values
  ('mobile',   'Mobile',   'મોબાઇલ',  true,  1),
  ('landline', 'Landline', 'લેન્ડલાઇન', true,  2),
  ('email',    'Email',    'ઇમેઇલ',   false, 3);

create table core.language (
  code      text primary key check (code ~ '^[a-z][a-z_]*$'),
  name      text not null,
  name_gu   text not null,
  sort      smallint not null,
  is_active boolean not null default true
);
insert into core.language (code, name, name_gu, sort) values
  ('gu', 'Gujarati', 'ગુજરાતી', 1),
  ('hi', 'Hindi',    'હિન્દી',   2),
  ('en', 'English',  'અંગ્રેજી', 3),
  ('mr', 'Marathi',  'મરાઠી',   4),
  ('kfr', 'Kutchi',  'કચ્છી',   5),
  ('sd', 'Sindhi',   'સિંધી',   6);

-- -----------------------------------------------------------------------------
-- Devotee
-- -----------------------------------------------------------------------------
create sequence core.devotee_code_seq;

create table core.devotee (
  id                        uuid primary key default gen_random_uuid(),
  devotee_code              text not null unique
                              default 'LB-' || lpad(nextval('core.devotee_code_seq')::text, 6, '0'),
  first_name                text not null check (length(btrim(first_name)) between 1 and 80),
  middle_name               text check (middle_name is null or length(btrim(middle_name)) between 1 and 80),
  surname                   text not null check (length(btrim(surname)) between 1 and 80),
  first_name_gu             text,
  middle_name_gu            text,
  surname_gu                text,
  father_name               text,
  gender                    text not null check (gender in ('male', 'female')),
  date_of_birth             date check (date_of_birth is null or date_of_birth >= date '1900-01-01'),
  dob_is_approximate        boolean not null default false,
  education                 text,
  occupation                text,
  blood_group               text check (blood_group in ('A+','A-','B+','B-','AB+','AB-','O+','O-','unknown')),
  joined_sansthan_on        date,
  joined_through_devotee_id uuid references core.devotee (id),
  joined_through_text       text,
  notes                     text,
  life_status               text not null default 'alive' check (life_status in ('alive', 'deceased')),
  record_status             text not null default 'active'
                              check (record_status in ('pending', 'active', 'rejected', 'archived', 'merged')),
  archived_at               timestamptz,
  archive_reason            text,
  merged_into_id            uuid references core.devotee (id),
  search_text               text generated always as (
                              lower(coalesce(first_name, '') || ' ' || coalesce(middle_name, '') || ' ' ||
                                    coalesce(surname, '') || ' ' || coalesce(father_name, '') || ' ' ||
                                    coalesce(first_name_gu, '') || ' ' || coalesce(surname_gu, '') || ' ' ||
                                    devotee_code)) stored,
  created_at                timestamptz not null default now(),
  created_by                uuid default auth.uid(),
  updated_at                timestamptz not null default now(),
  updated_by                uuid,
  check (joined_through_devotee_id is null or joined_through_devotee_id <> id),
  check ((record_status = 'archived') = (archived_at is not null))
);

create index devotee_search_trgm on core.devotee using gin (search_text extensions.gin_trgm_ops);
create index devotee_name on core.devotee (lower(surname), lower(first_name));
create index devotee_status on core.devotee (record_status, life_status);

alter table core.app_user
  add constraint app_user_devotee_fk foreign key (devotee_id) references core.devotee (id);
create unique index app_user_one_per_devotee on core.app_user (devotee_id) where devotee_id is not null;

-- -----------------------------------------------------------------------------
-- Contacts, languages, vehicles
-- -----------------------------------------------------------------------------
create table core.devotee_contact (
  id                  uuid primary key default gen_random_uuid(),
  devotee_id          uuid not null references core.devotee (id),
  contact_type        text not null references core.contact_type (code),
  value               text not null,  -- E.164 for phones, lower case for email
  is_whatsapp         boolean not null default false,
  is_primary          boolean not null default false,
  verification_status text not null default 'unverified'
                        check (verification_status in ('unverified', 'verified', 'invalid')),
  verified_at         timestamptz,
  created_at          timestamptz not null default now(),
  created_by          uuid default auth.uid(),
  updated_at          timestamptz not null default now(),
  updated_by          uuid,
  check (not is_primary or contact_type = 'mobile'),
  check (not is_whatsapp or contact_type = 'mobile')
);
create unique index devotee_contact_one_primary on core.devotee_contact (devotee_id) where is_primary;
create unique index devotee_contact_unique_value on core.devotee_contact (devotee_id, contact_type, value);
create index devotee_contact_value on core.devotee_contact (value);

create table core.devotee_language (
  devotee_id  uuid not null references core.devotee (id),
  language    text not null references core.language (code),
  primary key (devotee_id, language)
);

create table core.devotee_vehicle (
  devotee_id   uuid not null references core.devotee (id),
  vehicle_type text not null check (vehicle_type in ('car', 'bike', 'other')),
  count        smallint not null check (count between 1 and 50),
  primary key (devotee_id, vehicle_type)
);

-- -----------------------------------------------------------------------------
-- Branch assignment with history: one open row per devotee
-- -----------------------------------------------------------------------------
create table core.devotee_branch_assignment (
  id          uuid primary key default gen_random_uuid(),
  devotee_id  uuid not null references core.devotee (id),
  branch_id   uuid not null references core.branch (id),
  valid_from  date not null default current_date,
  valid_to    date,
  reason      text,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid,
  check (valid_to is null or valid_to >= valid_from)
);
create unique index devotee_branch_one_open on core.devotee_branch_assignment (devotee_id) where valid_to is null;
create index devotee_branch_open_branch on core.devotee_branch_assignment (branch_id) where valid_to is null;

-- -----------------------------------------------------------------------------
-- Audit: core.devotee rows are logged against their own id as devotee_id
-- -----------------------------------------------------------------------------
create or replace function audit.tg_log_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old     jsonb;
  v_new     jsonb;
  v_diff    jsonb := '{}'::jsonb;
  v_key     text;
  v_skip    text[] := coalesce(tg_argv::text[], '{}') || array['updated_at', 'updated_by'];
  v_id      text;
  v_devotee uuid;
begin
  if tg_op in ('UPDATE', 'DELETE') then v_old := to_jsonb(old) - v_skip; end if;
  if tg_op in ('INSERT', 'UPDATE') then v_new := to_jsonb(new) - v_skip; end if;

  if tg_op = 'UPDATE' then
    for v_key in select jsonb_object_keys(v_new) loop
      if v_new -> v_key is distinct from v_old -> v_key then
        v_diff := v_diff || jsonb_build_object(v_key, jsonb_build_object('old', v_old -> v_key, 'new', v_new -> v_key));
      end if;
    end loop;
    if v_diff = '{}'::jsonb then
      return new;  -- nothing meaningful changed
    end if;
  elsif tg_op = 'INSERT' then
    v_diff := jsonb_build_object('new', v_new);
  else
    v_diff := jsonb_build_object('old', v_old);
  end if;

  v_id := coalesce(v_new ->> 'id', v_old ->> 'id');
  v_devotee := nullif(coalesce(v_new ->> 'devotee_id', v_old ->> 'devotee_id',
                               case when tg_table_schema = 'core' and tg_table_name = 'devotee' then v_id end), '')::uuid;

  insert into audit.audit_log (action, table_name, record_id, devotee_id, diff)
  values (lower(tg_op), tg_table_schema || '.' || tg_table_name, v_id, v_devotee, v_diff);

  return coalesce(new, old);
end;
$$;

-- -----------------------------------------------------------------------------
-- Triggers: updated_at/by, audit, no deletes of the record or its branch history
-- -----------------------------------------------------------------------------
create trigger devotee_set_updated         before update on core.devotee                   for each row execute function core.tg_set_updated();
create trigger devotee_contact_set_updated before update on core.devotee_contact           for each row execute function core.tg_set_updated();
create trigger devotee_branch_set_updated  before update on core.devotee_branch_assignment for each row execute function core.tg_set_updated();

create trigger devotee_audit         after insert or update or delete on core.devotee                   for each row execute function audit.tg_log_change('search_text');
create trigger devotee_contact_audit after insert or update or delete on core.devotee_contact           for each row execute function audit.tg_log_change();
create trigger devotee_language_audit after insert or update or delete on core.devotee_language         for each row execute function audit.tg_log_change();
create trigger devotee_vehicle_audit after insert or update or delete on core.devotee_vehicle           for each row execute function audit.tg_log_change();
create trigger devotee_branch_audit  after insert or update or delete on core.devotee_branch_assignment for each row execute function audit.tg_log_change();

-- Deleting a devotee is archive (BR-6); erasure (BR-40) will be its own
-- procedure that turns this guard off for one transaction.
create trigger devotee_no_delete        before delete on core.devotee                   for each row execute function core.tg_block_delete();
create trigger devotee_branch_no_delete before delete on core.devotee_branch_assignment for each row execute function core.tg_block_delete();

alter table core.contact_type               enable row level security;
alter table core.language                   enable row level security;
alter table core.devotee                    enable row level security;
alter table core.devotee_contact            enable row level security;
alter table core.devotee_language           enable row level security;
alter table core.devotee_vehicle            enable row level security;
alter table core.devotee_branch_assignment  enable row level security;

revoke all on core.contact_type, core.language, core.devotee, core.devotee_contact, core.devotee_language,
              core.devotee_vehicle, core.devotee_branch_assignment
  from public, anon, authenticated;
revoke all on sequence core.devotee_code_seq from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------

-- Phone number to E.164. Numbers without a country code are taken as Indian.
create or replace function core.normalize_phone(p_raw text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := regexp_replace(coalesce(p_raw, ''), '[\s().-]', '', 'g');
begin
  if v like '00%' then
    v := '+' || substr(v, 3);
  end if;
  if v !~ '^\+' then
    if v ~ '^0[1-9][0-9]{9}$' then
      v := '+91' || substr(v, 2);       -- 0 + 10 digits (mobile or STD code)
    elsif v ~ '^[6-9][0-9]{9}$' then
      v := '+91' || v;                  -- 10-digit Indian mobile
    elsif v ~ '^91[6-9][0-9]{9}$' then
      v := '+' || v;
    else
      v := 'x';
    end if;
  end if;
  if v !~ '^\+[1-9][0-9]{6,14}$' then
    raise exception 'not a valid phone number: %', p_raw using errcode = 'invalid_parameter_value';
  end if;
  return v;
end;
$$;
grant execute on function core.normalize_phone(text) to authenticated, service_role;

create or replace function core.devotee_full_name(p_first text, p_middle text, p_surname text)
returns text
language sql
immutable
set search_path = ''
as $$
  select nullif(concat_ws(' ', nullif(btrim(p_first), ''), nullif(btrim(p_middle), ''), nullif(btrim(p_surname), '')), '');
$$;

-- Is this devotee inside the signed-in user's areas? (Replaced in M5.)
create or replace function core.devotee_in_scope(p_devotee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_global_scope()
      or exists (select 1 from core.devotee_branch_assignment a
                 where a.devotee_id = p_devotee_id and a.valid_to is null
                   and core.branch_in_scope(a.branch_id));
$$;
grant execute on function core.devotee_in_scope(uuid) to authenticated, service_role;

-- Raise unless the caller holds p_permission and the devotee is in their area.
-- Archived and merged records also need devotee.archive.
create or replace function core.require_devotee_access(p_devotee_id uuid, p_permission text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  perform core.require_permission(p_permission);
  select record_status into v_status from core.devotee where id = p_devotee_id;
  if v_status is null or not core.devotee_in_scope(p_devotee_id)
     or (v_status in ('archived', 'merged') and not core.has_permission('devotee.archive')) then
    -- Same message whether the record is missing or outside the area, so
    -- nobody can probe for records they may not see.
    raise exception 'devotee not found' using errcode = 'no_data_found';
  end if;
end;
$$;
grant execute on function core.require_devotee_access(uuid, text) to authenticated, service_role;

-- Validate and write the personal fields present in p (a JSON object).
create or replace function core.devotee_check_personal(p jsonb, p_devotee_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_dob date;
  v_joined date;
begin
  if p ? 'first_name' and length(btrim(coalesce(p ->> 'first_name', ''))) = 0 then
    raise exception 'first name is required' using errcode = 'invalid_parameter_value';
  end if;
  if p ? 'surname' and length(btrim(coalesce(p ->> 'surname', ''))) = 0 then
    raise exception 'surname is required' using errcode = 'invalid_parameter_value';
  end if;
  if p ? 'gender' and coalesce(p ->> 'gender', '') not in ('male', 'female') then
    raise exception 'gender must be male or female' using errcode = 'invalid_parameter_value';
  end if;
  v_dob := nullif(p ->> 'date_of_birth', '')::date;
  if v_dob is not null and (v_dob > current_date or v_dob < date '1900-01-01') then
    raise exception 'date of birth is not valid' using errcode = 'invalid_parameter_value';
  end if;
  v_joined := nullif(p ->> 'joined_sansthan_on', '')::date;
  if v_joined is not null and v_joined > current_date then
    raise exception 'joining date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if nullif(p ->> 'joined_through_devotee_id', '') is not null then
    if (p ->> 'joined_through_devotee_id')::uuid = p_devotee_id then
      raise exception 'a devotee cannot have joined through themselves' using errcode = 'invalid_parameter_value';
    end if;
    if not exists (select 1 from core.devotee where id = (p ->> 'joined_through_devotee_id')::uuid) then
      raise exception 'the devotee they joined through was not found' using errcode = 'invalid_parameter_value';
    end if;
  end if;
  if nullif(p ->> 'blood_group', '') is not null
     and p ->> 'blood_group' not in ('A+','A-','B+','B-','AB+','AB-','O+','O-','unknown') then
    raise exception 'unknown blood group' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

-- Replace contacts, languages and vehicles for the keys present in p.
create or replace function core.devotee_write_lists(p_devotee_id uuid, p jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c jsonb;
  v_type text;
  v_value text;
  v_primary_count int := 0;
  v_rows jsonb := '[]'::jsonb;
begin
  if p ? 'contacts' then
    if jsonb_typeof(p -> 'contacts') <> 'array' then
      raise exception 'contacts must be a list' using errcode = 'invalid_parameter_value';
    end if;
    for c in select * from jsonb_array_elements(p -> 'contacts') loop
      v_type := c ->> 'type';
      if not exists (select 1 from core.contact_type t where t.code = v_type) then
        raise exception 'unknown contact type %', v_type using errcode = 'invalid_parameter_value';
      end if;
      if (select is_phone from core.contact_type where code = v_type) then
        v_value := core.normalize_phone(c ->> 'value');
      else
        v_value := lower(btrim(coalesce(c ->> 'value', '')));
        if v_value !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' then
          raise exception 'not a valid email: %', c ->> 'value' using errcode = 'invalid_parameter_value';
        end if;
      end if;
      if coalesce((c ->> 'is_primary')::boolean, false) then
        if v_type <> 'mobile' then
          raise exception 'only a mobile number can be the main number' using errcode = 'invalid_parameter_value';
        end if;
        v_primary_count := v_primary_count + 1;
      end if;
      v_rows := v_rows || jsonb_build_object(
        'type', v_type, 'value', v_value,
        'is_whatsapp', v_type = 'mobile' and coalesce((c ->> 'is_whatsapp')::boolean, false),
        'is_primary', coalesce((c ->> 'is_primary')::boolean, false));
    end loop;
    if v_primary_count > 1 then
      raise exception 'only one main mobile number is allowed' using errcode = 'invalid_parameter_value';
    end if;
    if (select count(*) from (select distinct r ->> 'type', r ->> 'value' from jsonb_array_elements(v_rows) r) x)
       <> jsonb_array_length(v_rows) then
      raise exception 'the same number or email is listed twice' using errcode = 'invalid_parameter_value';
    end if;

    -- Keep rows that stay (and their verification), drop the rest, add new.
    delete from core.devotee_contact d
    where d.devotee_id = p_devotee_id
      and not exists (select 1 from jsonb_array_elements(v_rows) r
                      where r ->> 'type' = d.contact_type and r ->> 'value' = d.value);
    update core.devotee_contact d set is_primary = false
    where d.devotee_id = p_devotee_id and d.is_primary;
    insert into core.devotee_contact (devotee_id, contact_type, value, is_whatsapp, is_primary)
    select p_devotee_id, r ->> 'type', r ->> 'value', (r ->> 'is_whatsapp')::boolean, (r ->> 'is_primary')::boolean
    from jsonb_array_elements(v_rows) r
    on conflict (devotee_id, contact_type, value) do update
      set is_whatsapp = excluded.is_whatsapp, is_primary = excluded.is_primary;
    -- A devotee with mobiles always has a main one: the first listed.
    if v_primary_count = 0 then
      update core.devotee_contact d set is_primary = true
      where d.devotee_id = p_devotee_id and d.contact_type = 'mobile'
        and d.value = (select r.v ->> 'value' from jsonb_array_elements(v_rows) with ordinality r(v, n)
                       where r.v ->> 'type' = 'mobile' order by n limit 1);
    end if;
  end if;

  if p ? 'languages' then
    if exists (select 1 from jsonb_array_elements_text(p -> 'languages') l
               where not exists (select 1 from core.language x where x.code = l)) then
      raise exception 'unknown language' using errcode = 'invalid_parameter_value';
    end if;
    delete from core.devotee_language d
    where d.devotee_id = p_devotee_id
      and d.language not in (select jsonb_array_elements_text(p -> 'languages'));
    insert into core.devotee_language (devotee_id, language)
    select distinct p_devotee_id, l from jsonb_array_elements_text(p -> 'languages') l
    on conflict do nothing;
  end if;

  if p ? 'vehicles' then
    delete from core.devotee_vehicle d
    where d.devotee_id = p_devotee_id
      and d.vehicle_type not in (select v ->> 'type' from jsonb_array_elements(p -> 'vehicles') v
                                 where coalesce((v ->> 'count')::int, 0) > 0);
    insert into core.devotee_vehicle (devotee_id, vehicle_type, count)
    select p_devotee_id, v ->> 'type', (v ->> 'count')::smallint
    from jsonb_array_elements(p -> 'vehicles') v
    where coalesce((v ->> 'count')::int, 0) > 0
    on conflict (devotee_id, vehicle_type) do update set count = excluded.count;
  end if;
end;
$$;

revoke execute on function core.devotee_check_personal(jsonb, uuid) from public, anon, authenticated;
revoke execute on function core.devotee_write_lists(uuid, jsonb)     from public, anon, authenticated;
revoke execute on function core.devotee_full_name(text, text, text)  from public, anon;

-- =============================================================================
-- API
-- =============================================================================
create or replace function public.language_list()
returns table (code text, name text, name_gu text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  return query select l.code, l.name, l.name_gu from core.language l where l.is_active order by l.sort;
end;
$$;

-- Paged search within the caller's areas. Deceased and archived records are
-- left out unless asked for (BR-23); archived needs devotee.archive.
create or replace function public.devotee_search(
  p_query text default null,
  p_branch_id uuid default null,
  p_include_deceased boolean default false,
  p_include_archived boolean default false,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (
  id uuid, devotee_code text, full_name text, full_name_gu text, father_name text,
  gender text, age integer, branch_id uuid, branch_name text, primary_mobile text,
  life_status text, record_status text, total_count bigint
)
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  v_q text := lower(btrim(coalesce(p_query, '')));
  v_digits text := regexp_replace(coalesce(p_query, ''), '[^0-9]', '', 'g');
  v_archived boolean := p_include_archived and core.has_permission('devotee.archive');
begin
  perform core.require_permission('devotee.read');
  return query
  with hits as (
    select d.*, a.branch_id as cur_branch
    from core.devotee d
    left join core.devotee_branch_assignment a on a.devotee_id = d.id and a.valid_to is null
    where (d.record_status = 'active' or (v_archived and d.record_status = 'archived'))
      and (p_include_deceased or d.life_status = 'alive')
      and (p_branch_id is null or a.branch_id = p_branch_id)
      and core.devotee_in_scope(d.id)
      and (v_q = ''
           or d.search_text like '%' || v_q || '%'
           or (length(v_digits) >= 4 and exists (
                 select 1 from core.devotee_contact c
                 where c.devotee_id = d.id and c.value like '%' || v_digits || '%')))
  )
  select h.id, h.devotee_code,
         core.devotee_full_name(h.first_name, h.middle_name, h.surname),
         core.devotee_full_name(h.first_name_gu, h.middle_name_gu, h.surname_gu),
         h.father_name, h.gender,
         date_part('year', age(h.date_of_birth))::int,
         h.cur_branch, b.name,
         (select c.value from core.devotee_contact c where c.devotee_id = h.id and c.is_primary),
         h.life_status, h.record_status,
         count(*) over ()
  from hits h
  left join core.branch b on b.id = h.cur_branch
  order by lower(h.surname), lower(h.first_name), h.devotee_code
  limit least(greatest(coalesce(p_limit, 50), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- Everything the profile screen needs, as one JSON object. A devotee user
-- with self.read can read their own record.
create or replace function public.devotee_get(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb;
  v_self boolean;
begin
  v_self := core.has_permission('self.read')
            and exists (select 1 from core.app_user u where u.id = auth.uid() and u.devotee_id = p_id);
  if not v_self then
    perform core.require_devotee_access(p_id, 'devotee.read');
  end if;

  select jsonb_build_object(
    'id', d.id,
    'devotee_code', d.devotee_code,
    'first_name', d.first_name, 'middle_name', d.middle_name, 'surname', d.surname,
    'first_name_gu', d.first_name_gu, 'middle_name_gu', d.middle_name_gu, 'surname_gu', d.surname_gu,
    'full_name', core.devotee_full_name(d.first_name, d.middle_name, d.surname),
    'full_name_gu', core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
    'father_name', d.father_name,
    'gender', d.gender,
    'date_of_birth', d.date_of_birth,
    'dob_is_approximate', d.dob_is_approximate,
    'age', date_part('year', age(d.date_of_birth))::int,
    'education', d.education,
    'occupation', d.occupation,
    'blood_group', d.blood_group,
    'joined_sansthan_on', d.joined_sansthan_on,
    'years_associated', date_part('year', age(d.joined_sansthan_on))::int,
    'joined_through_devotee_id', d.joined_through_devotee_id,
    'joined_through_name', (select core.devotee_full_name(j.first_name, j.middle_name, j.surname)
                            from core.devotee j where j.id = d.joined_through_devotee_id),
    'joined_through_text', d.joined_through_text,
    'notes', d.notes,
    'life_status', d.life_status,
    'record_status', d.record_status,
    'archived_at', d.archived_at,
    'archive_reason', d.archive_reason,
    'created_at', d.created_at,
    'updated_at', d.updated_at,
    'contacts', coalesce((select jsonb_agg(jsonb_build_object(
                   'id', c.id, 'type', c.contact_type, 'value', c.value, 'is_whatsapp', c.is_whatsapp,
                   'is_primary', c.is_primary, 'verification_status', c.verification_status)
                   order by c.is_primary desc, t.sort, c.created_at)
                 from core.devotee_contact c join core.contact_type t on t.code = c.contact_type
                 where c.devotee_id = d.id), '[]'::jsonb),
    'languages', coalesce((select jsonb_agg(l.language order by x.sort)
                  from core.devotee_language l join core.language x on x.code = l.language
                  where l.devotee_id = d.id), '[]'::jsonb),
    'vehicles', coalesce((select jsonb_agg(jsonb_build_object('type', v.vehicle_type, 'count', v.count)
                  order by v.vehicle_type)
                 from core.devotee_vehicle v where v.devotee_id = d.id), '[]'::jsonb),
    'branch', (select jsonb_build_object('assignment_id', a.id, 'branch_id', b.id, 'code', b.code,
                                         'name', b.name, 'name_gu', b.name_gu, 'valid_from', a.valid_from)
               from core.devotee_branch_assignment a join core.branch b on b.id = a.branch_id
               where a.devotee_id = d.id and a.valid_to is null),
    'branch_history', coalesce((select jsonb_agg(jsonb_build_object(
                         'assignment_id', a.id, 'branch_id', b.id, 'code', b.code, 'name', b.name,
                         'name_gu', b.name_gu, 'valid_from', a.valid_from, 'valid_to', a.valid_to,
                         'reason', a.reason)
                         order by a.valid_from desc, a.created_at desc)
                       from core.devotee_branch_assignment a join core.branch b on b.id = a.branch_id
                       where a.devotee_id = d.id), '[]'::jsonb),
    'can_edit', not v_self and core.has_permission('devotee.update') and core.devotee_in_scope(d.id),
    'can_archive', not v_self and core.has_permission('devotee.archive') and core.devotee_in_scope(d.id)
  )
  into v
  from core.devotee d
  where d.id = p_id;
  return v;
end;
$$;

-- Create a devotee with contacts, languages, vehicles and a branch.
-- The branch must be inside the caller's areas, so they keep access to the
-- record they just made.
create or replace function public.devotee_create(p jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid := gen_random_uuid();
  v_branch uuid := nullif(p ->> 'branch_id', '')::uuid;
begin
  perform core.require_permission('devotee.create');
  if v_branch is null then
    raise exception 'choose a branch' using errcode = 'invalid_parameter_value';
  end if;
  if not exists (select 1 from core.branch where id = v_branch and is_active) then
    raise exception 'branch not found or archived' using errcode = 'invalid_parameter_value';
  end if;
  if not core.branch_in_scope(v_branch) then
    raise exception 'that branch is outside your areas' using errcode = 'insufficient_privilege';
  end if;
  perform core.devotee_check_personal(p || jsonb_build_object(
    'first_name', coalesce(p ->> 'first_name', ''), 'surname', coalesce(p ->> 'surname', ''),
    'gender', coalesce(p ->> 'gender', '')), v_id);

  insert into core.devotee (
    id, first_name, middle_name, surname, first_name_gu, middle_name_gu, surname_gu, father_name, gender,
    date_of_birth, dob_is_approximate, education, occupation, blood_group, joined_sansthan_on,
    joined_through_devotee_id, joined_through_text, notes)
  values (
    v_id, btrim(p ->> 'first_name'), nullif(btrim(p ->> 'middle_name'), ''), btrim(p ->> 'surname'),
    nullif(btrim(p ->> 'first_name_gu'), ''), nullif(btrim(p ->> 'middle_name_gu'), ''),
    nullif(btrim(p ->> 'surname_gu'), ''), nullif(btrim(p ->> 'father_name'), ''), p ->> 'gender',
    nullif(p ->> 'date_of_birth', '')::date, coalesce((p ->> 'dob_is_approximate')::boolean, false),
    nullif(btrim(p ->> 'education'), ''), nullif(btrim(p ->> 'occupation'), ''),
    nullif(p ->> 'blood_group', ''), nullif(p ->> 'joined_sansthan_on', '')::date,
    nullif(p ->> 'joined_through_devotee_id', '')::uuid, nullif(btrim(p ->> 'joined_through_text'), ''),
    nullif(btrim(p ->> 'notes'), ''));

  insert into core.devotee_branch_assignment (devotee_id, branch_id, reason)
  values (v_id, v_branch, 'Added');

  perform core.devotee_write_lists(v_id, p);
  return v_id;
end;
$$;

-- Update the fields present in p. The branch changes only through
-- devotee_change_branch, so its history is kept.
create or replace function public.devotee_update(p_id uuid, p jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_id, 'devotee.update');
  if (select record_status from core.devotee where id = p_id) <> 'active' then
    raise exception 'restore the record before editing it' using errcode = 'invalid_parameter_value';
  end if;
  perform core.devotee_check_personal(p, p_id);

  update core.devotee d set
    first_name     = case when p ? 'first_name'     then btrim(p ->> 'first_name') else d.first_name end,
    middle_name    = case when p ? 'middle_name'    then nullif(btrim(p ->> 'middle_name'), '') else d.middle_name end,
    surname        = case when p ? 'surname'        then btrim(p ->> 'surname') else d.surname end,
    first_name_gu  = case when p ? 'first_name_gu'  then nullif(btrim(p ->> 'first_name_gu'), '') else d.first_name_gu end,
    middle_name_gu = case when p ? 'middle_name_gu' then nullif(btrim(p ->> 'middle_name_gu'), '') else d.middle_name_gu end,
    surname_gu     = case when p ? 'surname_gu'     then nullif(btrim(p ->> 'surname_gu'), '') else d.surname_gu end,
    father_name    = case when p ? 'father_name'    then nullif(btrim(p ->> 'father_name'), '') else d.father_name end,
    gender         = case when p ? 'gender'         then p ->> 'gender' else d.gender end,
    date_of_birth  = case when p ? 'date_of_birth'  then nullif(p ->> 'date_of_birth', '')::date else d.date_of_birth end,
    dob_is_approximate = case when p ? 'dob_is_approximate'
                              then coalesce((p ->> 'dob_is_approximate')::boolean, false) else d.dob_is_approximate end,
    education      = case when p ? 'education'      then nullif(btrim(p ->> 'education'), '') else d.education end,
    occupation     = case when p ? 'occupation'     then nullif(btrim(p ->> 'occupation'), '') else d.occupation end,
    blood_group    = case when p ? 'blood_group'    then nullif(p ->> 'blood_group', '') else d.blood_group end,
    joined_sansthan_on = case when p ? 'joined_sansthan_on'
                              then nullif(p ->> 'joined_sansthan_on', '')::date else d.joined_sansthan_on end,
    joined_through_devotee_id = case when p ? 'joined_through_devotee_id'
                              then nullif(p ->> 'joined_through_devotee_id', '')::uuid else d.joined_through_devotee_id end,
    joined_through_text = case when p ? 'joined_through_text'
                              then nullif(btrim(p ->> 'joined_through_text'), '') else d.joined_through_text end,
    notes          = case when p ? 'notes'          then nullif(btrim(p ->> 'notes'), '') else d.notes end
  where d.id = p_id;

  perform core.devotee_write_lists(p_id, p);
end;
$$;

-- Move a devotee to another branch: the open assignment is closed and a new
-- one opened (BR history rule). A reason is required.
create or replace function public.devotee_change_branch(
  p_id uuid,
  p_branch_id uuid,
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
  v_open core.devotee_branch_assignment%rowtype;
begin
  perform core.require_devotee_access(p_id, 'devotee.update');
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason for the change' using errcode = 'invalid_parameter_value';
  end if;
  if not exists (select 1 from core.branch where id = p_branch_id and is_active) then
    raise exception 'branch not found or archived' using errcode = 'invalid_parameter_value';
  end if;
  if not core.branch_in_scope(p_branch_id) then
    raise exception 'that branch is outside your areas' using errcode = 'insufficient_privilege';
  end if;
  if v_from > current_date then
    raise exception 'the change date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;

  select * into v_open from core.devotee_branch_assignment
  where devotee_id = p_id and valid_to is null
  for update;
  if found then
    if v_open.branch_id = p_branch_id then
      raise exception 'the devotee is already in this branch' using errcode = 'invalid_parameter_value';
    end if;
    if v_from < v_open.valid_from then
      raise exception 'the change date is before the current branch started' using errcode = 'invalid_parameter_value';
    end if;
    update core.devotee_branch_assignment set valid_to = v_from where id = v_open.id;
  end if;
  insert into core.devotee_branch_assignment (devotee_id, branch_id, valid_from, reason)
  values (p_id, p_branch_id, v_from, btrim(p_reason));
end;
$$;

-- Archive (the app's "delete", BR-6) and restore. Both need devotee.archive.
create or replace function public.devotee_archive(p_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_id, 'devotee.archive');
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason for archiving' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee
  set record_status = 'archived', archived_at = now(), archive_reason = btrim(p_reason)
  where id = p_id and record_status = 'active';
  if not found then
    raise exception 'only active records can be archived' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

create or replace function public.devotee_restore(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_id, 'devotee.archive');
  update core.devotee
  set record_status = 'active', archived_at = null, archive_reason = null
  where id = p_id and record_status = 'archived';
  if not found then
    raise exception 'only archived records can be restored' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

-- Branches the caller may put a devotee in (all for global users).
create or replace function public.my_branches()
returns table (id uuid, code text, name text, name_gu text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  return query
  select b.id, b.code, b.name, b.name_gu
  from core.branch b
  where b.is_active and core.branch_in_scope(b.id)
  order by b.name;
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
    'public.language_list()',
    'public.devotee_search(text, uuid, boolean, boolean, integer, integer)',
    'public.devotee_get(uuid)',
    'public.devotee_create(jsonb)',
    'public.devotee_update(uuid, jsonb)',
    'public.devotee_change_branch(uuid, uuid, text, date)',
    'public.devotee_archive(uuid, text)',
    'public.devotee_restore(uuid)',
    'public.my_branches()'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end;
$$;
