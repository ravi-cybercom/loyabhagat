-- =============================================================================
-- M13: dashboard (DASH-01 stat cards and charts, DASH-02 filters, DASH-03
-- report detail with drill-down to the devotee list).
--
-- core.search_matching is the one place that turns search filters into the
-- devotees a caller may see. The devotee search (devotee_find) and the
-- dashboard both use it, so a number on the dashboard and the length of the
-- list it opens always agree for the same filters.
--
-- Two filters are new (DASH-02 and the new stat cards):
--   ownership          house ownership of the current home address
--   outside_home_city  true: the current home is in another city than the
--                      permanent (native) address; false: it is not, or one
--                      of them is missing. Computed on reading (BR-14), and it
--                      never changes anyone's status by itself.
--
-- Rules:
--   * The dashboard needs dashboard.view and counts only the caller's areas.
--   * Deceased devotees are counted only in their own card unless the life
--     filter asks for them, and never in the association totals (BR-23).
--   * Association counts need devotee.association_status.read and category
--     counts need category.read; without them those parts come back null.
--   * Pending registrations follow the review rules of M11 and need
--     registration.review; the filters do not apply to them.
-- =============================================================================

-- The city or village (level 4) a place lies in, or null above that level.
create or replace function core.geo_city_id(p_geo_unit_id uuid)
returns uuid
language sql
stable
set search_path = extensions
as $$
  select a.id
  from core.geo_unit g
  join core.geo_unit a on a.path @> g.path and a.level_id = 4
  where g.id = p_geo_unit_id;
$$;

create or replace function core.search_filters_check(p_filters jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  k text;
  v jsonb;
  out jsonb := '{}';
begin
  if p_filters is null then
    return out;
  end if;
  if jsonb_typeof(p_filters) <> 'object' then
    raise exception 'filters must be an object' using errcode = '22023';
  end if;
  for k, v in select * from jsonb_each(p_filters) loop
    continue when jsonb_typeof(v) = 'null';
    case k
      when 'q' then
        if jsonb_typeof(v) <> 'string' or length(v #>> '{}') > 100 then
          raise exception 'filter q must be text of up to 100 characters' using errcode = '22023';
        end if;
        continue when btrim(v #>> '{}') = '';
        v := to_jsonb(btrim(v #>> '{}'));
      when 'geo_unit_id', 'family_id' then
        if jsonb_typeof(v) <> 'string' then
          raise exception 'filter % must be an id', k using errcode = '22023';
        end if;
        begin
          perform (v #>> '{}')::uuid;
        exception when invalid_text_representation then
          raise exception 'filter % must be an id', k using errcode = '22023';
        end;
      when 'branch_ids', 'category_ids', 'sant_ids', 'seva_type_ids' then
        continue when core.search_uuid_array(k, v) is null;
      when 'address_types' then
        continue when core.search_text_array(k, v,
          array['permanent', 'current_residential', 'temporary', 'business']) is null;
      when 'blood_groups' then
        continue when core.search_text_array(k, v,
          array['A+','A-','B+','B-','AB+','AB-','O+','O-','unknown']) is null;
      when 'association' then
        continue when core.search_text_array(k, v,
          array['active', 'inactive', 'temporarily_away', 'under_review']) is null;
      when 'languages' then
        continue when core.search_text_array(k, v) is null;
      when 'gender' then
        if v #>> '{}' not in ('male', 'female') or jsonb_typeof(v) <> 'string' then
          raise exception 'filter gender must be male or female' using errcode = '22023';
        end if;
      when 'life' then
        if jsonb_typeof(v) <> 'string' or v #>> '{}' not in ('alive', 'deceased', 'any') then
          raise exception 'filter life must be alive, deceased or any' using errcode = '22023';
        end if;
      when 'age_min', 'age_max' then
        if jsonb_typeof(v) <> 'number' or (v #>> '{}')::numeric not between 0 and 130
           or (v #>> '{}')::numeric <> trunc((v #>> '{}')::numeric) then
          raise exception 'filter % must be a whole number of years from 0 to 130', k using errcode = '22023';
        end if;
      when 'ownership' then
        continue when core.search_text_array(k, v,
          array['owned', 'rented', 'family_owned', 'other', 'unknown']) is null;
      when 'archived', 'living_away', 'outside_home_city' then
        if jsonb_typeof(v) <> 'boolean' then
          raise exception 'filter % must be true or false', k using errcode = '22023';
        end if;
      else
        raise exception 'unknown filter %', k using errcode = '22023';
    end case;
    out := out || jsonb_build_object(k, v);
  end loop;
  if (out ->> 'age_min')::int > (out ->> 'age_max')::int then
    raise exception 'the lowest age is above the highest age' using errcode = '22023';
  end if;
  return out;
end;
$$;

-- -----------------------------------------------------------------------------
-- The devotees that match a set of filters, inside the caller's areas.
-- Filters that read admin-only data need their permission.
-- -----------------------------------------------------------------------------
create or replace function core.search_matching(p_filters jsonb)
returns setof uuid
language plpgsql
stable
security definer
set search_path = extensions
set pg_trgm.word_similarity_threshold = 0.5
as $$
declare
  f jsonb := core.search_filters_check(p_filters);
  v_global boolean;
  v_branches uuid[];
  v_paths ltree[];
  v_archived boolean := coalesce((f ->> 'archived')::boolean, false);
  v_life text := coalesce(f ->> 'life', 'alive');
  v_branch_ids uuid[] := core.search_uuid_array('branch_ids', f -> 'branch_ids');
  v_gender text := f ->> 'gender';
  v_dob_max date;
  v_dob_min date;
  v_blood text[] := core.search_text_array('blood_groups', f -> 'blood_groups');
  v_geo_path ltree;
  v_addr_types text[] := coalesce(core.search_text_array('address_types', f -> 'address_types'),
                                  array['current_residential', 'temporary']);
  v_assoc text[] := core.search_text_array('association', f -> 'association');
  v_cats uuid[] := core.search_uuid_array('category_ids', f -> 'category_ids');
  v_sants uuid[] := core.search_uuid_array('sant_ids', f -> 'sant_ids');
  v_sevas uuid[] := core.search_uuid_array('seva_type_ids', f -> 'seva_type_ids');
  v_langs text[] := core.search_text_array('languages', f -> 'languages');
  v_family uuid := (f ->> 'family_id')::uuid;
  v_away boolean := (f ->> 'living_away')::boolean;
  v_owner text[] := core.search_text_array('ownership', f -> 'ownership');
  v_outside boolean := (f ->> 'outside_home_city')::boolean;
  v_q text := lower(f ->> 'q');
  v_tokens text[];
  v_patterns text[];
  v_longest text;
  v_digits text;
  v_cand uuid[];
  v_where text := '';
begin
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

  -- The caller's areas, worked out once rather than per row.
  v_global := core.has_global_scope();
  if not v_global then
    v_branches := array(select s.branch_id from core.user_geo_scope s
                        where s.user_id = auth.uid() and s.branch_id is not null);
    v_paths := array(select core.scope_paths());
  end if;

  -- Free text: find the matching ids first, each way with its own index.
  if v_q is not null then
    v_tokens := array(select t from regexp_split_to_table(v_q, '\s+') t where t <> '' limit 6);
    v_patterns := array(select '%' || replace(replace(replace(t, '\', '\\'), '%', '\%'), '_', '\_') || '%'
                        from unnest(v_tokens) t);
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
      select c.devotee_id from core.devotee_contact c
      where v_q like '%@%' and c.contact_type = 'email' and c.value = v_q
      union
      select m.devotee_id
      from core.family fa
      join core.family_membership m on m.family_id = fa.id and m.valid_to is null
      where core.has_permission('family.read')
        and (lower(fa.family_name) like v_longest and lower(fa.family_name) like all (v_patterns)
             or lower(fa.family_code) = v_q)
      union
      -- Spelling variants (Patel, Patil) for one word of four letters or more.
      select d.id from core.devotee d
      where cardinality(v_tokens) = 1 and length(v_q) >= 4 and v_q ~ '^[^0-9]+$'
        and v_q <% d.search_text
    );
  end if;

  if not v_global then
    v_where := v_where || $w$
      and (a.branch_id = any ($2)
           or exists (select 1 from core.devotee_address x join core.geo_unit g on g.id = x.geo_unit_id
                      where x.devotee_id = d.id and x.valid_to is null
                        and x.address_type in ('current_residential', 'temporary')
                        and g.path <@ $3))$w$;
  end if;
  if v_q is not null then
    v_where := v_where || ' and d.id in (select unnest($20))';
  end if;
  if v_branch_ids is not null then
    v_where := v_where || ' and a.branch_id = any ($6)';
  end if;
  if v_gender is not null then
    v_where := v_where || ' and d.gender = $7';
  end if;
  if v_dob_max is not null then
    v_where := v_where || ' and d.date_of_birth <= $8';
  end if;
  if v_dob_min is not null then
    v_where := v_where || ' and d.date_of_birth >= $9';
  end if;
  if v_blood is not null then
    v_where := v_where || ' and d.blood_group = any ($10)';
  end if;
  if v_geo_path is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_address x join core.geo_unit g on g.id = x.geo_unit_id
                  where x.devotee_id = d.id and x.valid_to is null
                    and x.address_type = any ($12) and g.path <@ $11)$w$;
  end if;
  if v_assoc is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_admin_profile p
                  where p.devotee_id = d.id and p.association_status = any ($13))$w$;
  end if;
  if v_cats is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_admin_profile p
                  where p.devotee_id = d.id and p.current_category_id = any ($14))$w$;
  end if;
  if v_sants is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_sant s
                  where s.devotee_id = d.id and s.valid_to is null and s.sant_id = any ($15))$w$;
  end if;
  if v_sevas is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_seva s
                  where s.devotee_id = d.id and s.valid_to is null and s.seva_type_id = any ($16))$w$;
  end if;
  if v_langs is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_language l
                  where l.devotee_id = d.id and l.language = any ($17))$w$;
  end if;
  if v_family is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.family_membership m
                  where m.devotee_id = d.id and m.valid_to is null and m.family_id = $18)$w$;
  end if;
  if v_away is not null then
    v_where := v_where || case when v_away then ' and ' else ' and not ' end || $w$
      exists (select 1 from core.devotee_address x
              where x.devotee_id = d.id and x.valid_to is null and x.address_type = 'temporary')$w$;
  end if;
  if v_owner is not null then
    v_where := v_where || $w$
      and exists (select 1 from core.devotee_address x
                  where x.devotee_id = d.id and x.valid_to is null
                    and x.address_type = 'current_residential' and x.house_ownership = any ($21))$w$;
  end if;
  if v_outside is not null then
    v_where := v_where || case when v_outside then ' and ' else ' and not ' end || $w$
      exists (select 1 from core.devotee_address r
              join core.devotee_address n on n.devotee_id = r.devotee_id
                and n.valid_to is null and n.address_type = 'permanent'
              where r.devotee_id = d.id and r.valid_to is null
                and r.address_type = 'current_residential'
                and core.geo_city_id(r.geo_unit_id) <> core.geo_city_id(n.geo_unit_id))$w$;
  end if;

  return query execute $q$
    select d.id
    from core.devotee d
    left join core.devotee_branch_assignment a on a.devotee_id = d.id and a.valid_to is null
    where (d.record_status = 'active' or ($4 and d.record_status = 'archived'))
      and ($5 = 'any' or d.life_status = $5)$q$ || v_where
    using v_global, v_branches, v_paths, v_archived, v_life, v_branch_ids, v_gender,
          v_dob_max, v_dob_min, v_blood, v_geo_path, v_addr_types, v_assoc, v_cats,
          v_sants, v_sevas, v_langs, v_family, v_away, v_cand, v_owner, v_outside;
end;
$$;

-- -----------------------------------------------------------------------------
-- The search (M10), now on core.search_matching. Same answer and paging.
-- -----------------------------------------------------------------------------
create or replace function public.devotee_find(
  p_filters jsonb default '{}',
  p_after jsonb default null,
  p_limit integer default 50
)
returns jsonb
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  f jsonb := core.search_filters_check(p_filters);
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_ids uuid[];
  c_s text;
  c_f text;
  c_id uuid;
  v_total bigint;
  v_rows jsonb;
  v_next jsonb;
begin
  perform core.require_permission('devotee.read');

  if p_after is not null then
    begin
      c_s := p_after ->> 's';
      c_f := p_after ->> 'f';
      c_id := (p_after ->> 'id')::uuid;
    exception when invalid_text_representation then
      raise exception 'the page cursor is not valid' using errcode = '22023';
    end;
    if c_s is null or c_f is null or c_id is null then
      raise exception 'the page cursor is not valid' using errcode = '22023';
    end if;
  end if;

  v_ids := array(select core.search_matching(f));
  if p_after is null then
    v_total := cardinality(v_ids);
  end if;

  with page as (
    select d.id, lower(d.surname) as s, lower(d.first_name) as fn, a.branch_id
    from core.devotee d
    left join core.devotee_branch_assignment a on a.devotee_id = d.id and a.valid_to is null
    where d.id in (select unnest(v_ids))
      and (c_s is null or (lower(d.surname), lower(d.first_name), d.id) > (c_s, c_f, c_id))
    order by lower(d.surname), lower(d.first_name), d.id
    limit v_limit + 1
  ), numbered as (
    select p.*, row_number() over (order by p.s, p.fn, p.id) as n from page p
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', d.id,
           'devotee_code', d.devotee_code,
           'full_name', core.devotee_full_name(d.first_name, d.middle_name, d.surname),
           'full_name_gu', core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
           'father_name', d.father_name,
           'gender', d.gender,
           'age', date_part('year', age(d.date_of_birth))::int,
           'branch_id', n.branch_id,
           'branch_name', b.name,
           'branch_name_gu', b.name_gu,
           'primary_mobile', (select c.value from core.devotee_contact c
                              where c.devotee_id = d.id and c.is_primary),
           'place', home.name,
           'place_gu', home.name_gu,
           'living_away', exists (select 1 from core.devotee_address x
                                  where x.devotee_id = d.id and x.valid_to is null
                                    and x.address_type = 'temporary'),
           'life_status', d.life_status,
           'record_status', d.record_status
         ) order by n.n) filter (where n.n <= v_limit), '[]'::jsonb),
         (select jsonb_build_object('s', p.s, 'f', p.fn, 'id', p.id)
          from numbered p where p.n = v_limit and exists (select 1 from numbered q where q.n > v_limit))
  into v_rows, v_next
  from numbered n
  join core.devotee d on d.id = n.id
  left join core.branch b on b.id = n.branch_id
  left join lateral (
    select g.name, g.name_gu
    from core.devotee_address x join core.geo_unit g on g.id = x.geo_unit_id
    where x.devotee_id = d.id and x.valid_to is null and x.address_type = 'current_residential'
    limit 1
  ) home on true;

  return jsonb_build_object('rows', v_rows, 'next', v_next, 'total', v_total, 'filters', f);
end;
$$;

-- -----------------------------------------------------------------------------
-- The dashboard
-- -----------------------------------------------------------------------------
create or replace function public.dashboard_stats(p_filters jsonb default '{}')
returns jsonb
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  f jsonb := core.search_filters_check(p_filters);
  v_life text := coalesce(f ->> 'life', 'alive');
  v_assoc_ok boolean;
  v_cat_ok boolean;
  v_reg_ok boolean;
  v_ids uuid[];
  v_out jsonb;
begin
  perform core.require_permission('dashboard.view');
  v_assoc_ok := core.has_permission('devotee.association_status.read');
  v_cat_ok := core.has_permission('category.read');
  v_reg_ok := core.has_permission('registration.review');

  -- Everyone who matches whatever their life status; the life filter then
  -- picks who is counted, and the deceased card counts the rest.
  v_ids := array(select core.search_matching(f || '{"life": "any"}'));

  -- One wide row per matching devotee (hash joins, one pass each), then every
  -- card and chart is counted from it.
  with places as materialized (
    select g.id,
           (select c.id from core.geo_unit c where c.path @> g.path and c.level_id = 4) as city_id,
           (select c.id from core.geo_unit c where c.path @> g.path and c.level_id = 1) as country_id
    from core.geo_unit g
  ), w as materialized (
    select d.id, d.gender, d.life_status, d.created_at,
           (v_life = 'any' or d.life_status = v_life) as counted,
           date_part('year', age(d.date_of_birth))::int as age,
           h.house_ownership,
           hp.city_id as home_city,
           hp.country_id as home_country,
           np.city_id as native_city,
           b.branch_id,
           p.association_status,
           p.current_category_id
    from core.devotee d
    left join core.devotee_address h
      on h.devotee_id = d.id and h.valid_to is null and h.address_type = 'current_residential'
    left join places hp on hp.id = h.geo_unit_id
    left join core.devotee_address n
      on n.devotee_id = d.id and n.valid_to is null and n.address_type = 'permanent'
    left join places np on np.id = n.geo_unit_id
    left join core.devotee_branch_assignment b on b.devotee_id = d.id and b.valid_to is null
    left join core.devotee_admin_profile p on p.devotee_id = d.id
    where d.id in (select unnest(v_ids))
  ), v as materialized (
    select * from w where w.counted
  ), t as (
    select count(*) as total,
           count(*) filter (where v.gender = 'male') as male,
           count(*) filter (where v.gender = 'female') as female,
           count(distinct v.branch_id) as branches,
           count(distinct v.home_city) as cities,
           count(distinct v.home_country) as countries,
           count(*) filter (where v.house_ownership = 'owned') as owned,
           count(*) filter (where v.house_ownership = 'rented') as rented,
           count(*) filter (where v.home_city <> v.native_city) as outside_home_city,
           count(*) filter (where v.life_status = 'alive' and v.association_status = 'active') as a_active,
           count(*) filter (where v.life_status = 'alive' and v.association_status = 'inactive') as a_inactive,
           count(*) filter (where v.life_status = 'alive' and v.association_status = 'temporarily_away') as a_away,
           count(*) filter (where v.life_status = 'alive' and v.association_status = 'under_review') as a_review,
           count(*) filter (where v.age between 0 and 17) as g1,
           count(*) filter (where v.age between 18 and 30) as g2,
           count(*) filter (where v.age between 31 and 45) as g3,
           count(*) filter (where v.age between 46 and 60) as g4,
           count(*) filter (where v.age between 61 and 130) as g5,
           count(*) filter (where v.age is null) as g6
    from v
  )
  select jsonb_build_object(
    'total', t.total,
    'male', t.male,
    'female', t.female,
    'deceased', (select count(*) from w where w.life_status = 'deceased'),
    'families', (select count(distinct m.family_id) from core.family_membership m
                 join v on v.id = m.devotee_id where m.valid_to is null),
    'branches', t.branches,
    'cities', t.cities,
    'countries', t.countries,
    'owned', t.owned,
    'rented', t.rented,
    'outside_home_city', t.outside_home_city,
    'temporary_address', (select count(distinct x.devotee_id) from core.devotee_address x
                          join v on v.id = x.devotee_id
                          where x.valid_to is null and x.address_type = 'temporary'),
    'association', case when v_assoc_ok then jsonb_build_object(
        'active', t.a_active, 'inactive', t.a_inactive,
        'temporarily_away', t.a_away, 'under_review', t.a_review) end,
    'pending_registrations', case when v_reg_ok then (
      select count(*) from core.change_request c
      where c.request_type = 'registration' and c.status = 'pending'
        and core.registration_in_scope(c.geo_unit_id, c.branch_id)) end,
    'age_groups', jsonb_build_array(
      jsonb_build_object('key', '0-17', 'min', 0, 'max', 17, 'count', t.g1),
      jsonb_build_object('key', '18-30', 'min', 18, 'max', 30, 'count', t.g2),
      jsonb_build_object('key', '31-45', 'min', 31, 'max', 45, 'count', t.g3),
      jsonb_build_object('key', '46-60', 'min', 46, 'max', 60, 'count', t.g4),
      jsonb_build_object('key', '61+', 'min', 61, 'max', 130, 'count', t.g5),
      jsonb_build_object('key', 'unknown', 'min', null, 'max', null, 'count', t.g6)),
    'by_branch', (
      select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'name_gu', q.name_gu,
                                                   'count', q.n) order by q.n desc, q.name), '[]')
      from (select b.id, b.name, b.name_gu, c.n
            from (select v.branch_id, count(*) as n from v where v.branch_id is not null
                  group by 1) c
            join core.branch b on b.id = c.branch_id) q),
    'by_city', (
      select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'name_gu', q.name_gu,
                                                   'count', q.n) order by q.n desc, q.name), '[]')
      from (select g.id, g.name, g.name_gu, c.n
            from (select v.home_city, count(*) as n from v where v.home_city is not null
                  group by 1) c
            join core.geo_unit g on g.id = c.home_city
            order by c.n desc, g.name limit 20) q),
    'by_ownership', (
      select coalesce(jsonb_agg(jsonb_build_object('key', q.k, 'count', q.n) order by q.n desc), '[]')
      from (select v.house_ownership as k, count(*) as n from v
            where v.house_ownership is not null group by 1) q),
    'by_category', case when v_cat_ok then (
      select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'name_gu', q.name_gu,
                                                   'count', q.n) order by q.n desc, q.name), '[]')
      from (select c.id, c.name, c.name_gu, k.n
            from (select v.current_category_id, count(*) as n from v
                  where v.current_category_id is not null group by 1) k
            join core.category c on c.id = k.current_category_id) q) end,
    'by_seva', (
      select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'name_gu', q.name_gu,
                                                   'count', q.n) order by q.n desc, q.name), '[]')
      from (select st.id, st.name, st.name_gu, count(distinct x.devotee_id) as n
            from v join core.devotee_seva x on x.devotee_id = v.id and x.valid_to is null
            join core.seva_type st on st.id = x.seva_type_id
            group by st.id) q),
    'by_sant', (
      select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'name_gu', q.name_gu,
                                                   'count', q.n) order by q.n desc, q.name), '[]')
      from (select sa.id, sa.name, sa.name_gu, count(distinct x.devotee_id) as n
            from v join core.devotee_sant x on x.devotee_id = v.id and x.valid_to is null
            join core.sant sa on sa.id = x.sant_id
            group by sa.id) q),
    'trend', (
      select jsonb_agg(jsonb_build_object('month', to_char(m.month, 'YYYY-MM'),
                                          'count', coalesce(c.n, 0)) order by m.month)
      from generate_series(date_trunc('month', current_date) - interval '11 months',
                           date_trunc('month', current_date), interval '1 month') as m(month)
      left join (select date_trunc('month', v.created_at) as month, count(*) as n
                 from v group by 1) c on c.month = m.month),
    'filters', f)
  from t
  into v_out;
  return v_out;
end;
$$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
do $$
declare
  fn text;
begin
  foreach fn in array array[
    'core.geo_city_id(uuid)',
    'core.search_matching(jsonb)'
  ] loop
    execute format('revoke execute on function %s from public, anon, authenticated', fn);
    execute format('grant execute on function %s to service_role', fn);
  end loop;
  foreach fn in array array[
    'public.devotee_find(jsonb, jsonb, integer)',
    'public.dashboard_stats(jsonb)'
  ] loop
    execute format('revoke execute on function %s from public, anon', fn);
    execute format('grant execute on function %s to authenticated, service_role', fn);
  end loop;
end $$;
