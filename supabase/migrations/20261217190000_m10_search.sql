-- =============================================================================
-- M10: search and filters (DEV-01 full, DEV-02).
--
-- public.devotee_find takes a JSON object of filters, applies the caller's
-- areas, and returns one page of devotees in name order with a cursor for
-- the next page (keyset paging: no skipped or repeated rows when the list
-- changes between pages). The first page also carries the total.
--
-- Filters (every one optional; values inside one filter are alternatives,
-- different filters must all hold):
--   q              name, surname, father's name, code, Gujarati name, phone or
--                  WhatsApp number (4+ digits), email, or family name/code
--   branch_ids     current branch
--   geo_unit_id    a place: the devotee has a current address inside it
--   address_types  which current addresses count for geo_unit_id
--                  (default: current_residential and temporary)
--   gender         male | female
--   age_min/age_max  whole years, from date of birth
--   blood_groups
--   life           alive (default) | deceased | any          (BR-23)
--   archived       true: archived records too (devotee.archive)
--   association    association statuses (devotee.association_status.read)
--   category_ids   current category (category.read)
--   sant_ids, seva_type_ids, languages
--   family_id      current member of a family (family.read)
--   living_away    true: has a current temporary address; false: has none
--
-- Saved filter sets (core.saved_filter) belong to one user and are seen
-- only by them.
-- =============================================================================

create index devotee_name_key on core.devotee (lower(surname), lower(first_name), id);
create index devotee_dob on core.devotee (date_of_birth);
create index devotee_contact_value_trgm on core.devotee_contact using gin (value extensions.gin_trgm_ops);
create index family_code_lower on core.family (lower(family_code));
create index devotee_language_by_language on core.devotee_language (language);

-- -----------------------------------------------------------------------------
-- Saved filter sets
-- -----------------------------------------------------------------------------
create table core.saved_filter (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references core.app_user (id),
  name        text not null check (length(btrim(name)) between 1 and 60),
  filters     jsonb not null check (jsonb_typeof(filters) = 'object'),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);
create unique index saved_filter_name on core.saved_filter (user_id, lower(btrim(name)));

create trigger saved_filter_set_updated before update on core.saved_filter
  for each row execute function core.tg_set_updated();

alter table core.saved_filter enable row level security;
revoke all on core.saved_filter from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Filter checking: unknown keys and wrong types are refused, so a typo in the
-- app shows up as an error instead of silently returning everyone.
-- -----------------------------------------------------------------------------
create or replace function core.search_uuid_array(p_key text, p_value jsonb)
returns uuid[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v uuid[];
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then
    return null;
  end if;
  if jsonb_typeof(p_value) <> 'array' or jsonb_array_length(p_value) > 100 then
    raise exception 'filter % must be a list of up to 100 ids', p_key using errcode = '22023';
  end if;
  begin
    select array_agg(e::uuid) into v from jsonb_array_elements_text(p_value) e;
  exception when invalid_text_representation then
    raise exception 'filter % has an id that is not valid', p_key using errcode = '22023';
  end;
  return case when coalesce(array_length(v, 1), 0) = 0 then null else v end;
end;
$$;

create or replace function core.search_text_array(p_key text, p_value jsonb, p_allowed text[] default null)
returns text[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text[];
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then
    return null;
  end if;
  if jsonb_typeof(p_value) <> 'array' or jsonb_array_length(p_value) > 100 then
    raise exception 'filter % must be a list of up to 100 values', p_key using errcode = '22023';
  end if;
  select array_agg(e) into v from jsonb_array_elements_text(p_value) e;
  if p_allowed is not null and exists (select 1 from unnest(v) x where x <> all (p_allowed)) then
    raise exception 'filter % has a value that is not allowed', p_key using errcode = '22023';
  end if;
  return case when coalesce(array_length(v, 1), 0) = 0 then null else v end;
end;
$$;

-- Checks a filter object and returns it with empty values taken out.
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
      when 'archived', 'living_away' then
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
-- The search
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
set pg_trgm.word_similarity_threshold = 0.5
as $$
declare
  f jsonb := core.search_filters_check(p_filters);
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 200);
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
  v_q text := lower(f ->> 'q');
  v_tokens text[];
  v_patterns text[];
  v_longest text;
  v_digits text;
  v_cand uuid[];
  c_s text;
  c_f text;
  c_id uuid;
  v_where text := '';
  v_total bigint;
  v_rows jsonb;
  v_next jsonb;
begin
  perform core.require_permission('devotee.read');

  -- Filters that read admin-only data need their permission.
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
    v_where := v_where || ' and d.id = any ($20)';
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

  v_where := $w$
    from core.devotee d
    left join core.devotee_branch_assignment a on a.devotee_id = d.id and a.valid_to is null
    where (d.record_status = 'active' or ($4 and d.record_status = 'archived'))
      and ($5 = 'any' or d.life_status = $5)$w$ || v_where;

  if p_after is null then
    execute 'select count(*) ' || v_where
      into v_total
      using v_global, v_branches, v_paths, v_archived, v_life, v_branch_ids, v_gender,
            v_dob_max, v_dob_min, v_blood, v_geo_path, v_addr_types, v_assoc, v_cats,
            v_sants, v_sevas, v_langs, v_family, v_away, v_cand;
  end if;

  execute $q$
    with page as (
      select d.id, lower(d.surname) as s, lower(d.first_name) as fn, a.branch_id $q$ || v_where || $q$
        and ($21::text is null or (lower(d.surname), lower(d.first_name), d.id) > ($21, $22, $23))
      order by lower(d.surname), lower(d.first_name), d.id
      limit $24 + 1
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
           ) order by n.n) filter (where n.n <= $24), '[]'::jsonb),
           (select jsonb_build_object('s', p.s, 'f', p.fn, 'id', p.id)
            from numbered p where p.n = $24 and exists (select 1 from numbered q where q.n > $24))
    from numbered n
    join core.devotee d on d.id = n.id
    left join core.branch b on b.id = n.branch_id
    left join lateral (
      select g.name, g.name_gu
      from core.devotee_address x join core.geo_unit g on g.id = x.geo_unit_id
      where x.devotee_id = d.id and x.valid_to is null and x.address_type = 'current_residential'
      limit 1
    ) home on true
  $q$
    into v_rows, v_next
    using v_global, v_branches, v_paths, v_archived, v_life, v_branch_ids, v_gender,
          v_dob_max, v_dob_min, v_blood, v_geo_path, v_addr_types, v_assoc, v_cats,
          v_sants, v_sevas, v_langs, v_family, v_away, v_cand, c_s, c_f, c_id, v_limit;

  return jsonb_build_object('rows', v_rows, 'next', v_next, 'total', v_total, 'filters', f);
end;
$$;

-- -----------------------------------------------------------------------------
-- Saved filter sets: each user sees and changes only their own.
-- -----------------------------------------------------------------------------
create or replace function public.saved_filter_list()
returns table (id uuid, name text, filters jsonb, updated_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('devotee.read');
  return query
  select s.id, s.name, s.filters, s.updated_at
  from core.saved_filter s
  where s.user_id = auth.uid()
  order by lower(s.name);
end;
$$;

-- Saves a new set (p_id null) or replaces one of the caller's own.
create or replace function public.saved_filter_save(p_id uuid, p_name text, p_filters jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_filters jsonb := core.search_filters_check(p_filters);
begin
  perform core.require_permission('devotee.read');
  if p_name is null or length(btrim(p_name)) not between 1 and 60 then
    raise exception 'give the filter a name of up to 60 characters' using errcode = '22023';
  end if;
  if v_filters = '{}'::jsonb then
    raise exception 'choose at least one filter to save' using errcode = '22023';
  end if;
  if (select count(*) from core.saved_filter s where s.user_id = auth.uid()) >= 50 and p_id is null then
    raise exception 'you can keep up to 50 saved filters' using errcode = '22023';
  end if;
  if exists (select 1 from core.saved_filter s
             where s.user_id = auth.uid() and lower(btrim(s.name)) = lower(btrim(p_name))
               and s.id is distinct from p_id) then
    raise exception 'you already have a saved filter with that name' using errcode = '23505';
  end if;

  if p_id is null then
    insert into core.saved_filter (user_id, name, filters)
    values (auth.uid(), btrim(p_name), v_filters)
    returning id into v_id;
  else
    update core.saved_filter s
    set name = btrim(p_name), filters = v_filters, updated_by = auth.uid()
    where s.id = p_id and s.user_id = auth.uid()
    returning s.id into v_id;
    if v_id is null then
      raise exception 'saved filter not found' using errcode = 'P0002';
    end if;
  end if;
  return v_id;
end;
$$;

-- A saved filter is the user's own shortcut, not a record about anyone, so
-- it can be removed.
create or replace function public.saved_filter_delete(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('devotee.read');
  delete from core.saved_filter s where s.id = p_id and s.user_id = auth.uid();
  if not found then
    raise exception 'saved filter not found' using errcode = 'P0002';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
revoke execute on function core.search_uuid_array(text, jsonb) from public, anon;
revoke execute on function core.search_text_array(text, jsonb, text[]) from public, anon;
revoke execute on function core.search_filters_check(jsonb) from public, anon;
grant execute on function core.search_uuid_array(text, jsonb) to authenticated, service_role;
grant execute on function core.search_text_array(text, jsonb, text[]) to authenticated, service_role;
grant execute on function core.search_filters_check(jsonb) to authenticated, service_role;

do $$
declare
  fn text;
begin
  foreach fn in array array[
    'public.devotee_find(jsonb, jsonb, integer)',
    'public.saved_filter_list()',
    'public.saved_filter_save(uuid, text, jsonb)',
    'public.saved_filter_delete(uuid)'
  ] loop
    execute format('revoke execute on function %s from public, anon', fn);
    execute format('grant execute on function %s to authenticated, service_role', fn);
  end loop;
end $$;
