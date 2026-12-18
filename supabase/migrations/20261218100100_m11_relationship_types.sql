-- M11 follow-up: devotees with self.request_change may list relationship
-- types, so they can say how they are related when asking for a family link.
-- Kept separate from 20261218100000 because that file was already pushed.

-- Devotees choose a relationship type when they ask for a family link.
create or replace function public.relationship_type_list(p_include_inactive boolean default false)
returns table (id uuid, code text, label_en text, label_gu text, from_gender text,
               inverse_male_id uuid, inverse_female_id uuid, kind text, sort_order integer,
               is_active boolean, is_system boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_manage boolean := core.has_permission('relationship_type.manage');
begin
  perform core.require_active_user();
  if not (v_manage or core.has_permission('family.read') or core.has_permission('self.request_change')) then
    raise exception 'you may not see relationship types' using errcode = 'insufficient_privilege';
  end if;
  return query
  select t.id, t.code, t.label_en, t.label_gu, t.from_gender, t.inverse_male_id, t.inverse_female_id,
         t.kind, t.sort_order, t.is_active, t.is_system
  from core.relationship_type t
  where t.is_active or (p_include_inactive and v_manage)
  order by t.sort_order, t.label_en;
end;
$$;
