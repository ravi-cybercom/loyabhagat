-- =============================================================================
-- Add a devotee together with their relatives (docs/02-database-design.md 3.7).
--
-- devotee_create_with_relatives saves the devotee, saves the relatives who are
-- not recorded yet and links everyone, in one transaction: if any part is
-- refused nothing is saved. Relatives are linked to the devotee directly;
-- nobody has to make, name or choose a family. The family and
-- family_membership tables stay as they are, with whatever they hold.
--
-- It uses the same checks and writers as the separate steps: devotee.create for
-- every new record and family.manage for the links, within the caller's areas.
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

-- p is what devotee_create takes. p_relatives is a list of
--   {type_id, devotee_id}                               someone already recorded
--   {type_id, devotee: {first_name, surname, gender, ...}}   someone new, saved
--                                                       in the devotee's branch
-- type_id reads "the relative is the devotee's ...". p_link_together also links
-- the relatives to each other. Returns the devotee's id.
create or replace function public.devotee_create_with_relatives(
  p jsonb, p_relatives jsonb, p_link_together boolean default false
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch uuid := nullif(p ->> 'branch_id', '')::uuid;
  v_id uuid;
  v_rel uuid;
  v_ids uuid[] := '{}';
  v_kinds text[] := '{}';
  r jsonb;
  t core.relationship_type;
begin
  perform core.require_active_user();
  perform core.require_permission('devotee.create');
  perform core.require_permission('family.manage');
  if jsonb_typeof(p_relatives) is distinct from 'array' then
    raise exception 'the relatives must be a list' using errcode = 'invalid_parameter_value';
  end if;
  if jsonb_array_length(p_relatives) > 30 then
    raise exception 'add at most 30 relatives at a time' using errcode = 'invalid_parameter_value';
  end if;

  v_id := public.devotee_create(p);

  for r in select value from jsonb_array_elements(p_relatives) loop
    select * into t from core.relationship_type where id = nullif(r ->> 'type_id', '')::uuid and is_active;
    if not found then
      raise exception 'choose a relationship' using errcode = 'invalid_parameter_value';
    end if;
    v_rel := nullif(r ->> 'devotee_id', '')::uuid;
    if v_rel is null then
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

  if coalesce(p_link_together, false) then
    perform core.link_relatives_together(v_ids, v_kinds);
  end if;
  return v_id;
end;
$$;

revoke execute on function core.link_relatives_together(uuid[], text[])                 from public, anon, authenticated;
revoke execute on function public.devotee_create_with_relatives(jsonb, jsonb, boolean)  from public, anon;
grant execute on function public.devotee_create_with_relatives(jsonb, jsonb, boolean)   to authenticated;
