-- =============================================================================
-- Add a devotee together with their relatives (docs/02-database-design.md 3.7).
--
-- Until now a devotee was saved first, a family was made separately, and every
-- member and relationship was added by hand. devotee_create_with_family does it
-- in one transaction: it saves the devotee, saves the relatives who are not
-- recorded yet, links everyone, and puts them in one family, new or existing.
-- If any part is refused nothing is saved.
--
-- It uses the same checks and writers as the separate steps: devotee.create for
-- every new record, family.manage for the family part, all within the caller's
-- areas. A relative who already belongs to a family stays in it; they are only
-- linked. Nobody's main family changes here (a marriage does that).
-- =============================================================================

-- Links the relatives of one devotee to each other where the entered relations
-- say how: father and mother as husband and wife, parents to the devotee's
-- brothers and sisters, the husband or wife to the devotee's children, and
-- brothers and sisters to each other when no parent is given (with a parent
-- they are worked out). Never replaces or contradicts what is recorded.
-- p_ids and p_kinds run side by side: p_ids[i] is the p_kinds[i] of the devotee.
create or replace function core.link_relatives_together(p_ids uuid[], p_kinds text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  a record;
  b record;
  v_code text;
begin
  for a in
    select x.id, x.kind, x.n, d.gender
    from unnest(p_ids, p_kinds) with ordinality x(id, kind, n) join core.devotee d on d.id = x.id
    order by x.n
  loop
    for b in
      select x.id, x.kind, x.n, d.gender
      from unnest(p_ids, p_kinds) with ordinality x(id, kind, n) join core.devotee d on d.id = x.id
      where x.id <> a.id
      order by x.n
    loop
      v_code := case
        when a.kind = 'parent' and b.kind = 'parent' and a.gender = 'male' and b.gender = 'female' then 'husband'
        when (a.kind = 'parent' and b.kind = 'sibling') or (a.kind = 'spouse' and b.kind = 'child')
          then case a.gender when 'male' then 'father' else 'mother' end
        when a.kind = 'sibling' and b.kind = 'sibling' and a.n < b.n and not 'parent' = any (p_kinds)
          then case a.gender when 'male' then 'brother' else 'sister' end
      end;
      continue when v_code is null;
      -- Already related in some way: keep that.
      continue when exists (
        select 1 from core.devotee_relationship
        where valid_to is null and from_devotee_id = a.id and to_devotee_id = b.id);
      -- One of them is already married.
      continue when v_code = 'husband' and exists (
        select 1 from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
        where r.valid_to is null and k.kind = 'spouse' and r.to_devotee_id in (a.id, b.id));
      -- The brother, sister or child already has a father (or mother).
      continue when v_code in ('father', 'mother') and exists (
        select 1 from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
        where r.valid_to is null and k.code = v_code and r.to_devotee_id = b.id);
      perform core.insert_relationship_pair(
        a.id, (select id from core.relationship_type where code = v_code), b.id, null);
    end loop;
  end loop;
end;
$$;

-- p is what devotee_create takes. p_family:
--   family_id            join this family, or
--   new_family_name      start one in the devotee's branch (new_family_name_gu)
--   membership_type      how the devotee belongs; worked out when left out
--   link_relatives       also link the relatives to each other
--   relatives            [{type_id, devotee_id}] for someone already recorded,
--                        [{type_id, devotee: {first_name, surname, gender, ...}}]
--                        for someone new, saved in the devotee's branch
-- type_id reads "the relative is the devotee's ...".
create or replace function public.devotee_create_with_family(p jsonb, p_family jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_relatives jsonb := coalesce(nullif(p_family -> 'relatives', 'null'::jsonb), '[]'::jsonb);
  v_family uuid := nullif(p_family ->> 'family_id', '')::uuid;
  v_new_name text := nullif(btrim(p_family ->> 'new_family_name'), '');
  v_new_name_gu text := nullif(btrim(p_family ->> 'new_family_name_gu'), '');
  v_type text := nullif(p_family ->> 'membership_type', '');
  v_branch uuid := nullif(p ->> 'branch_id', '')::uuid;
  v_id uuid;
  v_gender text := p ->> 'gender';
  v_rel uuid;
  v_is_new boolean;
  v_ids uuid[] := '{}';
  v_kinds text[] := '{}';
  v_spouse_type text;
  v_head uuid;
  r jsonb;
  t core.relationship_type;
  i integer;
begin
  perform core.require_active_user();
  perform core.require_permission('devotee.create');
  perform core.require_permission('family.manage');
  if jsonb_typeof(v_relatives) <> 'array' or jsonb_array_length(v_relatives) > 30 then
    raise exception 'add at most 30 relatives at a time' using errcode = 'invalid_parameter_value';
  end if;
  if (v_family is null) = (v_new_name is null) then
    raise exception 'choose a family or name a new one' using errcode = 'invalid_parameter_value';
  end if;
  if v_family is not null then
    perform core.require_family_access(v_family, 'family.manage');
  end if;

  v_id := public.devotee_create(p);
  if v_family is null then
    v_family := public.family_create(v_new_name, v_new_name_gu, v_branch);
  end if;

  for r in select value from jsonb_array_elements(v_relatives) loop
    select * into t from core.relationship_type where id = nullif(r ->> 'type_id', '')::uuid and is_active;
    if not found then
      raise exception 'choose a relationship' using errcode = 'invalid_parameter_value';
    end if;
    v_rel := nullif(r ->> 'devotee_id', '')::uuid;
    v_is_new := v_rel is null;
    if v_is_new then
      if jsonb_typeof(r -> 'devotee') is distinct from 'object' then
        raise exception 'choose the relative' using errcode = 'invalid_parameter_value';
      end if;
      v_rel := public.devotee_create((r -> 'devotee') || jsonb_build_object('branch_id', v_branch));
    else
      perform core.require_family_editable(v_rel);
    end if;
    perform core.insert_relationship_pair(v_rel, t.id, v_id, null);
    v_ids := v_ids || v_rel;
    v_kinds := v_kinds || t.kind;
  end loop;

  -- How the devotee belongs: the opposite of a husband or wife already in the
  -- family; a woman entered with her husband's side only came by marriage.
  if v_type is null then
    select m.membership_type into v_spouse_type
    from core.family_membership m
    where m.family_id = v_family and m.valid_to is null
      and m.devotee_id = v_ids[array_position(v_kinds, 'spouse')];
    v_type := case
      when v_spouse_type = 'birth' then 'marriage'
      when v_spouse_type is not null then 'birth'
      when v_gender = 'female' and v_kinds && array['spouse', 'parent_in_law']
           and not v_kinds && array['parent', 'sibling', 'grandparent'] then 'marriage'
      else 'birth'
    end;
  end if;
  perform core.insert_membership(v_family, v_id, v_type, null, null, null);

  for i in 1 .. cardinality(v_ids) loop
    -- Someone who is in a family already, this one or another, stays there.
    continue when exists (select 1 from core.family_membership
                          where devotee_id = v_ids[i] and valid_to is null);
    perform core.insert_membership(v_family, v_ids[i],
      case
        when v_kinds[i] = 'spouse' then case v_type when 'marriage' then 'birth' else 'marriage' end
        when v_kinds[i] = 'child_in_law' then 'marriage'
        when v_kinds[i] = 'other' then 'other'
        -- The devotee's in-laws are the family itself for someone who married
        -- into it, and guests of it otherwise.
        when v_kinds[i] = 'parent_in_law' and v_type <> 'marriage' then 'other'
        when v_kinds[i] in ('parent', 'grandparent', 'parent_in_law')
             and (select gender from core.devotee where id = v_ids[i]) = 'female' then 'marriage'
        else 'birth'
      end, null, null, null);
  end loop;

  if coalesce((p_family ->> 'link_relatives')::boolean, false) then
    perform core.link_relatives_together(v_ids, v_kinds);
  end if;

  -- A new family starts with a head: the father, else the husband, else the
  -- devotee. An existing family keeps its own.
  if v_new_name is not null then
    select x.id into v_head
    from unnest(v_ids, v_kinds) with ordinality x(id, kind, n)
    join core.devotee d on d.id = x.id and d.gender = 'male' and d.life_status = 'alive'
    where x.kind in ('parent', 'spouse')
      and exists (select 1 from core.family_membership m
                  where m.family_id = v_family and m.devotee_id = x.id and m.valid_to is null)
    order by x.kind, x.n
    limit 1;
    update core.family set head_devotee_id = coalesce(v_head, v_id) where id = v_family;
  end if;

  return jsonb_build_object('id', v_id, 'family_id', v_family);
end;
$$;

revoke execute on function core.link_relatives_together(uuid[], text[])    from public, anon, authenticated;
revoke execute on function public.devotee_create_with_family(jsonb, jsonb) from public, anon;
grant execute on function public.devotee_create_with_family(jsonb, jsonb)  to authenticated;
