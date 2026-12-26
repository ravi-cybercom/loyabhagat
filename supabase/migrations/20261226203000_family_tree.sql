-- =============================================================================
-- Family tree (docs/03-screen-inventory.md FAM-08): everyone a devotee is
-- connected to through recorded relationships, how they are linked, and which
-- of their details are not filled in yet. Read only; no new tables.
--
-- family_tree is for staff with devotee.read and family.read. As on the
-- profile, someone outside the user's areas comes with name, gender, life
-- status and branch only, without the missing details.
--
-- my_family_tree is for a devotee's own login. It follows only current,
-- verified relationships between active records, at most four steps from the
-- devotee (as far as a cousin), and gives the fields
-- my_family already gives plus the names of the details still missing. Never
-- the details themselves: no phone, address, code or exact date of birth.
-- =============================================================================

-- Relationships the tree may follow, both directions of each.
create or replace function core.family_tree_edges(p_ids uuid[], p_self boolean)
returns table (from_id uuid, to_id uuid, type_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select r.from_devotee_id, r.to_devotee_id, r.relationship_type_id
  from core.devotee_relationship r
  join core.devotee d on d.id = r.from_devotee_id
  where r.to_devotee_id = any (p_ids) and r.valid_to is null
    and case when p_self then r.verification_status = 'verified' and d.record_status = 'active'
             else r.verification_status <> 'rejected' and d.record_status in ('active', 'archived') end;
$$;

-- What is not recorded yet. A deceased devotee needs no mobile or address.
create or replace function core.family_tree_missing(p_devotee_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select to_jsonb(array_remove(array[
    case when d.date_of_birth is null then 'date_of_birth' end,
    case when d.life_status = 'alive' and not exists (
           select 1 from core.devotee_contact c where c.devotee_id = d.id and c.contact_type = 'mobile')
         then 'mobile' end,
    case when d.life_status = 'alive' and not exists (
           select 1 from core.devotee_address a
           where a.devotee_id = d.id and a.address_type = 'current_residential' and a.valid_to is null)
         then 'address' end,
    case when not 'father' = any (p.codes) then 'father' end,
    case when not 'mother' = any (p.codes) then 'mother' end], null))
  from core.devotee d
  cross join lateral (
    select coalesce(array_agg(k.code), '{}') codes
    from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
    where r.to_devotee_id = d.id and r.valid_to is null and r.verification_status <> 'rejected'
      and k.kind = 'parent') p
  where d.id = p_devotee_id;
$$;

-- The tree around p_root, nearest relatives first, up to p_max_people.
create or replace function core.family_tree_build(
  p_root uuid, p_self boolean, p_max_steps integer, p_max_people integer default 200
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ids uuid[] := array[p_root];
  v_front uuid[] := array[p_root];
  v_step integer := 0;
begin
  while v_step < p_max_steps and cardinality(v_front) > 0 and cardinality(v_ids) < p_max_people loop
    select coalesce(array_agg(x.from_id), '{}') into v_front
    from (select e.from_id
          from core.family_tree_edges(v_front, p_self) e
          join core.devotee d on d.id = e.from_id
          where e.from_id <> all (v_ids)
          group by e.from_id, d.date_of_birth, d.first_name
          -- The oldest first: brothers and sisters are drawn in this order.
          order by d.date_of_birth nulls last, d.first_name, e.from_id
          limit p_max_people - cardinality(v_ids)) x;
    v_ids := v_ids || v_front;
    v_step := v_step + 1;
  end loop;

  return jsonb_build_object(
    'root_id', p_root,
    'people', (
      select jsonb_agg(
               case when p_self then jsonb_build_object(
                 'id', d.id,
                 'full_name', core.devotee_full_name(d.first_name, d.middle_name, d.surname),
                 'full_name_gu', core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
                 'gender', d.gender, 'life_status', d.life_status, 'record_status', d.record_status,
                 'branch_name', b.name, 'branch_name_gu', b.name_gu, 'in_scope', false)
               else core.family_person(d.id) end
               || case when p_self or core.devotee_in_scope(d.id) then jsonb_build_object(
                 'age', case when d.life_status = 'alive' then date_part('year', age(d.date_of_birth))::int end,
                 'missing', core.family_tree_missing(d.id)) else '{}'::jsonb end
               || jsonb_build_object('has_more', exists (
                 select 1 from core.family_tree_edges(array[d.id], p_self) e where e.from_id <> all (v_ids)))
               order by x.n)
      from unnest(v_ids) with ordinality x(id, n)
      join core.devotee d on d.id = x.id
      left join core.devotee_branch_assignment a on a.devotee_id = d.id and a.valid_to is null
      left join core.branch b on b.id = a.branch_id),
    'links', coalesce((
      select jsonb_agg(jsonb_build_object('from', e.from_id, 'to', e.to_id, 'type', k.code)
                       order by k.sort_order, d.date_of_birth nulls last, d.first_name, d.id)
      from core.family_tree_edges(v_ids, p_self) e
      join core.relationship_type k on k.id = e.type_id
      join core.devotee d on d.id = e.from_id
      where e.from_id = any (v_ids)), '[]'::jsonb),
    'types', (
      select jsonb_agg(jsonb_build_object('code', k.code, 'kind', k.kind, 'label_en', k.label_en,
                                          'label_gu', k.label_gu) order by k.sort_order)
      from core.relationship_type k));
end;
$$;

create or replace function public.family_tree(p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  perform core.require_permission('family.read');
  return core.family_tree_build(p_devotee_id, false, 50)
    || jsonb_build_object(
      'can_manage', core.has_permission('family.manage')
                    and (select record_status from core.devotee where id = p_devotee_id) = 'active');
end;
$$;

create or replace function public.my_family_tree()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('self.family.read');
  return core.family_tree_build(core.my_devotee_id(), true, 4) || jsonb_build_object('can_manage', false);
end;
$$;

revoke execute on function core.family_tree_edges(uuid[], boolean)                    from public, anon, authenticated;
revoke execute on function core.family_tree_missing(uuid)                             from public, anon, authenticated;
revoke execute on function core.family_tree_build(uuid, boolean, integer, integer)    from public, anon, authenticated;
revoke execute on function public.family_tree(uuid)                                   from public, anon;
revoke execute on function public.my_family_tree()                                    from public, anon;
grant execute on function public.family_tree(uuid)                                    to authenticated;
grant execute on function public.my_family_tree()                                     to authenticated;
