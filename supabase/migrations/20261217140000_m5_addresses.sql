-- =============================================================================
-- M5 · Devotee addresses with history, map coordinates, and the address part
-- of an editor's area.
--
-- Rules (docs/02-database-design.md, section 3.3 and BR-10..BR-15, BR-43):
--   * An address change closes the old row and opens a new one. History is
--     never overwritten; only typing mistakes are corrected in place, and the
--     audit log keeps the old values.
--   * At most one current permanent and one current residential address.
--   * House ownership is required for permanent and residential addresses.
--   * Country, state, district and city come from the chosen place, so they
--     can never contradict each other.
--   * "Outside home city" and "outside branch area" are computed, not stored.
--   * Coordinates are returned only to users with location.view_coordinates.
--     Editors may place a pin (the map picker) without being able to read
--     anyone's coordinates back.
--   * Q8, answered by Vivek on 17 Dec 2026: an editor works on a devotee whose
--     current home (residential) address or current temporary address is
--     inside the editor's places, or whose current branch is one of theirs.
--   * Q4 is still open; this follows the recommendation in the planning
--     report: "living away" details sit on the residential address, and the
--     temporary type is for an additional, part-time place.
-- =============================================================================

create table core.devotee_address (
  id                    uuid primary key default gen_random_uuid(),
  devotee_id            uuid not null references core.devotee (id),
  address_type          text not null
                        check (address_type in ('permanent', 'current_residential', 'temporary', 'business')),
  house_ownership       text check (house_ownership in ('owned', 'rented', 'family_owned', 'other', 'unknown')),
  geo_unit_id           uuid not null references core.geo_unit (id),
  landmark              text check (landmark is null or length(btrim(landmark)) between 1 and 200),
  full_address          text check (full_address is null or length(btrim(full_address)) between 1 and 500),
  postal_code           text check (postal_code is null or postal_code ~ '^[A-Za-z0-9][A-Za-z0-9 -]{1,10}[A-Za-z0-9]$'),
  location              extensions.geography(Point, 4326),
  location_source       text check (location_source in ('map_pin', 'gps', 'geocoded', 'imported')),
  verification_status   text not null default 'unverified'
                        check (verification_status in ('unverified', 'verified', 'needs_correction')),
  verified_by           uuid,
  verified_at           timestamptz,
  valid_from            date not null default current_date,
  valid_to              date,
  change_reason         text check (change_reason is null or length(btrim(change_reason)) between 1 and 300),
  stay_reason           text check (stay_reason in ('employment', 'education', 'business', 'marriage', 'medical', 'other')),
  employment_location   text check (employment_location is null or length(btrim(employment_location)) between 1 and 200),
  expected_return_date  date,
  actual_return_date    date,
  created_at            timestamptz not null default now(),
  created_by            uuid default auth.uid(),
  updated_at            timestamptz not null default now(),
  updated_by            uuid,
  check (valid_to is null or valid_to >= valid_from),
  -- BR-12
  check (address_type not in ('permanent', 'current_residential') or house_ownership is not null),
  check (address_type <> 'business' or house_ownership is null),
  -- A point always says where it came from, and nothing else claims a source.
  check ((location is null) = (location_source is null)),
  -- "Living away" details only make sense where the devotee actually stays.
  check (address_type in ('current_residential', 'temporary')
         or (stay_reason is null and employment_location is null
             and expected_return_date is null and actual_return_date is null)),
  check (expected_return_date is null or expected_return_date >= valid_from),
  check (actual_return_date is null or actual_return_date >= valid_from),
  check ((verification_status = 'unverified') = (verified_at is null))
);

-- BR-11: one current permanent and one current residential address.
create unique index devotee_address_one_current
  on core.devotee_address (devotee_id, address_type)
  where valid_to is null and address_type in ('permanent', 'current_residential');
create index devotee_address_current on core.devotee_address (devotee_id, address_type) where valid_to is null;
create index devotee_address_geo on core.devotee_address (geo_unit_id) where valid_to is null;
create index devotee_address_location on core.devotee_address using gist (location);

create trigger devotee_address_set_updated before update on core.devotee_address
  for each row execute function core.tg_set_updated();
create trigger devotee_address_audit after insert or update or delete on core.devotee_address
  for each row execute function audit.tg_log_change();
create trigger devotee_address_no_delete before delete on core.devotee_address
  for each row execute function core.tg_block_delete();

alter table core.devotee_address enable row level security;
revoke all on core.devotee_address from public, anon, authenticated;

-- Rough centres so the map picker opens somewhere sensible before admins set
-- better ones. Only filled where nothing is set yet.
update core.geo_unit g set centre = extensions.st_setsrid(extensions.st_makepoint(78.9629, 22.5937), 4326)::extensions.geography
where g.level_id = 1 and g.name = 'India' and g.centre is null;
update core.geo_unit g set centre = extensions.st_setsrid(extensions.st_makepoint(71.1924, 22.2587), 4326)::extensions.geography
where g.level_id = 2 and g.name = 'Gujarat' and g.centre is null;

-- =============================================================================
-- Scope (Q8): branch, home address or temporary address
-- =============================================================================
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
                   and core.branch_in_scope(a.branch_id))
      or exists (select 1 from core.devotee_address d
                 where d.devotee_id = p_devotee_id and d.valid_to is null
                   and d.address_type in ('current_residential', 'temporary')
                   and core.geo_in_scope(d.geo_unit_id));
$$;

-- =============================================================================
-- Helpers
-- =============================================================================

-- The ancestor of a place at a level ('city', 'district'...), or null.
create or replace function core.geo_ancestor_at(p_geo_unit_id uuid, p_level text)
returns uuid
language sql
stable
security definer
set search_path = extensions
as $$
  select a.id
  from core.geo_unit g
  join core.geo_unit a on g.path <@ a.path
  join core.geo_level l on l.id = a.level_id
  where g.id = p_geo_unit_id and l.code = p_level;
$$;

-- Validate the editable fields of an address (only the keys present).
create or replace function core.address_check(p jsonb, p_type text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_lat double precision;
  v_lng double precision;
begin
  if p ? 'geo_unit_id' then
    if nullif(p ->> 'geo_unit_id', '') is null then
      raise exception 'choose the place of the address' using errcode = 'invalid_parameter_value';
    end if;
    if not exists (select 1 from core.geo_unit where id = (p ->> 'geo_unit_id')::uuid and is_active) then
      raise exception 'that place was not found or is turned off' using errcode = 'invalid_parameter_value';
    end if;
  end if;
  if p_type in ('permanent', 'current_residential') and p ? 'house_ownership'
     and nullif(p ->> 'house_ownership', '') is null then
    raise exception 'house ownership is required for this address' using errcode = 'invalid_parameter_value';
  end if;
  if p ? 'latitude' or p ? 'longitude' then
    v_lat := nullif(p ->> 'latitude', '')::double precision;
    v_lng := nullif(p ->> 'longitude', '')::double precision;
    if (v_lat is null) <> (v_lng is null) then
      raise exception 'give both latitude and longitude' using errcode = 'invalid_parameter_value';
    end if;
    if v_lat is not null and (v_lat not between -90 and 90 or v_lng not between -180 and 180) then
      raise exception 'the map point is not valid' using errcode = 'invalid_parameter_value';
    end if;
  end if;
end;
$$;

-- Build the point for a jsonb address, or null.
create or replace function core.address_point(p jsonb)
returns extensions.geography
language sql
immutable
set search_path = ''
as $$
  select case
    when nullif(p ->> 'latitude', '') is null then null
    else extensions.st_setsrid(
           extensions.st_makepoint((p ->> 'longitude')::double precision, (p ->> 'latitude')::double precision),
           4326)::extensions.geography
  end;
$$;

-- Insert a new address row from jsonb.
create or replace function core.address_insert(
  p_devotee_id uuid, p_type text, p jsonb, p_from date, p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_point extensions.geography;
begin
  perform core.address_check(p || jsonb_build_object('geo_unit_id', coalesce(p ->> 'geo_unit_id', '')), p_type);
  v_point := core.address_point(p);
  if p_type in ('permanent', 'current_residential') and nullif(p ->> 'house_ownership', '') is null then
    raise exception 'house ownership is required for this address' using errcode = 'invalid_parameter_value';
  end if;
  if p_from > current_date then
    raise exception 'an address cannot start in the future' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.devotee_address (
    devotee_id, address_type, house_ownership, geo_unit_id, landmark, full_address, postal_code,
    location, location_source, valid_from, change_reason,
    stay_reason, employment_location, expected_return_date)
  values (
    p_devotee_id, p_type,
    case when p_type = 'business' then null else nullif(p ->> 'house_ownership', '') end,
    (p ->> 'geo_unit_id')::uuid,
    nullif(btrim(p ->> 'landmark'), ''),
    nullif(btrim(p ->> 'full_address'), ''),
    nullif(upper(btrim(p ->> 'postal_code')), ''),
    v_point,
    case when v_point is null then null else coalesce(nullif(p ->> 'location_source', ''), 'map_pin') end,
    p_from,
    nullif(btrim(p_reason), ''),
    nullif(p ->> 'stay_reason', ''),
    nullif(btrim(p ->> 'employment_location'), ''),
    nullif(p ->> 'expected_return_date', '')::date)
  returning id into v_id;
  return v_id;
end;
$$;

-- The devotee an address belongs to, after checking the caller may act on it.
create or replace function core.require_address_access(p_address_id uuid, p_permission text)
returns core.devotee_address
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r core.devotee_address;
begin
  select * into r from core.devotee_address where id = p_address_id;
  if r.id is null then
    raise exception 'address not found' using errcode = 'no_data_found';
  end if;
  perform core.require_devotee_access(r.devotee_id, p_permission);
  if p_permission <> 'devotee.read'
     and (select record_status from core.devotee where id = r.devotee_id) <> 'active' then
    raise exception 'only active records can be changed' using errcode = 'invalid_parameter_value';
  end if;
  return r;
end;
$$;

revoke execute on function core.geo_ancestor_at(uuid, text)                  from public, anon, authenticated;
revoke execute on function core.address_check(jsonb, text)                   from public, anon, authenticated;
revoke execute on function core.address_point(jsonb)                         from public, anon, authenticated;
revoke execute on function core.address_insert(uuid, text, jsonb, date, text) from public, anon, authenticated;
revoke execute on function core.require_address_access(uuid, text)           from public, anon, authenticated;

-- =============================================================================
-- API
-- =============================================================================

-- A devotee's addresses (current first, then history when asked), with the
-- computed "outside home city" and "outside branch area" flags. Coordinates
-- only with location.view_coordinates.
create or replace function public.devotee_addresses(p_devotee_id uuid, p_include_history boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  v_self boolean;
  v_coords boolean := core.has_permission('location.view_coordinates');
  v_res core.devotee_address;
  v_perm core.devotee_address;
  v_res_city uuid;
  v_perm_city uuid;
  v_outside_city boolean;
  v_outside_branch boolean;
  v_list jsonb;
begin
  v_self := core.has_permission('self.read')
            and exists (select 1 from core.app_user u where u.id = auth.uid() and u.devotee_id = p_devotee_id);
  if not v_self then
    perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  end if;

  select * into v_res from core.devotee_address
  where devotee_id = p_devotee_id and address_type = 'current_residential' and valid_to is null;
  select * into v_perm from core.devotee_address
  where devotee_id = p_devotee_id and address_type = 'permanent' and valid_to is null;

  -- BR-14: compare cities, or districts where a city is not recorded.
  if v_res.id is not null and v_perm.id is not null then
    v_res_city  := coalesce(core.geo_ancestor_at(v_res.geo_unit_id, 'city'),  core.geo_ancestor_at(v_res.geo_unit_id, 'district'));
    v_perm_city := coalesce(core.geo_ancestor_at(v_perm.geo_unit_id, 'city'), core.geo_ancestor_at(v_perm.geo_unit_id, 'district'));
    if v_res_city is not null and v_perm_city is not null then
      v_outside_city := v_res_city <> v_perm_city;
    end if;
  end if;

  if v_res.id is not null then
    select not exists (
             select 1
             from core.devotee_branch_assignment a
             join core.branch_coverage c on c.branch_id = a.branch_id and c.valid_to is null
             join core.geo_unit cg on cg.id = c.geo_unit_id
             join core.geo_unit rg on rg.id = v_res.geo_unit_id
             where a.devotee_id = p_devotee_id and a.valid_to is null and rg.path <@ cg.path)
      into v_outside_branch
    where exists (select 1 from core.devotee_branch_assignment a
                  join core.branch_coverage c on c.branch_id = a.branch_id and c.valid_to is null
                  where a.devotee_id = p_devotee_id and a.valid_to is null);
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', d.id,
           'address_type', d.address_type,
           'house_ownership', d.house_ownership,
           'geo_unit_id', d.geo_unit_id,
           'place', core.geo_full_name(d.geo_unit_id, false),
           'place_gu', core.geo_full_name(d.geo_unit_id, true),
           'landmark', d.landmark,
           'full_address', d.full_address,
           'postal_code', d.postal_code,
           'has_location', d.location is not null,
           'latitude',  case when v_coords and d.location is not null then st_y(d.location::geometry) end,
           'longitude', case when v_coords and d.location is not null then st_x(d.location::geometry) end,
           'location_source', d.location_source,
           'verification_status', d.verification_status,
           'verified_at', d.verified_at,
           'valid_from', d.valid_from,
           'valid_to', d.valid_to,
           'change_reason', d.change_reason,
           'stay_reason', d.stay_reason,
           'employment_location', d.employment_location,
           'expected_return_date', d.expected_return_date,
           'actual_return_date', d.actual_return_date)
         order by (d.valid_to is null) desc,
                  array_position(array['current_residential', 'permanent', 'temporary', 'business'], d.address_type),
                  d.valid_from desc, d.created_at desc), '[]'::jsonb)
    into v_list
  from core.devotee_address d
  where d.devotee_id = p_devotee_id
    and (p_include_history or d.valid_to is null);

  return jsonb_build_object(
    'addresses', v_list,
    'outside_home_city', v_outside_city,
    'outside_branch_area', v_outside_branch,
    'can_edit', not v_self and core.has_permission('devotee.update') and core.devotee_in_scope(p_devotee_id)
                and (select record_status from core.devotee where id = p_devotee_id) = 'active',
    'can_view_coordinates', v_coords);
end;
$$;

-- Add an address. A second permanent or residential address must go through
-- a change instead, so the first one is closed with a date and reason.
create or replace function public.devotee_address_add(p_devotee_id uuid, p jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_type text := p ->> 'address_type';
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.update');
  if (select record_status from core.devotee where id = p_devotee_id) <> 'active' then
    raise exception 'only active records can be changed' using errcode = 'invalid_parameter_value';
  end if;
  if v_type is null or v_type not in ('permanent', 'current_residential', 'temporary', 'business') then
    raise exception 'choose the type of address' using errcode = 'invalid_parameter_value';
  end if;
  if v_type in ('permanent', 'current_residential') and exists (
       select 1 from core.devotee_address
       where devotee_id = p_devotee_id and address_type = v_type and valid_to is null) then
    raise exception 'this devotee already has a current address of this type; change it instead'
      using errcode = 'unique_violation';
  end if;
  return core.address_insert(p_devotee_id, v_type, p,
                             coalesce(nullif(p ->> 'valid_from', '')::date, current_date), null);
end;
$$;

-- BR-10: close the current address on p_from and open the new one.
create or replace function public.devotee_address_change(
  p_address_id uuid, p jsonb, p_reason text, p_from date default current_date
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.devotee_address := core.require_address_access(p_address_id, 'devotee.update');
  v_from date := coalesce(p_from, current_date);
begin
  if r.valid_to is not null then
    raise exception 'this address has already ended' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason for the change' using errcode = 'invalid_parameter_value';
  end if;
  if v_from < r.valid_from then
    raise exception 'the change cannot be before the current address started (%)', r.valid_from
      using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_address set valid_to = v_from where id = r.id;
  return core.address_insert(r.devotee_id, r.address_type, p, v_from, p_reason);
end;
$$;

-- Fix a typing mistake, place or move the map pin, or update the "living
-- away" details, in place. Only the keys present change; the audit log keeps
-- the old values. Moving to another place is a change, not a correction.
create or replace function public.devotee_address_correct(p_address_id uuid, p jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.devotee_address := core.require_address_access(p_address_id, 'devotee.update');
  v_point extensions.geography;
begin
  if r.valid_to is not null then
    raise exception 'an ended address cannot be changed' using errcode = 'invalid_parameter_value';
  end if;
  perform core.address_check(p, r.address_type);
  v_point := core.address_point(p);
  update core.devotee_address d set
    geo_unit_id          = case when p ? 'geo_unit_id' then (p ->> 'geo_unit_id')::uuid else d.geo_unit_id end,
    house_ownership      = case when p ? 'house_ownership' and d.address_type <> 'business'
                                then nullif(p ->> 'house_ownership', '') else d.house_ownership end,
    landmark             = case when p ? 'landmark' then nullif(btrim(p ->> 'landmark'), '') else d.landmark end,
    full_address         = case when p ? 'full_address' then nullif(btrim(p ->> 'full_address'), '') else d.full_address end,
    postal_code          = case when p ? 'postal_code' then nullif(upper(btrim(p ->> 'postal_code')), '') else d.postal_code end,
    location             = case when p ? 'latitude' then v_point else d.location end,
    location_source      = case when p ? 'latitude'
                                then case when v_point is null then null
                                          else coalesce(nullif(p ->> 'location_source', ''), 'map_pin') end
                                else d.location_source end,
    stay_reason          = case when p ? 'stay_reason' then nullif(p ->> 'stay_reason', '') else d.stay_reason end,
    employment_location  = case when p ? 'employment_location' then nullif(btrim(p ->> 'employment_location'), '') else d.employment_location end,
    expected_return_date = case when p ? 'expected_return_date' then nullif(p ->> 'expected_return_date', '')::date else d.expected_return_date end,
    -- A corrected address has to be checked again.
    verification_status  = 'unverified',
    verified_by          = null,
    verified_at          = null
  where d.id = r.id;
end;
$$;

-- End a temporary or business address (for example, back home from a
-- hostel). Permanent and residential addresses are changed, not ended.
create or replace function public.devotee_address_end(p_address_id uuid, p_reason text, p_on date default current_date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.devotee_address := core.require_address_access(p_address_id, 'devotee.update');
  v_on date := coalesce(p_on, current_date);
begin
  if r.valid_to is not null then
    raise exception 'this address has already ended' using errcode = 'invalid_parameter_value';
  end if;
  if r.address_type not in ('temporary', 'business') then
    raise exception 'a permanent or residential address is changed, not ended' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  if v_on < r.valid_from or v_on > current_date then
    raise exception 'the end date must be between the start date and today' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_address set
    valid_to = v_on,
    change_reason = btrim(p_reason),
    actual_return_date = case when address_type = 'temporary' then v_on end
  where id = r.id;
end;
$$;

-- ADDR-04: mark an address verified, needing correction, or unverified.
create or replace function public.devotee_address_verify(p_address_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.devotee_address := core.require_address_access(p_address_id, 'devotee.update');
begin
  if p_status not in ('unverified', 'verified', 'needs_correction') then
    raise exception 'unknown verification status' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_address set
    verification_status = p_status,
    verified_by = case when p_status = 'unverified' then null else auth.uid() end,
    verified_at = case when p_status = 'unverified' then null else now() end
  where id = r.id;
end;
$$;

-- Where the map picker opens for a place: its own centre or the nearest
-- ancestor's, with a zoom that suits the level. Geography is not personal.
create or replace function public.geo_centre(p_geo_unit_id uuid)
returns table (latitude double precision, longitude double precision, zoom double precision)
language plpgsql
stable
security definer
set search_path = extensions
as $$
begin
  perform core.require_active_user();
  return query
  select st_y(a.centre::geometry), st_x(a.centre::geometry),
         (array[4, 6, 9, 12, 14])[a.level_id]::double precision
  from core.geo_unit g
  join core.geo_unit a on g.path <@ a.path
  where g.id = p_geo_unit_id and a.centre is not null
  order by nlevel(a.path) desc
  limit 1;
end;
$$;

revoke execute on function public.devotee_addresses(uuid, boolean)              from public, anon;
revoke execute on function public.devotee_address_add(uuid, jsonb)              from public, anon;
revoke execute on function public.devotee_address_change(uuid, jsonb, text, date) from public, anon;
revoke execute on function public.devotee_address_correct(uuid, jsonb)          from public, anon;
revoke execute on function public.devotee_address_end(uuid, text, date)         from public, anon;
revoke execute on function public.devotee_address_verify(uuid, text)            from public, anon;
revoke execute on function public.geo_centre(uuid)                              from public, anon;
grant execute on function public.devotee_addresses(uuid, boolean)              to authenticated;
grant execute on function public.devotee_address_add(uuid, jsonb)              to authenticated;
grant execute on function public.devotee_address_change(uuid, jsonb, text, date) to authenticated;
grant execute on function public.devotee_address_correct(uuid, jsonb)          to authenticated;
grant execute on function public.devotee_address_end(uuid, text, date)         to authenticated;
grant execute on function public.devotee_address_verify(uuid, text)            to authenticated;
grant execute on function public.geo_centre(uuid)                              to authenticated;
