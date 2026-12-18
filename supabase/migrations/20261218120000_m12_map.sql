-- =============================================================================
-- M12: devotee map (MAP-01 map, MAP-02 filters, MAP-03 marker summary card).
--
-- public.map_points returns the pins inside the visible part of the map:
-- current addresses that have a point, of the chosen address types, for
-- devotees in the caller's areas who match the same filters as the devotee
-- search (M10). When there are more pins than the app can draw, it returns
-- counts per grid cell instead, and the app asks again as the user zooms in.
--
-- public.map_card returns what the summary card shows for one pin.
--
-- Rules:
--   * The map needs map.view and location.view_coordinates, because every
--     pin is a coordinate (BR-42). Without coordinates there is no map.
--   * Only devotees in the caller's areas (same rule as everywhere else).
--   * Deceased and archived devotees are left out unless the filters ask for
--     them (BR-23); archived needs devotee.archive as in the search.
--   * Admin-only filters (association status, category, family) need their
--     permission, exactly as in devotee_find.
--   * On the map the place filter and the address types apply to the pin
--     itself: "temporary addresses in Mumbai" shows pins in Mumbai only.
-- =============================================================================

create or replace function core.map_require_access()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('map.view');
  if not core.has_permission('location.view_coordinates') then
    raise exception 'you may not see locations on the map' using errcode = 'insufficient_privilege';
  end if;
end;
$$;

create or replace function public.map_points(
  p_west double precision,
  p_south double precision,
  p_east double precision,
  p_north double precision,
  p_filters jsonb default '{}',
  p_limit integer default 3000
)
returns jsonb
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  f jsonb;
  v_limit int := least(greatest(coalesce(p_limit, 3000), 1), 5000);
  v_box geography;
  v_global boolean;
  v_branches uuid[];
  v_paths ltree[];
  v_archived boolean;
  v_life text;
  v_types text[];
  v_branch_ids uuid[];
  v_gender text;
  v_dob_max date;
  v_dob_min date;
  v_blood text[];
  v_geo_path ltree;
  v_assoc text[];
  v_cats uuid[];
  v_sants uuid[];
  v_sevas uuid[];
  v_langs text[];
  v_family uuid;
  v_away boolean;
  v_q text;
  v_patterns text[];
  v_longest text;
  v_digits text;
  v_cand uuid[];
  v_total bigint;
  v_cell double precision;
  v_points jsonb;
  v_clusters jsonb;
begin
  perform core.map_require_access();
  f := core.search_filters_check(p_filters);

  if p_west is null or p_south is null or p_east is null or p_north is null
     or p_south not between -90 and 90 or p_north not between -90 and 90
     or p_west not between -180 and 180 or p_east not between -180 and 180
     or p_south >= p_north or p_west >= p_east then
    raise exception 'the map area is not valid' using errcode = '22023';
  end if;

  v_archived := coalesce((f ->> 'archived')::boolean, false);
  v_life := coalesce(f ->> 'life', 'alive');
  v_types := coalesce(core.search_text_array('address_types', f -> 'address_types'),
                      array['current_residential', 'temporary']);
  v_branch_ids := core.search_uuid_array('branch_ids', f -> 'branch_ids');
  v_gender := f ->> 'gender';
  v_blood := core.search_text_array('blood_groups', f -> 'blood_groups');
  v_assoc := core.search_text_array('association', f -> 'association');
  v_cats := core.search_uuid_array('category_ids', f -> 'category_ids');
  v_sants := core.search_uuid_array('sant_ids', f -> 'sant_ids');
  v_sevas := core.search_uuid_array('seva_type_ids', f -> 'seva_type_ids');
  v_langs := core.search_text_array('languages', f -> 'languages');
  v_family := (f ->> 'family_id')::uuid;
  v_away := (f ->> 'living_away')::boolean;
  v_q := lower(f ->> 'q');

  -- Same permission rules as the devotee search.
  if v_archived and not core.has_permission('devotee.archive') then
    raise exception 'you may not see archived records' using errcode = '42501';
  end if;
  if v_assoc is not null and not core.has_permission('devotee.association_status.read') then
    raise exception 'you may not filter by association status' using errcode = '42501';
  end if;
  if v_cats is not null and not core.has_permission('category.read') then
    raise exception 'you may not filter by category' using errcode = '42501';
  end if;
  if v_family is not null and not core.has_permission('family.read') then
    raise exception 'you may not filter by family' using errcode = '42501';
  end if;

  if f ? 'geo_unit_id' then
    select g.path into v_geo_path from core.geo_unit g where g.id = (f ->> 'geo_unit_id')::uuid;
    if v_geo_path is null then
      raise exception 'that place does not exist' using errcode = '22023';
    end if;
  end if;
  if f ? 'age_min' then
    v_dob_max := (current_date - make_interval(years => (f ->> 'age_min')::int))::date;
  end if;
  if f ? 'age_max' then
    v_dob_min := (current_date - make_interval(years => (f ->> 'age_max')::int + 1))::date + 1;
  end if;
  -- Free text: matching ids first, each way with its own index (as in
  -- devotee_find).
  if v_q is not null then
    v_patterns := array(
      select '%' || replace(replace(replace(t, '\', '\\'), '%', '\%'), '_', '\_') || '%'
      from regexp_split_to_table(v_q, '\s+') t where t <> '' limit 6);
    select p into v_longest from unnest(v_patterns) p order by length(p) desc limit 1;
    v_digits := regexp_replace(v_q, '[^0-9]', '', 'g');
    v_cand := array(
      select d.id from core.devotee d
      where d.search_text like v_longest and d.search_text like all (v_patterns)
      union
      select c.devotee_id from core.devotee_contact c
      where length(v_digits) >= 4 and v_q !~ '[a-z]'
        and c.contact_type in ('mobile', 'landline') and c.value like '%' || v_digits || '%'
      union
      select m.devotee_id
      from core.family fa
      join core.family_membership m on m.family_id = fa.id and m.valid_to is null
      where core.has_permission('family.read')
        and (lower(fa.family_name) like v_longest and lower(fa.family_name) like all (v_patterns)
             or lower(fa.family_code) = v_q));
  end if;

  v_global := core.has_global_scope();
  if not v_global then
    v_branches := array(select s.branch_id from core.user_geo_scope s
                        where s.user_id = auth.uid() and s.branch_id is not null);
    v_paths := array(select core.scope_paths());
  end if;

  v_box := st_makeenvelope(p_west, p_south, p_east, p_north, 4326)::geography;

  v_cell := greatest(p_east - p_west, p_north - p_south) / 40;

  with scoped as materialized (
    select a.devotee_id from core.devotee_branch_assignment a
    where not v_global and a.valid_to is null and a.branch_id = any (v_branches)
    union
    select s.devotee_id from core.devotee_address s join core.geo_unit g on g.id = s.geo_unit_id
    where not v_global and s.valid_to is null
      and s.address_type in ('current_residential', 'temporary') and g.path <@ v_paths
  ), pin as materialized (
    select x.id as address_id, x.devotee_id, x.address_type, d.life_status = 'deceased' as deceased,
           st_y(x.location::geometry) as lat, st_x(x.location::geometry) as lng
    from core.devotee_address x
    join core.devotee d on d.id = x.devotee_id
    left join core.devotee_branch_assignment a on a.devotee_id = d.id and a.valid_to is null
    where x.valid_to is null
      and x.location is not null
      and x.location && v_box
      and st_intersects(x.location, v_box)
      and x.address_type = any (v_types)
      and (d.record_status = 'active' or (v_archived and d.record_status = 'archived'))
      and (v_life = 'any' or d.life_status = v_life)
      -- The caller's areas.
      and (v_global or d.id in (select devotee_id from scoped))
      -- The pin's own place.
      and (v_geo_path is null
           or exists (select 1 from core.geo_unit g where g.id = x.geo_unit_id and g.path <@ v_geo_path))
      and (v_q is null or d.id in (select unnest(v_cand)))
      and (v_branch_ids is null or a.branch_id = any (v_branch_ids))
      and (v_gender is null or d.gender = v_gender)
      and (v_dob_max is null or d.date_of_birth <= v_dob_max)
      and (v_dob_min is null or d.date_of_birth >= v_dob_min)
      and (v_blood is null or d.blood_group = any (v_blood))
      and (v_assoc is null or exists (select 1 from core.devotee_admin_profile p
                                       where p.devotee_id = d.id and p.association_status = any (v_assoc)))
      and (v_cats is null or exists (select 1 from core.devotee_admin_profile p
                                      where p.devotee_id = d.id and p.current_category_id = any (v_cats)))
      and (v_sants is null or exists (select 1 from core.devotee_sant s
                                       where s.devotee_id = d.id and s.valid_to is null and s.sant_id = any (v_sants)))
      and (v_sevas is null or exists (select 1 from core.devotee_seva s
                                       where s.devotee_id = d.id and s.valid_to is null
                                         and s.seva_type_id = any (v_sevas)))
      and (v_langs is null or exists (select 1 from core.devotee_language l
                                       where l.devotee_id = d.id and l.language = any (v_langs)))
      and (v_family is null or exists (select 1 from core.family_membership m
                                        where m.devotee_id = d.id and m.valid_to is null and m.family_id = v_family))
      and (v_away is null or v_away = exists (select 1 from core.devotee_address t
                                              where t.devotee_id = d.id and t.valid_to is null
                                                and t.address_type = 'temporary'))
  ), n as (
    select count(*) as total from pin
  )
  select n.total,
         case when n.total <= v_limit then
           (select coalesce(jsonb_agg(jsonb_build_object(
                     'address_id', p.address_id,
                     'devotee_id', p.devotee_id,
                     'address_type', p.address_type,
                     'deceased', p.deceased,
                     'latitude', p.lat,
                     'longitude', p.lng) order by p.address_id), '[]'::jsonb)
            from pin p)
         end,
         -- Too many to draw: counts on a grid of about 40 cells across the area.
         case when n.total > v_limit then
           (select coalesce(jsonb_agg(jsonb_build_object(
                     'count', c.cnt, 'latitude', c.lat, 'longitude', c.lng) order by c.cnt desc), '[]'::jsonb)
            from (select count(*) as cnt, avg(p.lat) as lat, avg(p.lng) as lng
                  from pin p
                  group by floor(p.lng / v_cell), floor(p.lat / v_cell)) c)
         end
    into v_total, v_points, v_clusters
  from n;

  return jsonb_build_object(
    'mode', case when v_total <= v_limit then 'points' else 'clusters' end,
    'total', v_total,
    'points', coalesce(v_points, '[]'::jsonb),
    'clusters', coalesce(v_clusters, '[]'::jsonb),
    'filters', f);
end;
$$;

-- The marker summary card (MAP-03). Only for a pin the caller could see.
create or replace function public.map_card(p_address_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  x core.devotee_address;
  d core.devotee;
  v_out jsonb;
begin
  perform core.map_require_access();

  select * into x from core.devotee_address a
  where a.id = p_address_id and a.valid_to is null and a.location is not null;
  if found then
    select * into d from core.devotee v where v.id = x.devotee_id;
  end if;
  if x.id is null
     or not (d.record_status = 'active' or (d.record_status = 'archived' and core.has_permission('devotee.archive')))
     or not core.devotee_in_scope(d.id) then
    raise exception 'that pin is not on your map' using errcode = 'P0002';
  end if;

  select jsonb_build_object(
    'address_id', x.id,
    'devotee_id', d.id,
    'devotee_code', d.devotee_code,
    'full_name', core.devotee_full_name(d.first_name, d.middle_name, d.surname),
    'full_name_gu', core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
    'gender', d.gender,
    'age', date_part('year', age(d.date_of_birth))::int,
    'life_status', d.life_status,
    'record_status', d.record_status,
    'branch_name', b.name,
    'branch_name_gu', b.name_gu,
    'category', case when core.has_permission('category.read') and c.id is not null
                     then jsonb_build_object('id', c.id, 'name', c.name, 'name_gu', c.name_gu) end,
    'association_status', case when core.has_permission('devotee.association_status.read')
                               then ap.association_status end,
    'mobile', (select k.value from core.devotee_contact k
               where k.devotee_id = d.id and k.contact_type = 'mobile'
               order by k.is_primary desc, k.created_at limit 1),
    'whatsapp', (select k.value from core.devotee_contact k
                 where k.devotee_id = d.id and k.is_whatsapp
                 order by k.is_primary desc, k.created_at limit 1),
    'can_view_photo', core.can_view_photo(d.id),
    'address', jsonb_build_object(
      'address_type', x.address_type,
      'place', core.geo_full_name(x.geo_unit_id),
      'place_gu', core.geo_full_name(x.geo_unit_id, true),
      'full_address', x.full_address,
      'landmark', x.landmark,
      'postal_code', x.postal_code,
      'stay_reason', x.stay_reason,
      'expected_return_date', x.expected_return_date,
      'latitude', st_y(x.location::geometry),
      'longitude', st_x(x.location::geometry))
  ) into v_out
  from (select 1) one
  left join core.devotee_branch_assignment ba on ba.devotee_id = d.id and ba.valid_to is null
  left join core.branch b on b.id = ba.branch_id
  left join core.devotee_admin_profile ap on ap.devotee_id = d.id
  left join core.category c on c.id = ap.current_category_id;

  return v_out;
end;
$$;

do $$
declare
  fn text;
begin
  execute 'revoke execute on function core.map_require_access() from public, anon, authenticated';
  foreach fn in array array[
    'public.map_points(double precision, double precision, double precision, double precision, jsonb, integer)',
    'public.map_card(uuid)'
  ] loop
    execute format('revoke execute on function %s from public, anon', fn);
    execute format('grant execute on function %s to authenticated, service_role', fn);
  end loop;
end $$;
