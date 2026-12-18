-- =============================================================================
-- M11: self-registration and change requests (REG-01..06, FAM-07, devotee
-- Home and My Family).
--
-- Everything a devotee asks for is a row in core.change_request, and staff
-- apply it through the same functions they use themselves, so devotees never
-- write to protected tables (design 3.10).
--
--   registration    someone who signed in asks to be added. Until a reviewer
--                   approves, nothing is created: no devotee record, no role,
--                   so the applicant sees nothing else (BR-3) and pending
--                   people never show in lists or counts. Approval either
--                   creates the record (branch and home address, BR-4) or
--                   links the sign-in to a record that already exists (the
--                   usual answer to a duplicate, BR-5), then gives the
--                   Devotee role.
--   profile_update  a devotee asks to change their own details, contacts,
--                   languages or home address. Gender is staff-only, because
--                   the photo rule depends on it.
--   family_link     "this person is my father": a reviewer finds the person
--                   and adds the relationship, which is then verified.
--
-- Status: pending -> approved | rejected | needs_correction (reviewer);
-- needs_correction -> pending (applicant sends it again); pending or
-- needs_correction -> withdrawn (applicant). Rows are never deleted.
--
-- Reviewers need registration.review or change_request.review and see only
-- requests in their areas: a registration by the place the applicant lives
-- or the branch they chose, a change by the devotee's own areas.
--
-- Working assumptions (planning report section 17):
--   Q10  a devotee sees family members linked to them by a current, verified
--        relationship entered by staff: name, relationship, gender, age,
--        life status and branch. No phone numbers, addresses or locations.
--   Q11  a devotee sees no family photos yet.
--   Q22  editors review only when an admin gives them registration.review or
--        change_request.review (already per user, as seeded in M1).
-- =============================================================================

alter table core.app_user
  add column consent_version text check (consent_version is null or length(btrim(consent_version)) between 1 and 40),
  add column consented_at timestamptz;

create table core.change_request (
  id            uuid primary key default gen_random_uuid(),
  request_type  text not null check (request_type in ('registration', 'profile_update', 'family_link')),
  user_id       uuid not null default auth.uid() references core.app_user (id),
  -- The devotee the request is about. Set on approval for a registration.
  devotee_id    uuid references core.devotee (id),
  -- Registration only: where the applicant lives and the branch they chose.
  geo_unit_id   uuid references core.geo_unit (id),
  branch_id     uuid references core.branch (id),
  proposed      jsonb not null check (jsonb_typeof(proposed) = 'object'),
  status        text not null default 'pending'
                  check (status in ('pending', 'needs_correction', 'approved', 'rejected', 'withdrawn')),
  review_note   text check (review_note is null or length(btrim(review_note)) between 1 and 1000),
  reviewed_by   uuid,
  reviewed_at   timestamptz,
  -- What approval did, for example {"devotee_id": ..., "linked": true}.
  result        jsonb,
  submitted_at  timestamptz not null default clock_timestamp(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  updated_by    uuid,
  check ((request_type = 'registration') = (geo_unit_id is not null)),
  check (request_type = 'registration' or devotee_id is not null),
  check (request_type = 'registration' or branch_id is null),
  check ((status in ('approved', 'rejected', 'needs_correction')) = (reviewed_at is not null))
);
create unique index change_request_one_open_registration on core.change_request (user_id)
  where request_type = 'registration' and status in ('pending', 'needs_correction');
create unique index change_request_one_open_profile on core.change_request (devotee_id)
  where request_type = 'profile_update' and status in ('pending', 'needs_correction');
create index change_request_queue on core.change_request (request_type, status, submitted_at);
create index change_request_user on core.change_request (user_id, submitted_at desc);
create index change_request_devotee on core.change_request (devotee_id) where devotee_id is not null;

create trigger change_request_set_updated before update on core.change_request
  for each row execute function core.tg_set_updated();
create trigger change_request_audit after insert or update or delete on core.change_request
  for each row execute function audit.tg_log_change();
create trigger change_request_block_delete before delete on core.change_request
  for each row execute function core.tg_block_delete();

alter table core.change_request enable row level security;
revoke all on core.change_request from public, anon, authenticated;

-- =============================================================================
-- Checking what applicants send
-- =============================================================================

-- Personal fields a devotee may ask to change (not gender, see above).
create or replace function core.request_personal_keys()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array['first_name', 'middle_name', 'surname', 'first_name_gu', 'middle_name_gu', 'surname_gu',
               'father_name', 'date_of_birth', 'dob_is_approximate', 'education', 'occupation', 'blood_group'];
$$;

-- Check a list of contacts and return it normalized: phone numbers in
-- +<country><number> form, emails in lower case, one main mobile at most.
create or replace function core.contacts_normalize(p_contacts jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c jsonb;
  v_type text;
  v_value text;
  v_primary int := 0;
  v_rows jsonb := '[]'::jsonb;
begin
  if p_contacts is null or jsonb_typeof(p_contacts) <> 'array' then
    raise exception 'contacts must be a list' using errcode = 'invalid_parameter_value';
  end if;
  if jsonb_array_length(p_contacts) > 20 then
    raise exception 'too many contacts' using errcode = 'invalid_parameter_value';
  end if;
  for c in select * from jsonb_array_elements(p_contacts) loop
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
      v_primary := v_primary + 1;
    end if;
    v_rows := v_rows || jsonb_build_object(
      'type', v_type, 'value', v_value,
      'is_whatsapp', v_type = 'mobile' and coalesce((c ->> 'is_whatsapp')::boolean, false),
      'is_primary', coalesce((c ->> 'is_primary')::boolean, false));
  end loop;
  if v_primary > 1 then
    raise exception 'only one main mobile number is allowed' using errcode = 'invalid_parameter_value';
  end if;
  if (select count(*) from (select distinct r ->> 'type', r ->> 'value' from jsonb_array_elements(v_rows) r) x)
     <> jsonb_array_length(v_rows) then
    raise exception 'the same number or email is listed twice' using errcode = 'invalid_parameter_value';
  end if;
  return v_rows;
end;
$$;

-- Check a list of language codes.
create or replace function core.languages_check(p_languages jsonb)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_languages is null or jsonb_typeof(p_languages) <> 'array' then
    raise exception 'languages must be a list' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from jsonb_array_elements(p_languages) l
             where jsonb_typeof(l) <> 'string'
                or not exists (select 1 from core.language x where x.code = l #>> '{}')) then
    raise exception 'unknown language' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

-- Check the home address part of a request and return it with only the
-- fields an address takes.
create or replace function core.request_address(p jsonb, p_need_place boolean)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'the home address is missing' using errcode = 'invalid_parameter_value';
  end if;
  v := jsonb_strip_nulls(jsonb_build_object(
    'geo_unit_id', nullif(p ->> 'geo_unit_id', ''),
    'house_ownership', nullif(p ->> 'house_ownership', ''),
    'full_address', nullif(btrim(p ->> 'full_address'), ''),
    'landmark', nullif(btrim(p ->> 'landmark'), ''),
    'postal_code', nullif(upper(btrim(p ->> 'postal_code')), '')));
  if p_need_place and not v ? 'geo_unit_id' then
    raise exception 'choose the place where you live' using errcode = 'invalid_parameter_value';
  end if;
  perform core.address_check(v, 'current_residential');
  if coalesce(v ->> 'house_ownership', '') not in ('owned', 'rented', 'family_owned', 'other', 'unknown') then
    raise exception 'say whether the home is owned or rented' using errcode = 'invalid_parameter_value';
  end if;
  if length(coalesce(v ->> 'full_address', '')) > 500 or length(coalesce(v ->> 'landmark', '')) > 200 then
    raise exception 'the address is too long' using errcode = 'invalid_parameter_value';
  end if;
  if v ? 'postal_code' and v ->> 'postal_code' !~ '^[A-Za-z0-9][A-Za-z0-9 -]{1,10}[A-Za-z0-9]$' then
    raise exception 'the PIN code is not valid' using errcode = 'invalid_parameter_value';
  end if;
  return v;
end;
$$;

-- Check a registration and return what is kept: personal fields, contacts
-- (a mobile number is required), languages, the home address details and a
-- note about family for the reviewer.
create or replace function core.registration_check(p jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb := '{}'::jsonb;
  k text;
  v_contacts jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'the registration is empty' using errcode = 'invalid_parameter_value';
  end if;
  for k in select jsonb_object_keys(p) loop
    if k <> all (core.request_personal_keys() || array['gender', 'contacts', 'languages', 'address', 'family_note']) then
      raise exception 'unknown field %', k using errcode = 'invalid_parameter_value';
    end if;
  end loop;
  perform core.devotee_check_personal(p || jsonb_build_object(
    'first_name', coalesce(p ->> 'first_name', ''), 'surname', coalesce(p ->> 'surname', ''),
    'gender', coalesce(p ->> 'gender', '')), null);
  foreach k in array core.request_personal_keys() || array['gender'] loop
    if p ? k and jsonb_typeof(p -> k) <> 'null' then
      v := v || jsonb_build_object(k, case when jsonb_typeof(p -> k) = 'string' then to_jsonb(btrim(p ->> k)) else p -> k end);
    end if;
  end loop;
  v_contacts := core.contacts_normalize(coalesce(p -> 'contacts', '[]'::jsonb));
  if not exists (select 1 from jsonb_array_elements(v_contacts) c where c ->> 'type' = 'mobile') then
    raise exception 'give a mobile number' using errcode = 'invalid_parameter_value';
  end if;
  v := v || jsonb_build_object('contacts', v_contacts);
  if p ? 'languages' then
    perform core.languages_check(p -> 'languages');
    v := v || jsonb_build_object('languages', p -> 'languages');
  end if;
  v := v || jsonb_build_object('address', core.request_address(
    coalesce(p -> 'address', '{}'::jsonb) - 'geo_unit_id', false));
  if nullif(btrim(p ->> 'family_note'), '') is not null then
    if length(btrim(p ->> 'family_note')) > 500 then
      raise exception 'the note about your family is too long' using errcode = 'invalid_parameter_value';
    end if;
    v := v || jsonb_build_object('family_note', btrim(p ->> 'family_note'));
  end if;
  return v;
end;
$$;

-- A registration is in the reviewer's areas when the applicant lives there
-- or chose one of the reviewer's branches.
create or replace function core.registration_in_scope(p_geo_unit_id uuid, p_branch_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_global_scope()
      or core.geo_in_scope(p_geo_unit_id)
      or (p_branch_id is not null and core.branch_in_scope(p_branch_id));
$$;

-- Devotees who may be the same person as a registration or the relative in
-- a family link: the same mobile number, or the same surname with a close
-- first name. Only records in the caller's areas are listed.
create or replace function core.request_matches(
  p_first text, p_surname text, p_dob date, p_phones text[], p_exclude uuid
)
returns table (devotee_id uuid, score int, reasons text[])
language sql
stable
security definer
set search_path = extensions
as $$
  with cand as (
    select c.devotee_id, 'phone' reason
    from core.devotee_contact c
    where c.value = any (coalesce(p_phones, '{}'))
    union
    select d.id, 'name'
    from core.devotee d
    where p_surname is not null and lower(d.surname) = lower(btrim(p_surname))
      and (lower(d.first_name) = lower(btrim(p_first))
           or similarity(lower(d.first_name), lower(btrim(p_first))) >= 0.5)
    union
    select d.id, 'date_of_birth'
    from core.devotee d
    where p_dob is not null and d.date_of_birth = p_dob
      and p_surname is not null and lower(d.surname) = lower(btrim(p_surname))
  )
  select c.devotee_id,
         sum(case c.reason when 'phone' then 3 when 'name' then 2 else 1 end)::int,
         array_agg(c.reason order by c.reason)
  from cand c
  join core.devotee d on d.id = c.devotee_id
  where d.record_status = 'active'
    and (p_exclude is null or d.id <> p_exclude)
  group by c.devotee_id;
$$;

-- One matching devotee as the review screens show them.
create or replace function core.request_match_row(p_devotee_id uuid, p_score int, p_reasons text[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', d.id,
    'devotee_code', d.devotee_code,
    'full_name', core.devotee_full_name(d.first_name, d.middle_name, d.surname),
    'full_name_gu', core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
    'father_name', d.father_name,
    'gender', d.gender,
    'age', date_part('year', age(d.date_of_birth))::int,
    'life_status', d.life_status,
    'branch_name', (select b.name from core.devotee_branch_assignment a join core.branch b on b.id = a.branch_id
                    where a.devotee_id = d.id and a.valid_to is null),
    'primary_mobile', (select c.value from core.devotee_contact c
                       where c.devotee_id = d.id and c.is_primary limit 1),
    'has_sign_in', exists (select 1 from core.app_user u where u.devotee_id = d.id),
    'score', p_score,
    'reasons', to_jsonb(p_reasons))
  from core.devotee d
  where d.id = p_devotee_id;
$$;

-- The signed-in user's own devotee record, or an error.
create or replace function core.my_devotee_id()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v uuid;
begin
  perform core.require_active_user();
  select u.devotee_id into v from core.app_user u where u.id = auth.uid();
  if v is null or not exists (select 1 from core.devotee d where d.id = v and d.record_status = 'active') then
    raise exception 'your account is not linked to an active devotee record' using errcode = 'insufficient_privilege';
  end if;
  return v;
end;
$$;

-- A request as its sender sees it. Staff notes stay off; the reviewer's
-- message to them is review_note.
create or replace function core.request_for_sender(r core.change_request)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', r.id,
    'request_type', r.request_type,
    'status', r.status,
    'proposed', r.proposed,
    'review_note', r.review_note,
    'submitted_at', r.submitted_at,
    'reviewed_at', r.reviewed_at,
    'geo_unit_id', r.geo_unit_id,
    'place', core.geo_full_name(r.geo_unit_id, false),
    'place_gu', core.geo_full_name(r.geo_unit_id, true),
    'branch_id', r.branch_id,
    'branch_name', (select b.name from core.branch b where b.id = r.branch_id),
    'branch_name_gu', (select b.name_gu from core.branch b where b.id = r.branch_id),
    'relationship', (select jsonb_build_object('id', k.id, 'code', k.code, 'label_en', k.label_en, 'label_gu', k.label_gu)
                     from core.relationship_type k
                     where r.request_type = 'family_link'
                       and k.id = nullif(r.proposed ->> 'relationship_type_id', '')::uuid));
$$;

-- =============================================================================
-- API: registration (any signed-in user without a devotee record)
-- =============================================================================

-- Branches anyone signing up may choose from, by name.
create or replace function public.registration_branches()
returns table (id uuid, code text, name text, name_gu text)
language sql
stable
security definer
set search_path = ''
as $$
  select b.id, b.code, b.name, b.name_gu
  from core.branch b
  where b.is_active and core.is_active_user()
  order by b.name;
$$;

-- The caller's latest registration, or null.
create or replace function public.my_registration()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r core.change_request;
begin
  perform core.require_active_user();
  select * into r from core.change_request c
  where c.user_id = auth.uid() and c.request_type = 'registration'
  order by c.submitted_at desc, c.created_at desc
  limit 1;
  if not found then
    return null;
  end if;
  return core.request_for_sender(r);
end;
$$;

-- Send (or send again) a registration. p holds the personal fields,
-- contacts, languages, address (house_ownership, full_address, landmark,
-- postal_code) and family_note; p_geo_unit_id is where they live and
-- p_branch_id the branch they go to, if they know it. Consent is required.
create or replace function public.registration_submit(
  p jsonb, p_geo_unit_id uuid, p_branch_id uuid, p_consent_version text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v jsonb;
  v_id uuid;
begin
  perform core.require_active_user();
  if (select devotee_id from core.app_user where id = auth.uid()) is not null then
    raise exception 'your account is already linked to a devotee record' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_consent_version, ''))) not between 1 and 40 then
    raise exception 'please agree to how your details are used' using errcode = 'invalid_parameter_value';
  end if;
  if p_geo_unit_id is null or not exists (select 1 from core.geo_unit where id = p_geo_unit_id and is_active) then
    raise exception 'choose the place where you live' using errcode = 'invalid_parameter_value';
  end if;
  if p_branch_id is not null and not exists (select 1 from core.branch where id = p_branch_id and is_active) then
    raise exception 'branch not found' using errcode = 'invalid_parameter_value';
  end if;
  v := core.registration_check(p);

  update core.change_request c
  set proposed = v, geo_unit_id = p_geo_unit_id, branch_id = p_branch_id,
      status = 'pending', submitted_at = clock_timestamp(), reviewed_by = null, reviewed_at = null
  where c.user_id = auth.uid() and c.request_type = 'registration'
    and c.status in ('pending', 'needs_correction')
  returning c.id into v_id;
  if v_id is null then
    insert into core.change_request (request_type, user_id, geo_unit_id, branch_id, proposed)
    values ('registration', auth.uid(), p_geo_unit_id, p_branch_id, v)
    returning id into v_id;
  end if;

  update core.app_user u
  set consent_version = btrim(p_consent_version), consented_at = now(),
      display_name = coalesce(u.display_name, core.devotee_full_name(v ->> 'first_name', v ->> 'middle_name', v ->> 'surname'))
  where u.id = auth.uid();
  return v_id;
end;
$$;

-- Take back the caller's open registration.
create or replace function public.registration_withdraw()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  update core.change_request c set status = 'withdrawn', reviewed_at = null
  where c.user_id = auth.uid() and c.request_type = 'registration'
    and c.status in ('pending', 'needs_correction');
  if not found then
    raise exception 'there is no registration waiting' using errcode = 'P0002';
  end if;
end;
$$;

-- =============================================================================
-- API: reviewing registrations (registration.review, in the reviewer's areas)
-- =============================================================================

create or replace function public.registration_list(
  p_status text default 'pending', p_limit integer default 50, p_offset integer default 0
)
returns table (
  id uuid, full_name text, gender text, age integer, place text, place_gu text,
  branch_name text, primary_mobile text, status text, submitted_at timestamptz, total_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('registration.review');
  if p_status is null or p_status not in ('pending', 'needs_correction', 'approved', 'rejected', 'withdrawn') then
    raise exception 'unknown status' using errcode = 'invalid_parameter_value';
  end if;
  return query
  select c.id,
         core.devotee_full_name(c.proposed ->> 'first_name', c.proposed ->> 'middle_name', c.proposed ->> 'surname'),
         c.proposed ->> 'gender',
         date_part('year', age(nullif(c.proposed ->> 'date_of_birth', '')::date))::int,
         core.geo_full_name(c.geo_unit_id, false),
         core.geo_full_name(c.geo_unit_id, true),
         (select b.name from core.branch b where b.id = c.branch_id),
         (select e ->> 'value' from jsonb_array_elements(c.proposed -> 'contacts') e
          where e ->> 'type' = 'mobile' order by (e ->> 'is_primary')::boolean desc limit 1),
         c.status, c.submitted_at,
         count(*) over ()
  from core.change_request c
  where c.request_type = 'registration' and c.status = p_status
    and core.registration_in_scope(c.geo_unit_id, c.branch_id)
  order by c.submitted_at, c.id
  limit least(greatest(coalesce(p_limit, 50), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- One registration with possible duplicates. outside_matches counts strong
-- matches (same mobile, or same first name and surname) that are outside the
-- reviewer's areas, so they know to ask someone who can see them.
create or replace function public.registration_get(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r core.change_request;
  v_phones text[];
  v_matches jsonb;
  v_outside int;
begin
  perform core.require_permission('registration.review');
  select * into r from core.change_request c where c.id = p_id and c.request_type = 'registration';
  if not found or not core.registration_in_scope(r.geo_unit_id, r.branch_id) then
    raise exception 'registration not found' using errcode = 'no_data_found';
  end if;
  select array_agg(e ->> 'value') into v_phones
  from jsonb_array_elements(r.proposed -> 'contacts') e
  where (select is_phone from core.contact_type t where t.code = e ->> 'type');

  select coalesce(jsonb_agg(core.request_match_row(m.devotee_id, m.score, m.reasons)
                            order by m.score desc, m.devotee_id), '[]'::jsonb),
         0
  into v_matches, v_outside
  from core.request_matches(r.proposed ->> 'first_name', r.proposed ->> 'surname',
                            nullif(r.proposed ->> 'date_of_birth', '')::date, v_phones, null) m
  where core.devotee_in_scope(m.devotee_id);

  select count(*) into v_outside
  from core.request_matches(r.proposed ->> 'first_name', r.proposed ->> 'surname',
                            nullif(r.proposed ->> 'date_of_birth', '')::date, v_phones, null) m
  where not core.devotee_in_scope(m.devotee_id)
    and ('phone' = any (m.reasons)
         or exists (select 1 from core.devotee d where d.id = m.devotee_id
                    and lower(d.first_name) = lower(r.proposed ->> 'first_name')
                    and lower(d.surname) = lower(r.proposed ->> 'surname')));

  return core.request_for_sender(r) || jsonb_build_object(
    'user_id', r.user_id,
    'email', (select u.email from auth.users u where u.id = r.user_id),
    'consent_version', (select a.consent_version from core.app_user a where a.id = r.user_id),
    'consented_at', (select a.consented_at from core.app_user a where a.id = r.user_id),
    'devotee_id', r.devotee_id,
    'reviewed_by_name', (select a.display_name from core.app_user a where a.id = r.reviewed_by),
    'result', r.result,
    'matches', v_matches,
    'outside_matches', v_outside,
    'can_review', r.status in ('pending', 'needs_correction'));
end;
$$;

-- Review a registration. p_action:
--   approve  p.duplicates_checked must be true (BR-4). Either p.devotee_id
--            links the sign-in to an existing record in the reviewer's areas
--            that has no sign-in yet, or a new record is made with
--            p.branch_id (default: the branch the applicant chose) and the
--            home address. Optionally p.family_id (+ p.membership_type) adds
--            them to a family, and p.relative_id + p.relationship_type_id
--            records "the relative is the <type> of the applicant".
--   correct  sends it back with p.note saying what to fix.
--   reject   closes it with p.note as the reason.
create or replace function public.registration_review(p_id uuid, p_action text, p jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.change_request;
  v_note text := nullif(btrim(coalesce(p ->> 'note', '')), '');
  v_dev uuid := nullif(p ->> 'devotee_id', '')::uuid;
  v_linked boolean := v_dev is not null;
  v_branch uuid;
  v_role smallint;
begin
  perform core.require_active_user();
  perform core.require_permission('registration.review');
  select * into r from core.change_request c where c.id = p_id and c.request_type = 'registration' for update;
  if not found or not core.registration_in_scope(r.geo_unit_id, r.branch_id) then
    raise exception 'registration not found' using errcode = 'no_data_found';
  end if;
  if v_note is not null and length(v_note) > 1000 then
    raise exception 'the note is too long' using errcode = 'invalid_parameter_value';
  end if;

  if p_action in ('correct', 'reject') then
    if r.status not in ('pending', 'needs_correction') or (p_action = 'correct' and r.status <> 'pending') then
      raise exception 'this registration is not waiting for review' using errcode = 'invalid_parameter_value';
    end if;
    if v_note is null then
      raise exception 'write a note for the applicant' using errcode = 'invalid_parameter_value';
    end if;
    update core.change_request
    set status = case p_action when 'correct' then 'needs_correction' else 'rejected' end,
        review_note = v_note, reviewed_by = auth.uid(), reviewed_at = now()
    where id = r.id;
    return jsonb_build_object('status', case p_action when 'correct' then 'needs_correction' else 'rejected' end);
  end if;

  if p_action is distinct from 'approve' then
    raise exception 'unknown action' using errcode = 'invalid_parameter_value';
  end if;
  if r.status <> 'pending' then
    raise exception 'this registration is not waiting for review' using errcode = 'invalid_parameter_value';
  end if;
  if coalesce((p ->> 'duplicates_checked')::boolean, false) is not true then
    raise exception 'check the possible duplicates first' using errcode = 'invalid_parameter_value';
  end if;
  if (select devotee_id from core.app_user where id = r.user_id) is not null then
    raise exception 'this person is already linked to a devotee record' using errcode = 'unique_violation';
  end if;

  if v_linked then
    perform core.require_devotee_access(v_dev, 'devotee.update');
    if (select record_status from core.devotee where id = v_dev) <> 'active' then
      raise exception 'only an active record can be linked' using errcode = 'invalid_parameter_value';
    end if;
    if exists (select 1 from core.app_user u where u.devotee_id = v_dev) then
      raise exception 'this devotee record already has a sign-in' using errcode = 'unique_violation';
    end if;
  else
    v_branch := coalesce(nullif(p ->> 'branch_id', '')::uuid, r.branch_id);
    if v_branch is null then
      raise exception 'choose a branch' using errcode = 'invalid_parameter_value';
    end if;
    v_dev := public.devotee_create(
      (r.proposed - 'address' - 'family_note') || jsonb_build_object('branch_id', v_branch));
    perform public.devotee_address_add(v_dev,
      (r.proposed -> 'address') || jsonb_build_object(
        'address_type', 'current_residential', 'geo_unit_id', r.geo_unit_id));
  end if;

  if nullif(p ->> 'family_id', '') is not null then
    perform public.family_add_member((p ->> 'family_id')::uuid, v_dev,
                                     coalesce(nullif(p ->> 'membership_type', ''), 'birth'));
  end if;
  if nullif(p ->> 'relative_id', '') is not null then
    perform public.devotee_add_relationship((p ->> 'relative_id')::uuid,
                                            nullif(p ->> 'relationship_type_id', '')::uuid, v_dev);
  end if;

  update core.app_user set devotee_id = v_dev where id = r.user_id;
  select id into v_role from core.role where code = 'devotee';
  insert into core.user_role (user_id, role_id, assigned_by)
  values (r.user_id, v_role, auth.uid())
  on conflict do nothing;

  update core.change_request
  set status = 'approved', devotee_id = v_dev, review_note = v_note,
      reviewed_by = auth.uid(), reviewed_at = now(),
      result = jsonb_build_object('devotee_id', v_dev, 'linked', v_linked)
  where id = r.id;
  return jsonb_build_object('status', 'approved', 'devotee_id', v_dev, 'linked', v_linked);
end;
$$;

-- =============================================================================
-- API: a devotee's own record, family and requests
-- =============================================================================

-- The devotee's own record (as devotee_get shows it, without staff notes),
-- current addresses without map points, and families.
create or replace function public.my_profile()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('self.read');
  v_id := core.my_devotee_id();
  return jsonb_build_object(
    'devotee', public.devotee_get(v_id) - 'notes' - 'can_edit' - 'can_archive',
    'addresses', coalesce((select jsonb_agg(jsonb_build_object(
                    'id', a.id, 'address_type', a.address_type, 'house_ownership', a.house_ownership,
                    'geo_unit_id', a.geo_unit_id,
                    'place', core.geo_full_name(a.geo_unit_id, false),
                    'place_gu', core.geo_full_name(a.geo_unit_id, true),
                    'full_address', a.full_address, 'landmark', a.landmark, 'postal_code', a.postal_code,
                    'valid_from', a.valid_from)
                    order by array_position(array['current_residential', 'temporary', 'permanent', 'business'],
                                            a.address_type), a.valid_from desc)
                  from core.devotee_address a
                  where a.devotee_id = v_id and a.valid_to is null), '[]'::jsonb),
    'families', coalesce((select jsonb_agg(jsonb_build_object(
                    'id', f.id, 'family_code', f.family_code, 'name', f.family_name, 'name_gu', f.family_name_gu,
                    'is_primary', m.is_primary)
                    order by m.is_primary desc, f.family_name)
                  from core.family_membership m join core.family f on f.id = m.family_id
                  where m.devotee_id = v_id and m.valid_to is null), '[]'::jsonb));
end;
$$;

-- Family members a devotee may see (Q10 working assumption above).
create or replace function public.my_family()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('self.family.read');
  v_id := core.my_devotee_id();
  return jsonb_build_object(
    'relatives', coalesce((select jsonb_agg(jsonb_build_object(
                    'id', o.id,
                    'full_name', core.devotee_full_name(o.first_name, o.middle_name, o.surname),
                    'full_name_gu', core.devotee_full_name(o.first_name_gu, o.middle_name_gu, o.surname_gu),
                    'gender', o.gender,
                    'age', date_part('year', age(o.date_of_birth))::int,
                    'life_status', o.life_status,
                    'branch_name', b.name,
                    'branch_name_gu', b.name_gu,
                    'relationship', jsonb_build_object('code', k.code, 'label_en', k.label_en, 'label_gu', k.label_gu))
                    order by k.sort_order, o.date_of_birth nulls last, o.first_name)
                  from core.devotee_relationship r
                  join core.relationship_type k on k.id = r.relationship_type_id
                  join core.devotee o on o.id = r.from_devotee_id
                  left join core.devotee_branch_assignment a on a.devotee_id = o.id and a.valid_to is null
                  left join core.branch b on b.id = a.branch_id
                  where r.to_devotee_id = v_id and r.valid_to is null and r.verification_status = 'verified'
                    and o.record_status = 'active'), '[]'::jsonb),
    'families', coalesce((select jsonb_agg(jsonb_build_object(
                    'id', f.id, 'family_code', f.family_code, 'name', f.family_name, 'name_gu', f.family_name_gu,
                    'is_primary', m.is_primary)
                    order by m.is_primary desc, f.family_name)
                  from core.family_membership m join core.family f on f.id = m.family_id
                  where m.devotee_id = v_id and m.valid_to is null), '[]'::jsonb),
    'pending_links', coalesce((select jsonb_agg(core.request_for_sender(c) order by c.submitted_at desc)
                  from core.change_request c
                  where c.devotee_id = v_id and c.request_type = 'family_link'
                    and c.status in ('pending', 'needs_correction')), '[]'::jsonb));
end;
$$;

-- The devotee's own change and family requests, newest first.
create or replace function public.my_requests()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_permission('self.read');
  v_id := core.my_devotee_id();
  return coalesce((select jsonb_agg(core.request_for_sender(c) order by c.submitted_at desc, c.created_at desc)
                   from core.change_request c
                   where c.devotee_id = v_id and c.request_type in ('profile_update', 'family_link')),
                  '[]'::jsonb);
end;
$$;

-- Check what a devotee asks for and return what is kept. p_type
-- 'profile_update': any of the personal fields (not gender), contacts (the
-- whole new list), languages, home_address (place, house_ownership,
-- full_address, landmark, postal_code) and a note. p_type 'family_link':
-- relationship_type_id ("this person is my ..."), relative_name, and
-- optionally relative_mobile and a note.
create or replace function core.change_request_check(p_type text, p jsonb, p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb := '{}'::jsonb;
  k text;
  v_note text := nullif(btrim(coalesce(p ->> 'note', '')), '');
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'nothing to send' using errcode = 'invalid_parameter_value';
  end if;
  if v_note is not null then
    if length(v_note) > 500 then
      raise exception 'the note is too long' using errcode = 'invalid_parameter_value';
    end if;
    v := jsonb_build_object('note', v_note);
  end if;

  if p_type = 'profile_update' then
    for k in select jsonb_object_keys(p) loop
      if k <> all (core.request_personal_keys() || array['contacts', 'languages', 'home_address', 'note']) then
        raise exception 'that cannot be changed by request: %', k using errcode = 'invalid_parameter_value';
      end if;
    end loop;
    perform core.devotee_check_personal(p - 'contacts' - 'languages' - 'home_address' - 'note', p_devotee_id);
    foreach k in array core.request_personal_keys() loop
      if p ? k then
        v := v || jsonb_build_object(k, case when jsonb_typeof(p -> k) = 'string' then to_jsonb(btrim(p ->> k)) else p -> k end);
      end if;
    end loop;
    if p ? 'contacts' then
      v := v || jsonb_build_object('contacts', core.contacts_normalize(p -> 'contacts'));
    end if;
    if p ? 'languages' then
      perform core.languages_check(p -> 'languages');
      v := v || jsonb_build_object('languages', p -> 'languages');
    end if;
    if p ? 'home_address' then
      v := v || jsonb_build_object('home_address', core.request_address(p -> 'home_address', true));
    end if;
    if (v - 'note') = '{}'::jsonb then
      raise exception 'say what should change' using errcode = 'invalid_parameter_value';
    end if;
  elsif p_type = 'family_link' then
    for k in select jsonb_object_keys(p) loop
      if k <> all (array['relationship_type_id', 'relative_name', 'relative_mobile', 'note']) then
        raise exception 'unknown field %', k using errcode = 'invalid_parameter_value';
      end if;
    end loop;
    if not exists (select 1 from core.relationship_type t
                   where t.id = nullif(p ->> 'relationship_type_id', '')::uuid and t.is_active) then
      raise exception 'choose how this person is related to you' using errcode = 'invalid_parameter_value';
    end if;
    if length(btrim(coalesce(p ->> 'relative_name', ''))) not between 1 and 120 then
      raise exception 'give the person''s name' using errcode = 'invalid_parameter_value';
    end if;
    v := v || jsonb_build_object('relationship_type_id', p ->> 'relationship_type_id',
                                 'relative_name', btrim(p ->> 'relative_name'));
    if nullif(btrim(coalesce(p ->> 'relative_mobile', '')), '') is not null then
      v := v || jsonb_build_object('relative_mobile', core.normalize_phone(p ->> 'relative_mobile'));
    end if;
  else
    raise exception 'unknown request type' using errcode = 'invalid_parameter_value';
  end if;
  return v;
end;
$$;

-- Ask for a change (fields as core.change_request_check says).
create or replace function public.change_request_submit(p_type text, p jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_dev uuid;
  v jsonb;
  v_id uuid;
begin
  perform core.require_permission('self.request_change');
  v_dev := core.my_devotee_id();
  v := core.change_request_check(p_type, p, v_dev);
  if p_type = 'profile_update' and exists (
       select 1 from core.change_request c
       where c.devotee_id = v_dev and c.request_type = 'profile_update'
         and c.status in ('pending', 'needs_correction')) then
    raise exception 'you already have a change waiting for review' using errcode = 'unique_violation';
  end if;
  if p_type = 'family_link' and (
       select count(*) from core.change_request c
       where c.devotee_id = v_dev and c.request_type = 'family_link'
         and c.status in ('pending', 'needs_correction')) >= 10 then
    raise exception 'you already have 10 family links waiting for review' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.change_request (request_type, user_id, devotee_id, proposed)
  values (p_type, auth.uid(), v_dev, v)
  returning id into v_id;
  return v_id;
end;
$$;

-- Send a request back after the reviewer asked for a correction, with the
-- same fields as when it was first sent.
create or replace function public.change_request_resubmit(p_id uuid, p jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.change_request;
begin
  perform core.require_permission('self.request_change');
  select * into r from core.change_request c
  where c.id = p_id and c.devotee_id = core.my_devotee_id() and c.request_type <> 'registration'
  for update;
  if not found then
    raise exception 'request not found' using errcode = 'P0002';
  end if;
  if r.status <> 'needs_correction' then
    raise exception 'this request is not waiting for a correction' using errcode = 'invalid_parameter_value';
  end if;
  update core.change_request
  set proposed = core.change_request_check(r.request_type, p, r.devotee_id),
      status = 'pending', submitted_at = clock_timestamp(), reviewed_by = null, reviewed_at = null
  where id = r.id;
end;
$$;

-- Take back one of the devotee's own open requests.
create or replace function public.change_request_withdraw(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('self.request_change');
  update core.change_request c set status = 'withdrawn', reviewed_at = null
  where c.id = p_id and c.devotee_id = core.my_devotee_id() and c.request_type <> 'registration'
    and c.status in ('pending', 'needs_correction');
  if not found then
    raise exception 'request not found' using errcode = 'P0002';
  end if;
end;
$$;

-- =============================================================================
-- API: reviewing change requests (change_request.review, devotee in the
-- reviewer's areas)
-- =============================================================================

create or replace function public.change_request_list(
  p_status text default 'pending', p_type text default null,
  p_limit integer default 50, p_offset integer default 0
)
returns table (
  id uuid, request_type text, devotee_id uuid, devotee_code text, full_name text, full_name_gu text,
  branch_name text, status text, submitted_at timestamptz, total_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('change_request.review');
  if p_status is null or p_status not in ('pending', 'needs_correction', 'approved', 'rejected', 'withdrawn') then
    raise exception 'unknown status' using errcode = 'invalid_parameter_value';
  end if;
  if p_type is not null and p_type not in ('profile_update', 'family_link') then
    raise exception 'unknown request type' using errcode = 'invalid_parameter_value';
  end if;
  return query
  select c.id, c.request_type, d.id, d.devotee_code,
         core.devotee_full_name(d.first_name, d.middle_name, d.surname),
         core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
         (select b.name from core.devotee_branch_assignment a join core.branch b on b.id = a.branch_id
          where a.devotee_id = d.id and a.valid_to is null),
         c.status, c.submitted_at,
         count(*) over ()
  from core.change_request c
  join core.devotee d on d.id = c.devotee_id
  where c.request_type in ('profile_update', 'family_link')
    and (p_type is null or c.request_type = p_type)
    and c.status = p_status
    and core.devotee_in_scope(d.id)
  order by c.submitted_at, c.id
  limit least(greatest(coalesce(p_limit, 50), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- One change request. A profile change comes with the current and asked-for
-- value of each field; a family link with people who may be the relative.
create or replace function public.change_request_get(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r core.change_request;
  d core.devotee;
  k text;
  v_changes jsonb := '[]'::jsonb;
  v_home core.devotee_address;
  v_matches jsonb := '[]'::jsonb;
  v_new jsonb;
begin
  perform core.require_permission('change_request.review');
  select * into r from core.change_request c where c.id = p_id and c.request_type <> 'registration';
  if not found or not core.devotee_in_scope(r.devotee_id) then
    raise exception 'request not found' using errcode = 'no_data_found';
  end if;
  select * into d from core.devotee where id = r.devotee_id;

  if r.request_type = 'profile_update' then
    foreach k in array core.request_personal_keys() loop
      if r.proposed ? k then
        v_changes := v_changes || jsonb_build_object('field', k, 'old', to_jsonb(d) -> k, 'new', r.proposed -> k);
      end if;
    end loop;
    if r.proposed ? 'contacts' then
      v_changes := v_changes || jsonb_build_object('field', 'contacts',
        'old', coalesce((select jsonb_agg(jsonb_build_object('type', c.contact_type, 'value', c.value,
                                 'is_primary', c.is_primary, 'is_whatsapp', c.is_whatsapp)
                                 order by c.is_primary desc, c.created_at)
                         from core.devotee_contact c where c.devotee_id = d.id), '[]'::jsonb),
        'new', r.proposed -> 'contacts');
    end if;
    if r.proposed ? 'languages' then
      v_changes := v_changes || jsonb_build_object('field', 'languages',
        'old', coalesce((select jsonb_agg(l.language order by l.language)
                         from core.devotee_language l where l.devotee_id = d.id), '[]'::jsonb),
        'new', r.proposed -> 'languages');
    end if;
    if r.proposed ? 'home_address' then
      select * into v_home from core.devotee_address a
      where a.devotee_id = d.id and a.address_type = 'current_residential' and a.valid_to is null;
      v_new := r.proposed -> 'home_address';
      v_changes := v_changes || jsonb_build_object('field', 'home_address',
        'old', case when v_home.id is null then null else jsonb_build_object(
                 'place', core.geo_full_name(v_home.geo_unit_id, false),
                 'place_gu', core.geo_full_name(v_home.geo_unit_id, true),
                 'house_ownership', v_home.house_ownership, 'full_address', v_home.full_address,
                 'landmark', v_home.landmark, 'postal_code', v_home.postal_code) end,
        'new', v_new || jsonb_build_object(
                 'place', core.geo_full_name((v_new ->> 'geo_unit_id')::uuid, false),
                 'place_gu', core.geo_full_name((v_new ->> 'geo_unit_id')::uuid, true)));
    end if;
  else
    select coalesce(jsonb_agg(core.request_match_row(m.devotee_id, m.score, m.reasons)
                              order by m.score desc, m.devotee_id), '[]'::jsonb)
    into v_matches
    from core.request_matches(
           split_part(btrim(r.proposed ->> 'relative_name'), ' ', 1),
           nullif(regexp_replace(btrim(r.proposed ->> 'relative_name'), '^.*\s', ''), btrim(r.proposed ->> 'relative_name')),
           null,
           case when r.proposed ? 'relative_mobile' then array[r.proposed ->> 'relative_mobile'] end,
           r.devotee_id) m
    where core.devotee_in_scope(m.devotee_id)
      and not exists (select 1 from core.devotee_relationship x
                      where x.valid_to is null and x.from_devotee_id = m.devotee_id and x.to_devotee_id = r.devotee_id);
  end if;

  return core.request_for_sender(r) || jsonb_build_object(
    'devotee', core.request_match_row(r.devotee_id, null, null) - 'score' - 'reasons',
    'changes', v_changes,
    'matches', v_matches,
    'reviewed_by_name', (select a.display_name from core.app_user a where a.id = r.reviewed_by),
    'result', r.result,
    'can_review', r.status = 'pending');
end;
$$;

-- Review a change request. p_action:
--   approve  a profile change is applied through devotee_update and the
--            address functions (a new home address closes the old one with
--            the reason "Requested by the devotee"); a family link needs
--            p.relative_id and is added as "the relative is the <type> of
--            the devotee".
--   correct  sends it back with p.note.
--   reject   closes it with p.note.
create or replace function public.change_request_review(p_id uuid, p_action text, p jsonb default '{}'::jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.change_request;
  v_note text := nullif(btrim(coalesce(p ->> 'note', '')), '');
  v_personal jsonb;
  v_home uuid;
  v_addr jsonb;
  v_result jsonb := '{}'::jsonb;
begin
  perform core.require_active_user();
  perform core.require_permission('change_request.review');
  select * into r from core.change_request c where c.id = p_id and c.request_type <> 'registration' for update;
  if not found or not core.devotee_in_scope(r.devotee_id) then
    raise exception 'request not found' using errcode = 'no_data_found';
  end if;
  if r.status <> 'pending' then
    raise exception 'this request is not waiting for review' using errcode = 'invalid_parameter_value';
  end if;
  if v_note is not null and length(v_note) > 1000 then
    raise exception 'the note is too long' using errcode = 'invalid_parameter_value';
  end if;

  if p_action in ('correct', 'reject') then
    if v_note is null then
      raise exception 'write a note for the devotee' using errcode = 'invalid_parameter_value';
    end if;
    update core.change_request
    set status = case p_action when 'correct' then 'needs_correction' else 'rejected' end,
        review_note = v_note, reviewed_by = auth.uid(), reviewed_at = now()
    where id = r.id;
    return;
  end if;
  if p_action is distinct from 'approve' then
    raise exception 'unknown action' using errcode = 'invalid_parameter_value';
  end if;

  if r.request_type = 'profile_update' then
    v_personal := r.proposed - 'home_address' - 'note';
    if v_personal <> '{}'::jsonb then
      perform public.devotee_update(r.devotee_id, v_personal);
    end if;
    if r.proposed ? 'home_address' then
      v_addr := r.proposed -> 'home_address';
      select a.id into v_home from core.devotee_address a
      where a.devotee_id = r.devotee_id and a.address_type = 'current_residential' and a.valid_to is null;
      if v_home is null then
        v_home := public.devotee_address_add(r.devotee_id,
                    v_addr || jsonb_build_object('address_type', 'current_residential'));
      else
        v_home := public.devotee_address_change(v_home, v_addr, 'Requested by the devotee');
      end if;
      v_result := jsonb_build_object('address_id', v_home);
    end if;
  else
    if nullif(p ->> 'relative_id', '') is null then
      raise exception 'choose who the relative is' using errcode = 'invalid_parameter_value';
    end if;
    v_result := jsonb_build_object('relative_id', p ->> 'relative_id', 'pair_id',
      public.devotee_add_relationship((p ->> 'relative_id')::uuid,
                                      (r.proposed ->> 'relationship_type_id')::uuid, r.devotee_id));
  end if;

  update core.change_request
  set status = 'approved', review_note = v_note, reviewed_by = auth.uid(), reviewed_at = now(),
      result = v_result
  where id = r.id;
end;
$$;

-- Counts for the staff menu: requests waiting in the user's areas.
create or replace function public.review_counts()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'registrations', case when core.has_permission('registration.review') then
      (select count(*) from core.change_request c
       where c.request_type = 'registration' and c.status = 'pending'
         and core.registration_in_scope(c.geo_unit_id, c.branch_id)) else 0 end,
    'changes', case when core.has_permission('change_request.review') then
      (select count(*) from core.change_request c
       where c.request_type in ('profile_update', 'family_link') and c.status = 'pending'
         and core.devotee_in_scope(c.devotee_id)) else 0 end);
$$;

-- =============================================================================
-- Grants
-- =============================================================================
do $$
declare
  fn text;
begin
  foreach fn in array array[
    'core.request_personal_keys()',
    'core.contacts_normalize(jsonb)',
    'core.languages_check(jsonb)',
    'core.request_address(jsonb, boolean)',
    'core.registration_check(jsonb)',
    'core.registration_in_scope(uuid, uuid)',
    'core.request_matches(text, text, date, text[], uuid)',
    'core.request_match_row(uuid, integer, text[])',
    'core.my_devotee_id()',
    'core.change_request_check(text, jsonb, uuid)',
    'core.request_for_sender(core.change_request)'
  ] loop
    execute format('revoke execute on function %s from public, anon, authenticated', fn);
  end loop;
  foreach fn in array array[
    'public.registration_branches()',
    'public.my_registration()',
    'public.registration_submit(jsonb, uuid, uuid, text)',
    'public.registration_withdraw()',
    'public.registration_list(text, integer, integer)',
    'public.registration_get(uuid)',
    'public.registration_review(uuid, text, jsonb)',
    'public.my_profile()',
    'public.my_family()',
    'public.my_requests()',
    'public.change_request_submit(text, jsonb)',
    'public.change_request_resubmit(uuid, jsonb)',
    'public.change_request_withdraw(uuid)',
    'public.change_request_list(text, text, integer, integer)',
    'public.change_request_get(uuid)',
    'public.change_request_review(uuid, text, jsonb)',
    'public.review_counts()'
  ] loop
    execute format('revoke execute on function %s from public, anon', fn);
    execute format('grant execute on function %s to authenticated, service_role', fn);
  end loop;
end $$;
