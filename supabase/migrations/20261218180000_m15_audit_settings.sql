-- =============================================================================
-- M15 · Activity log (ADM-09), a devotee's change history (DEV-12) and app
-- settings (ADM-10): consent text versions and two defaults.
--
--   * The activity log needs audit.read (Admin only by default). A devotee's
--     history needs the new devotee.history.read (Admin and Restricted Admin)
--     and the devotee inside the caller's areas.
--   * Both apply the same rules to every entry, so a role that may read the
--     log still sees only what it may see elsewhere:
--       - entries about a devotee outside the caller's areas are left out;
--       - admin notes need admin_note.read, association status needs
--         devotee.association_status.read, categories need category.read,
--         family links need family.read, registrations and change requests
--         need a review permission, user and role changes need user.manage;
--       - photo entries of a female devotee need photo.view_female (so the
--         Restricted Admin never sees them), of a male devotee photo.view_male;
--       - storage paths of photos are never returned, and map points of
--         addresses only with location.view_coordinates.
--   * Settings: registration can be closed, the map's starting view can be
--     set, and the consent text has versions. A published version is never
--     changed; a new version replaces it for new registrations, and a
--     registration must agree to the version in force.
-- =============================================================================

insert into core.permission (code, module, description) values
  ('devotee.history.read', 'devotees', 'See a devotee''s change history');
-- core.tg_grant_new_permission_to_admin gives it to Admin.
insert into core.role_permission (role_id, permission_code)
select r.id, 'devotee.history.read' from core.role r where r.code = 'restricted_admin'
on conflict do nothing;

-- Entries are listed newest first by id; the devotee and actor indexes exist.
-- Relationship changes are found through the relationship's id.

-- =============================================================================
-- Reading the log
-- =============================================================================

-- Remove keys anywhere in a jsonb value.
create or replace function core.jsonb_strip_keys(p jsonb, p_keys text[])
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case jsonb_typeof(p)
    when 'object' then coalesce((
      select jsonb_object_agg(e.key, core.jsonb_strip_keys(e.value, p_keys))
      from jsonb_each(p) e
      where not (e.key = any (p_keys))), '{}'::jsonb)
    when 'array' then coalesce((
      select jsonb_agg(core.jsonb_strip_keys(e.value, p_keys) order by e.ord)
      from jsonb_array_elements(p) with ordinality e(value, ord)), '[]'::jsonb)
    else p
  end;
$$;

-- One entry as the caller may see it, or null when it is hidden.
-- p_perms are the caller's permissions, p_global whether they see every area,
-- p_gender the gender of the entry's devotee (null when none).
create or replace function core.audit_entry(
  a audit.audit_log, p_perms text[], p_global boolean, p_gender text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_need text[];
  v_strip text[] := array['storage_path', 'thumb_path'];
  v_devotee core.devotee;
  v_actor text;
begin
  if a.devotee_id is not null and not p_global and not core.devotee_in_scope(a.devotee_id) then
    return null;
  end if;

  v_need := case a.table_name
    when 'core.admin_note' then array['admin_note.read']
    when 'core.devotee_admin_profile' then array['devotee.association_status.read']
    when 'core.devotee_association_status_history' then array['devotee.association_status.read']
    when 'core.devotee_category_assignment' then array['category.read']
    when 'core.devotee_relationship' then array['family.read']
    when 'core.family' then array['family.read']
    when 'core.family_membership' then array['family.read']
    when 'core.change_request' then array['registration.review', 'change_request.review']
    when 'core.app_user' then array['user.manage']
    when 'core.user_role' then array['user.manage']
    when 'core.user_permission' then array['user.manage']
    when 'core.user_geo_scope' then array['user.manage']
    when 'core.role' then array['user.manage', 'role.manage']
    when 'core.role_permission' then array['user.manage', 'role.manage']
    when 'core.devotee_photo' then
      case p_gender when 'female' then array['photo.view_female'] else array['photo.view_male'] end
    else null
  end;
  -- Any one of the listed permissions is enough.
  if v_need is not null and not (v_need && p_perms) then
    return null;
  end if;
  if not ('location.view_coordinates' = any (p_perms)) then
    v_strip := v_strip || array['location', 'location_source', 'latitude', 'longitude', 'lat', 'lng'];
  end if;

  if a.devotee_id is not null then
    select * into v_devotee from core.devotee d where d.id = a.devotee_id;
  end if;
  select coalesce(nullif(btrim(u.display_name), ''), au.email)
  into v_actor
  from core.app_user u left join auth.users au on au.id = u.id
  where u.id = a.actor_id;

  return jsonb_build_object(
    'id', a.id,
    'at', a.at,
    'actor_id', a.actor_id,
    'actor_name', v_actor,
    'action', a.action,
    'table_name', a.table_name,
    'record_id', a.record_id,
    'devotee_id', a.devotee_id,
    'devotee_name', case when v_devotee.id is not null then
      core.devotee_full_name(v_devotee.first_name, v_devotee.middle_name, v_devotee.surname) end,
    'devotee_code', v_devotee.devotee_code,
    'diff', core.jsonb_strip_keys(a.diff, v_strip),
    'context', core.jsonb_strip_keys(a.context, v_strip));
end;
$$;

-- ADM-09: the activity log. p may hold actor_id, action, table_name,
-- record_id, devotee_id, from and to (dates, inclusive), before_id (for the
-- next page) and limit (at most 100).
create or replace function public.audit_list(p jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perms text[];
  v_global boolean;
  v_limit int := least(greatest(coalesce((p ->> 'limit')::int, 50), 1), 100);
  v_actor uuid := nullif(p ->> 'actor_id', '')::uuid;
  v_action text := nullif(btrim(coalesce(p ->> 'action', '')), '');
  v_table text := nullif(btrim(coalesce(p ->> 'table_name', '')), '');
  v_record text := nullif(btrim(coalesce(p ->> 'record_id', '')), '');
  v_devotee uuid := nullif(p ->> 'devotee_id', '')::uuid;
  v_from date := nullif(p ->> 'from', '')::date;
  v_to date := nullif(p ->> 'to', '')::date;
  v_before bigint := nullif(p ->> 'before_id', '')::bigint;
  v_entries jsonb;
  v_count int;
begin
  perform core.require_active_user();
  perform core.require_permission('audit.read');
  if v_from is not null and v_to is not null and v_to < v_from then
    raise exception 'the end date is before the start date' using errcode = 'invalid_parameter_value';
  end if;
  v_perms := array(select core.current_permissions());
  v_global := core.has_global_scope();

  with hits as (
    select e.entry
    from audit.audit_log a
    left join core.devotee d on d.id = a.devotee_id
    cross join lateral (select core.audit_entry(a, v_perms, v_global, d.gender) as entry) e
    where (v_before is null or a.id < v_before)
      and (v_actor is null or a.actor_id = v_actor)
      and (v_action is null or a.action = v_action)
      and (v_table is null or a.table_name = v_table)
      and (v_record is null or a.record_id = v_record)
      and (v_devotee is null or a.devotee_id = v_devotee)
      and (v_from is null or a.at >= v_from::timestamptz)
      and (v_to is null or a.at < (v_to + 1)::timestamptz)
      and e.entry is not null
    order by a.id desc
    limit v_limit + 1
  )
  select coalesce(jsonb_agg(h.entry order by (h.entry ->> 'id')::bigint desc), '[]'::jsonb), count(*)
  into v_entries, v_count
  from hits h;

  if v_count > v_limit then
    v_entries := v_entries - v_limit;
  end if;
  return jsonb_build_object(
    'entries', v_entries,
    'next_before', case when v_count > v_limit
                        then (v_entries -> (v_limit - 1) ->> 'id')::bigint end);
end;
$$;

-- DEV-12: one devotee's history, newest first: changes to the record and to
-- the rows that belong to it, including family links on either side.
create or replace function public.devotee_history(
  p_devotee_id uuid, p_before_id bigint default null, p_limit int default 50
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_perms text[];
  v_global boolean;
  v_gender text;
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 100);
  v_entries jsonb;
  v_count int;
begin
  perform core.require_active_user();
  perform core.require_permission('devotee.history.read');
  select d.gender into v_gender from core.devotee d where d.id = p_devotee_id;
  if v_gender is null or not core.devotee_in_scope(p_devotee_id) then
    raise exception 'devotee not found' using errcode = 'no_data_found';
  end if;
  v_perms := array(select core.current_permissions());
  v_global := core.has_global_scope();

  with rel as (
    select r.id::text as id
    from core.devotee_relationship r
    where p_devotee_id in (r.from_devotee_id, r.to_devotee_id)
  ),
  candidates as (
    select a.* from audit.audit_log a
    where a.devotee_id = p_devotee_id and (p_before_id is null or a.id < p_before_id)
    union all
    select a.* from audit.audit_log a
    where a.table_name = 'core.devotee_relationship'
      and a.record_id in (select id from rel)
      and a.devotee_id is null
      and (p_before_id is null or a.id < p_before_id)
  ),
  hits as (
    select e.entry
    from candidates c
    cross join lateral (
      select core.audit_entry(row(c.*)::audit.audit_log, v_perms, v_global, v_gender) as entry) e
    where e.entry is not null
    order by c.id desc
    limit v_limit + 1
  )
  select coalesce(jsonb_agg(h.entry order by (h.entry ->> 'id')::bigint desc), '[]'::jsonb), count(*)
  into v_entries, v_count
  from hits h;

  if v_count > v_limit then
    v_entries := v_entries - v_limit;
  end if;
  return jsonb_build_object(
    'entries', v_entries,
    'next_before', case when v_count > v_limit
                        then (v_entries -> (v_limit - 1) ->> 'id')::bigint end);
end;
$$;

-- =============================================================================
-- App settings (ADM-10)
-- =============================================================================
create table core.app_setting (
  key         text primary key check (key in ('registration_open', 'map_start')),
  value       jsonb not null,
  updated_at  timestamptz not null default now(),
  updated_by  uuid default auth.uid()
);

insert into core.app_setting (key, value, updated_by) values
  ('registration_open', 'true', null),
  ('map_start', '{"lat": 22.6, "lng": 71.6, "zoom": 6}', null);

create table core.consent_text (
  version       text primary key check (version ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$'),
  body_en       text not null check (length(btrim(body_en)) between 20 and 4000),
  body_gu       text not null check (length(btrim(body_gu)) between 20 and 4000),
  published_at  timestamptz not null default clock_timestamp(),
  published_by  uuid default auth.uid()
);
create index consent_text_published on core.consent_text (published_at desc);

-- The version the app has shown since M11.
insert into core.consent_text (version, body_en, body_gu, published_at, published_by) values
  ('2026-12-v1',
   'I agree that the sansthan keeps these details to look after devotees and to contact me. Only authorised sevaks can see them.',
   'હું સંમત છું કે સંસ્થાન ભક્તોની સંભાળ રાખવા અને મારો સંપર્ક કરવા આ વિગતો રાખે. ફક્ત અધિકૃત સેવકો જ તે જોઈ શકે.',
   '2026-12-18 00:00:00+00', null);

-- A published consent text is a record of what people agreed to: never
-- changed or removed.
create or replace function core.tg_consent_text_frozen()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'a published consent text cannot be changed; publish a new version'
    using errcode = 'insufficient_privilege';
end;
$$;
create trigger consent_text_frozen before update or delete on core.consent_text
  for each row execute function core.tg_consent_text_frozen();

create trigger app_setting_set_updated before update on core.app_setting
  for each row execute function core.tg_set_updated();

alter table core.app_setting enable row level security;
alter table core.consent_text enable row level security;
revoke all on core.app_setting, core.consent_text from public, anon, authenticated;

-- The consent version in force: the newest one published.
create or replace function core.consent_current()
returns core.consent_text
language sql
stable
security definer
set search_path = ''
as $$
  select c.* from core.consent_text c order by c.published_at desc, c.version desc limit 1;
$$;

create or replace function core.setting(p_key text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select s.value from core.app_setting s where s.key = p_key;
$$;

-- What every signed-in user needs: whether registration is open, the map's
-- starting view and the consent text in force.
create or replace function public.app_settings()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c core.consent_text;
begin
  perform core.require_active_user();
  c := core.consent_current();
  return jsonb_build_object(
    'registration_open', coalesce((core.setting('registration_open'))::boolean, true),
    'map_start', core.setting('map_start'),
    'consent', case when c.version is null then null else jsonb_build_object(
      'version', c.version, 'body_en', c.body_en, 'body_gu', c.body_gu,
      'published_at', c.published_at) end);
end;
$$;

-- Change one setting.
create or replace function public.app_setting_set(p_key text, p_value jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
  v_lat numeric;
  v_lng numeric;
  v_zoom numeric;
begin
  perform core.require_active_user();
  perform core.require_permission('settings.manage');
  select s.value into v_old from core.app_setting s where s.key = p_key;
  if not found then
    raise exception 'unknown setting' using errcode = 'invalid_parameter_value';
  end if;
  if p_key = 'registration_open' then
    if jsonb_typeof(p_value) is distinct from 'boolean' then
      raise exception 'registration_open must be true or false' using errcode = 'invalid_parameter_value';
    end if;
  elsif p_key = 'map_start' then
    begin
      v_lat := (p_value ->> 'lat')::numeric;
      v_lng := (p_value ->> 'lng')::numeric;
      v_zoom := (p_value ->> 'zoom')::numeric;
    exception when others then
      raise exception 'the map start needs a latitude, longitude and zoom' using errcode = 'invalid_parameter_value';
    end;
    if v_lat is null or v_lng is null or v_zoom is null
       or v_lat not between -90 and 90 or v_lng not between -180 and 180 or v_zoom not between 2 and 18 then
      raise exception 'the map start needs a latitude, longitude and zoom (2 to 18)' using errcode = 'invalid_parameter_value';
    end if;
    p_value := jsonb_build_object('lat', round(v_lat, 6), 'lng', round(v_lng, 6), 'zoom', round(v_zoom, 1));
  end if;
  if v_old = p_value then
    return public.app_settings();
  end if;
  update core.app_setting s set value = p_value where s.key = p_key;
  perform audit.log('setting_changed', 'core.app_setting', p_key, null,
                    jsonb_build_object(p_key, jsonb_build_object('old', v_old, 'new', p_value)));
  return public.app_settings();
end;
$$;

-- Every consent version, newest first.
create or replace function public.consent_list()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  perform core.require_permission('settings.manage');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'version', c.version, 'body_en', c.body_en, 'body_gu', c.body_gu,
      'published_at', c.published_at,
      'published_by_name', (select coalesce(nullif(btrim(u.display_name), ''), au.email)
                            from core.app_user u left join auth.users au on au.id = u.id
                            where u.id = c.published_by),
      'agreed', (select count(*) from core.app_user u where u.consent_version = c.version))
      order by c.published_at desc, c.version desc)
    from core.consent_text c), '[]'::jsonb);
end;
$$;

-- Publish a new consent text. From now on new registrations must agree to it.
create or replace function public.consent_publish(p_version text, p_body_en text, p_body_gu text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_version text := btrim(coalesce(p_version, ''));
begin
  perform core.require_active_user();
  perform core.require_permission('settings.manage');
  if v_version !~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$' then
    raise exception 'the version may use letters, digits, dots, dashes and underscores (at most 40)'
      using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.consent_text c where lower(c.version) = lower(v_version)) then
    raise exception 'that version already exists' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_body_en, ''))) not between 20 and 4000
     or length(btrim(coalesce(p_body_gu, ''))) not between 20 and 4000 then
    raise exception 'write the text in English and Gujarati (20 to 4,000 characters each)'
      using errcode = 'invalid_parameter_value';
  end if;
  insert into core.consent_text (version, body_en, body_gu)
  values (v_version, btrim(p_body_en), btrim(p_body_gu));
  perform audit.log('consent_published', 'core.consent_text', v_version, null,
                    jsonb_build_object('new', jsonb_build_object('version', v_version,
                      'body_en', btrim(p_body_en), 'body_gu', btrim(p_body_gu))));
  return public.consent_list();
end;
$$;

-- registration_submit from M11, now refusing when registration is closed and
-- when the consent version is not the one in force.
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
  if not coalesce((core.setting('registration_open'))::boolean, true) then
    raise exception 'registration is closed for now' using errcode = 'object_not_in_prerequisite_state';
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
  if btrim(p_consent_version) is distinct from (core.consent_current()).version then
    raise exception 'the consent text has changed; please read it again' using errcode = 'invalid_parameter_value';
  end if;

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

-- =============================================================================
-- Grants
-- =============================================================================
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.audit_list(jsonb)', 'public.devotee_history(uuid, bigint, int)',
    'public.app_settings()', 'public.app_setting_set(text, jsonb)',
    'public.consent_list()', 'public.consent_publish(text, text, text)',
    'public.registration_submit(jsonb, uuid, uuid, text)']
  loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
  foreach f in array array[
    'core.jsonb_strip_keys(jsonb, text[])',
    'core.audit_entry(audit.audit_log, text[], boolean, text)',
    'core.consent_current()', 'core.setting(text)']
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
end $$;
