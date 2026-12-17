-- =============================================================================
-- M9 · Family and marriage (docs/02-database-design.md 3.7).
--
-- Relationships are directed edges between two devotee records: "A is the
-- father of B". Every edge is written together with its reverse ("B is the
-- son of A"), the reverse type chosen from B's gender, so the graph is always
-- consistent (BR-35). Edges are ended with a date and a reason (separation,
-- or entered by mistake), never deleted.
--
-- Relationship types are data. The spec's ten types are seeded together with
-- the reverses they need (grandson, granddaughter) and the in-law types the
-- family screen derives. Admin and Restricted Admin add more
-- (relationship_type.manage, seeded in M1).
--
-- Families are households ("Patel family, Maninagar") with a home branch.
-- family_membership keeps who belonged to which family, how (birth, marriage,
-- adoption, other) and when. is_primary marks the one family a devotee is
-- counted under today; a devotee can belong to several families at once.
--
-- Recording a marriage adds the husband and wife edges, keeps the bride's (or
-- groom's) birth family open but no longer primary, adds the marriage family
-- membership as primary and can move the devotee to the new branch, in one
-- transaction (BR-36). The new address is entered on the address screen.
--
-- Access: family.read to see families and relationships, family.manage to
-- change them (Admin, Restricted Admin and Editor by default), always within
-- the user's areas. A family is in a user's area when its home branch is, or
-- any current member is. Members outside the user's area are shown by name,
-- relationship, life status and branch only: no address, phone or photo, and
-- their profile does not open. Devotee users see nothing here yet; their
-- family view comes with M11 (Q10).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Relationship types
-- -----------------------------------------------------------------------------
create table core.relationship_type (
  id                 uuid primary key default gen_random_uuid(),
  code               text not null unique check (code ~ '^[a-z][a-z0-9_]{1,40}$'),
  label_en           text not null check (length(btrim(label_en)) between 1 and 60),
  label_gu           text check (label_gu is null or length(btrim(label_gu)) between 1 and 60),
  -- The gender the "from" person must have (a father is male); null: either.
  from_gender        text check (from_gender in ('male', 'female')),
  -- The reverse type when the other person is a man, and when a woman.
  inverse_male_id    uuid references core.relationship_type (id),
  inverse_female_id  uuid references core.relationship_type (id),
  -- What the family screen derives from: parent, child, spouse and so on.
  -- Types admins add are 'other' and are shown only where entered.
  kind               text not null default 'other'
                     check (kind in ('parent', 'child', 'spouse', 'sibling', 'grandparent', 'grandchild',
                                     'parent_in_law', 'child_in_law', 'other')),
  sort_order         integer not null,
  is_active          boolean not null default true,
  is_system          boolean not null default false,
  created_at         timestamptz not null default now(),
  created_by         uuid default auth.uid(),
  updated_at         timestamptz not null default now(),
  updated_by         uuid
);
create unique index relationship_type_label on core.relationship_type (lower(btrim(label_en)));

insert into core.relationship_type (code, label_en, label_gu, from_gender, kind, sort_order, is_system) values
  ('father',          'Father',          'પિતા',     'male',   'parent',        1, true),
  ('mother',          'Mother',          'માતા',     'female', 'parent',        2, true),
  ('husband',         'Husband',         'પતિ',      'male',   'spouse',        3, true),
  ('wife',            'Wife',            'પત્ની',     'female', 'spouse',        4, true),
  ('son',             'Son',             'પુત્ર',     'male',   'child',         5, true),
  ('daughter',        'Daughter',        'પુત્રી',    'female', 'child',         6, true),
  ('brother',         'Brother',         'ભાઈ',      'male',   'sibling',       7, true),
  ('sister',          'Sister',          'બહેન',     'female', 'sibling',       8, true),
  ('grandfather',     'Grandfather',     'દાદા',      'male',   'grandparent',   9, true),
  ('grandmother',     'Grandmother',     'દાદી',      'female', 'grandparent',  10, true),
  ('grandson',        'Grandson',        'પૌત્ર',     'male',   'grandchild',   11, true),
  ('granddaughter',   'Granddaughter',   'પૌત્રી',    'female', 'grandchild',   12, true),
  ('father_in_law',   'Father-in-law',   'સસરા',     'male',   'parent_in_law', 13, true),
  ('mother_in_law',   'Mother-in-law',   'સાસુ',      'female', 'parent_in_law', 14, true),
  ('son_in_law',      'Son-in-law',      'જમાઈ',     'male',   'child_in_law',  15, true),
  ('daughter_in_law', 'Daughter-in-law', 'પુત્રવધૂ',   'female', 'child_in_law',  16, true);

update core.relationship_type t
set inverse_male_id   = (select id from core.relationship_type where code = v.inv_m),
    inverse_female_id = (select id from core.relationship_type where code = v.inv_f)
from (values
  ('father',          'son',           'daughter'),
  ('mother',          'son',           'daughter'),
  ('husband',         null,            'wife'),
  ('wife',            'husband',       null),
  ('son',             'father',        'mother'),
  ('daughter',        'father',        'mother'),
  ('brother',         'brother',       'sister'),
  ('sister',          'brother',       'sister'),
  ('grandfather',     'grandson',      'granddaughter'),
  ('grandmother',     'grandson',      'granddaughter'),
  ('grandson',        'grandfather',   'grandmother'),
  ('granddaughter',   'grandfather',   'grandmother'),
  ('father_in_law',   'son_in_law',    'daughter_in_law'),
  ('mother_in_law',   'son_in_law',    'daughter_in_law'),
  ('son_in_law',      'father_in_law', 'mother_in_law'),
  ('daughter_in_law', 'father_in_law', 'mother_in_law')
) v(code, inv_m, inv_f)
where t.code = v.code;

-- -----------------------------------------------------------------------------
-- Relationships
-- -----------------------------------------------------------------------------
create table core.devotee_relationship (
  id                    uuid primary key default gen_random_uuid(),
  -- The edge and its reverse share a pair_id and are ended together.
  pair_id               uuid not null,
  from_devotee_id       uuid not null references core.devotee (id),
  to_devotee_id         uuid not null references core.devotee (id),
  relationship_type_id  uuid not null references core.relationship_type (id),
  -- Null when not known, as for most birth relationships.
  valid_from            date,
  valid_to              date,
  verification_status   text not null default 'verified' check (verification_status in ('claimed', 'verified', 'rejected')),
  source                text not null default 'admin' check (source in ('admin', 'self_registration', 'import')),
  end_kind              text check (end_kind in ('ended', 'mistake')),
  end_reason            text check (end_reason is null or length(btrim(end_reason)) between 1 and 500),
  added_by              uuid default auth.uid(),
  added_at              timestamptz not null default clock_timestamp(),
  ended_by              uuid,
  ended_at              timestamptz,
  check (from_devotee_id <> to_devotee_id),
  check (valid_to is null or valid_from is null or valid_to >= valid_from),
  check ((valid_to is null) = (end_kind is null)),
  check ((valid_to is null) = (end_reason is null)),
  check ((valid_to is null) = (ended_at is null))
);
create unique index devotee_relationship_one_open on core.devotee_relationship (from_devotee_id, to_devotee_id)
  where valid_to is null;
create index devotee_relationship_to on core.devotee_relationship (to_devotee_id) where valid_to is null;
create index devotee_relationship_pair on core.devotee_relationship (pair_id);
create index devotee_relationship_history on core.devotee_relationship (to_devotee_id, valid_to);

-- -----------------------------------------------------------------------------
-- Families
-- -----------------------------------------------------------------------------
create sequence core.family_code_seq;

create table core.family (
  id               uuid primary key default gen_random_uuid(),
  family_code      text not null unique default 'FAM-' || lpad(nextval('core.family_code_seq')::text, 5, '0'),
  family_name      text not null check (length(btrim(family_name)) between 1 and 120),
  family_name_gu   text check (family_name_gu is null or length(btrim(family_name_gu)) between 1 and 120),
  home_branch_id   uuid not null references core.branch (id),
  head_devotee_id  uuid references core.devotee (id),
  notes            text check (notes is null or length(notes) <= 2000),
  created_at       timestamptz not null default now(),
  created_by       uuid default auth.uid(),
  updated_at       timestamptz not null default now(),
  updated_by       uuid
);
create index family_name_trgm on core.family using gin (lower(family_name) extensions.gin_trgm_ops);
create index family_home_branch on core.family (home_branch_id);

create table core.family_membership (
  id               uuid primary key default gen_random_uuid(),
  family_id        uuid not null references core.family (id),
  devotee_id       uuid not null references core.devotee (id),
  membership_type  text not null check (membership_type in ('birth', 'marriage', 'adoption', 'other')),
  is_primary       boolean not null default false,
  valid_from       date,
  valid_to         date,
  reason           text check (reason is null or length(btrim(reason)) between 1 and 500),
  end_reason       text check (end_reason is null or length(btrim(end_reason)) between 1 and 500),
  added_by         uuid default auth.uid(),
  added_at         timestamptz not null default clock_timestamp(),
  ended_by         uuid,
  ended_at         timestamptz,
  check (valid_to is null or valid_from is null or valid_to >= valid_from),
  check ((valid_to is null) = (end_reason is null)),
  check ((valid_to is null) = (ended_at is null)),
  check (valid_to is null or not is_primary)
);
create unique index family_membership_one_open on core.family_membership (family_id, devotee_id) where valid_to is null;
create unique index family_membership_one_primary on core.family_membership (devotee_id)
  where valid_to is null and is_primary;
create index family_membership_devotee on core.family_membership (devotee_id);
create index family_membership_family on core.family_membership (family_id) where valid_to is null;

-- -----------------------------------------------------------------------------
-- Triggers: updated_at, audit, never delete, history is only closed
-- -----------------------------------------------------------------------------
create trigger relationship_type_set_updated before update on core.relationship_type
  for each row execute function core.tg_set_updated();
create trigger family_set_updated before update on core.family
  for each row execute function core.tg_set_updated();

create trigger relationship_type_audit after insert or update or delete on core.relationship_type
  for each row execute function audit.tg_log_change();
create trigger devotee_relationship_audit after insert or update or delete on core.devotee_relationship
  for each row execute function audit.tg_log_change();
create trigger family_audit after insert or update or delete on core.family
  for each row execute function audit.tg_log_change();
create trigger family_membership_audit after insert or update or delete on core.family_membership
  for each row execute function audit.tg_log_change();

create trigger relationship_type_no_delete before delete on core.relationship_type
  for each row execute function core.tg_block_delete();
create trigger devotee_relationship_no_delete before delete on core.devotee_relationship
  for each row execute function core.tg_block_delete();
create trigger family_no_delete before delete on core.family
  for each row execute function core.tg_block_delete();
create trigger family_membership_no_delete before delete on core.family_membership
  for each row execute function core.tg_block_delete();

-- Who is related to whom, how and since when never changes; an open edge can
-- be ended (once) and its verification status can change.
create or replace function core.tg_relationship_close_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.valid_to is not null
     or new.pair_id <> old.pair_id
     or new.from_devotee_id <> old.from_devotee_id or new.to_devotee_id <> old.to_devotee_id
     or new.relationship_type_id <> old.relationship_type_id
     or new.valid_from is distinct from old.valid_from
     or new.source <> old.source
     or new.added_by is distinct from old.added_by or new.added_at <> old.added_at then
    raise exception 'relationship history cannot be changed' using errcode = 'insufficient_privilege';
  end if;
  return new;
end;
$$;
create trigger devotee_relationship_close_only before update on core.devotee_relationship
  for each row execute function core.tg_relationship_close_only();

-- A membership can move its primary mark and be ended (once); nothing else.
create or replace function core.tg_membership_close_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.valid_to is not null
     or new.family_id <> old.family_id or new.devotee_id <> old.devotee_id
     or new.membership_type <> old.membership_type
     or new.valid_from is distinct from old.valid_from
     or new.reason is distinct from old.reason
     or new.added_by is distinct from old.added_by or new.added_at <> old.added_at then
    raise exception 'family history cannot be changed' using errcode = 'insufficient_privilege';
  end if;
  return new;
end;
$$;
create trigger family_membership_close_only before update on core.family_membership
  for each row execute function core.tg_membership_close_only();

alter table core.relationship_type    enable row level security;
alter table core.devotee_relationship enable row level security;
alter table core.family               enable row level security;
alter table core.family_membership    enable row level security;
revoke all on core.relationship_type, core.devotee_relationship, core.family, core.family_membership
  from public, anon, authenticated;
revoke all on sequence core.family_code_seq from public, anon, authenticated;
revoke execute on function core.tg_relationship_close_only() from public, anon, authenticated;
revoke execute on function core.tg_membership_close_only()   from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------

-- A family is in the user's area when its home branch is, or any current
-- member is.
create or replace function core.family_in_scope(p_family_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_global_scope()
      or exists (select 1 from core.family f where f.id = p_family_id and core.branch_in_scope(f.home_branch_id))
      or exists (select 1 from core.family_membership m
                 where m.family_id = p_family_id and m.valid_to is null
                   and core.devotee_in_scope(m.devotee_id));
$$;

-- Raise unless the caller holds p_permission and may see the family. Same
-- message for a missing family and one outside the area.
create or replace function core.require_family_access(p_family_id uuid, p_permission text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  perform core.require_permission(p_permission);
  if not exists (select 1 from core.family where id = p_family_id) or not core.family_in_scope(p_family_id) then
    raise exception 'family not found' using errcode = 'no_data_found';
  end if;
end;
$$;

-- Raise unless the caller may change this devotee's family links: the
-- permission, the devotee in the user's area, and an active record.
create or replace function core.require_family_editable(p_devotee_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_active_user();
  perform core.require_devotee_access(p_devotee_id, 'family.manage');
  if (select record_status from core.devotee where id = p_devotee_id) <> 'active' then
    raise exception 'only active records can be linked' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

-- One person as the family screens show them. Outside the user's area: name,
-- gender, life status and branch only.
create or replace function core.family_person(p_devotee_id uuid, p_with_address boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  d core.devotee;
  v_in_scope boolean := core.devotee_in_scope(p_devotee_id);
  v_branch_name text;
  v_branch_name_gu text;
  v_cur core.devotee_address;
  v_prev core.devotee_address;
  v_result jsonb;
begin
  select * into d from core.devotee where id = p_devotee_id;
  if not found then
    return null;
  end if;
  select b.name, b.name_gu into v_branch_name, v_branch_name_gu
  from core.devotee_branch_assignment a join core.branch b on b.id = a.branch_id
  where a.devotee_id = p_devotee_id and a.valid_to is null;

  v_result := jsonb_build_object(
    'id', d.id,
    'devotee_code', d.devotee_code,
    'full_name', core.devotee_full_name(d.first_name, d.middle_name, d.surname),
    'full_name_gu', core.devotee_full_name(d.first_name_gu, d.middle_name_gu, d.surname_gu),
    'gender', d.gender,
    'life_status', d.life_status,
    'record_status', d.record_status,
    'branch_name', v_branch_name,
    'branch_name_gu', v_branch_name_gu,
    'in_scope', v_in_scope);

  if p_with_address and v_in_scope then
    select * into v_cur from core.devotee_address
    where devotee_id = p_devotee_id and address_type = 'current_residential' and valid_to is null;
    select * into v_prev from core.devotee_address
    where devotee_id = p_devotee_id and address_type = 'current_residential' and valid_to is not null
    order by valid_to desc, created_at desc
    limit 1;
    v_result := v_result || jsonb_build_object(
      'current_address', case when v_cur.id is null then null else jsonb_build_object(
        'full_address', v_cur.full_address,
        'place', core.geo_full_name(v_cur.geo_unit_id, false),
        'place_gu', core.geo_full_name(v_cur.geo_unit_id, true),
        'valid_from', v_cur.valid_from) end,
      'previous_address', case when v_prev.id is null then null else jsonb_build_object(
        'full_address', v_prev.full_address,
        'place', core.geo_full_name(v_prev.geo_unit_id, false),
        'place_gu', core.geo_full_name(v_prev.geo_unit_id, true),
        'valid_from', v_prev.valid_from,
        'valid_to', v_prev.valid_to) end);
  end if;
  return v_result;
end;
$$;

-- Relationships the family screens work out from the entered ones, through
-- one person in between: grandparents and grandchildren, brothers and sisters
-- (a shared parent), parents-in-law (the spouse's parents) and children-in-
-- law (a child's spouse). Only current relationships count. People with an
-- entered relationship to p_devotee_id are left out, as is the person.
create or replace function core.derived_relations(p_devotee_id uuid)
returns table (other_id uuid, code text, via_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  with e as (
    select r.from_devotee_id f, r.to_devotee_id t, k.kind
    from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
    where r.valid_to is null and r.verification_status <> 'rejected'
  ),
  -- e1.f is e1.kind of e1.t
  cand as (
    -- my parents' parents
    select g.f other, 'grandparent' rel, p.f via, 1 prio
    from e p join e g on g.t = p.f and g.kind = 'parent'
    where p.t = p_devotee_id and p.kind = 'parent'
    union all
    -- my children's children
    select gc.t, 'grandchild', c.t, 2
    from e c join e gc on gc.f = c.t and gc.kind = 'parent'
    where c.f = p_devotee_id and c.kind = 'parent'
    union all
    -- my parents' other children
    select s.t, 'sibling', p.f, 3
    from e p join e s on s.f = p.f and s.kind = 'parent'
    where p.t = p_devotee_id and p.kind = 'parent' and s.t <> p_devotee_id
    union all
    -- my spouse's parents
    select pp.f, 'parent_in_law', sp.f, 4
    from e sp join e pp on pp.t = sp.f and pp.kind = 'parent'
    where sp.t = p_devotee_id and sp.kind = 'spouse'
    union all
    -- my children's spouses
    select cs.f, 'child_in_law', c.t, 5
    from e c join e cs on cs.t = c.t and cs.kind = 'spouse'
    where c.f = p_devotee_id and c.kind = 'parent'
  ),
  picked as (
    select distinct on (c.other) c.other, c.rel, c.via
    from cand c
    where c.other <> p_devotee_id
      and not exists (select 1 from e where e.f = c.other and e.t = p_devotee_id)
    order by c.other, c.prio
  )
  select p.other,
         case p.rel
           when 'grandparent'   then case d.gender when 'male' then 'grandfather'   else 'grandmother'     end
           when 'grandchild'    then case d.gender when 'male' then 'grandson'      else 'granddaughter'   end
           when 'sibling'       then case d.gender when 'male' then 'brother'       else 'sister'          end
           when 'parent_in_law' then case d.gender when 'male' then 'father_in_law' else 'mother_in_law'   end
           else                      case d.gender when 'male' then 'son_in_law'    else 'daughter_in_law' end
         end,
         p.via
  from picked p join core.devotee d on d.id = p.other
  where d.record_status in ('active', 'archived');
$$;

-- How p_other is related to p_devotee: an entered relationship first, else a
-- derived one. Null when neither.
create or replace function core.relation_between(p_other uuid, p_devotee uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select jsonb_build_object('code', k.code, 'label_en', k.label_en, 'label_gu', k.label_gu, 'derived', false)
     from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
     where r.from_devotee_id = p_other and r.to_devotee_id = p_devotee and r.valid_to is null),
    (select jsonb_build_object('code', k.code, 'label_en', k.label_en, 'label_gu', k.label_gu, 'derived', true,
                               'via_name', core.devotee_full_name(v.first_name, v.middle_name, v.surname),
                               'via_name_gu', core.devotee_full_name(v.first_name_gu, v.middle_name_gu, v.surname_gu))
     from core.derived_relations(p_devotee) x
     join core.relationship_type k on k.code = x.code
     join core.devotee v on v.id = x.via_id
     where x.other_id = p_other));
$$;

-- Write an edge and its reverse. Checks the types and genders; the caller
-- checks access.
create or replace function core.insert_relationship_pair(
  p_from uuid, p_type_id uuid, p_to uuid, p_valid_from date
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  t core.relationship_type;
  v_from_gender text;
  v_to_gender text;
  v_inverse uuid;
  v_pair uuid := gen_random_uuid();
begin
  if p_from = p_to then
    raise exception 'a person cannot be related to themselves' using errcode = 'invalid_parameter_value';
  end if;
  select * into t from core.relationship_type where id = p_type_id;
  if not found or not t.is_active then
    raise exception 'choose a relationship' using errcode = 'invalid_parameter_value';
  end if;
  select gender into v_from_gender from core.devotee where id = p_from;
  select gender into v_to_gender from core.devotee where id = p_to;
  if t.from_gender is not null and t.from_gender <> v_from_gender then
    raise exception 'this relationship does not match the person''s gender' using errcode = 'invalid_parameter_value';
  end if;
  v_inverse := case v_to_gender when 'male' then t.inverse_male_id else t.inverse_female_id end;
  if v_inverse is null then
    raise exception 'this relationship has no reverse for a %; ask an admin to set one',
      case v_to_gender when 'male' then 'man' else 'woman' end
      using errcode = 'invalid_parameter_value';
  end if;
  if p_valid_from > current_date then
    raise exception 'the date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.devotee_relationship
             where valid_to is null
               and ((from_devotee_id = p_from and to_devotee_id = p_to)
                    or (from_devotee_id = p_to and to_devotee_id = p_from))) then
    raise exception 'these two people are already related; end that relationship first'
      using errcode = 'unique_violation';
  end if;
  if t.kind = 'spouse' and exists (
       select 1 from core.devotee_relationship r join core.relationship_type k on k.id = r.relationship_type_id
       where r.valid_to is null and k.kind = 'spouse' and r.to_devotee_id in (p_from, p_to)) then
    raise exception 'one of them already has a current husband or wife' using errcode = 'unique_violation';
  end if;

  insert into core.devotee_relationship (pair_id, from_devotee_id, to_devotee_id, relationship_type_id, valid_from)
  values (v_pair, p_from, p_to, p_type_id, p_valid_from),
         (v_pair, p_to, p_from, v_inverse, p_valid_from);
  return v_pair;
end;
$$;

-- Unmark the devotee's current primary family, then add a membership.
create or replace function core.insert_membership(
  p_family_id uuid, p_devotee_id uuid, p_type text, p_from date, p_reason text, p_primary boolean
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_primary boolean := coalesce(p_primary,
                                not exists (select 1 from core.family_membership
                                            where devotee_id = p_devotee_id and valid_to is null and is_primary));
begin
  if p_type is null or p_type not in ('birth', 'marriage', 'adoption', 'other') then
    raise exception 'choose how they belong to the family' using errcode = 'invalid_parameter_value';
  end if;
  if p_from > current_date then
    raise exception 'the date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.family_membership
             where family_id = p_family_id and devotee_id = p_devotee_id and valid_to is null) then
    raise exception 'this devotee is already in the family' using errcode = 'unique_violation';
  end if;
  if v_primary then
    update core.family_membership set is_primary = false
    where devotee_id = p_devotee_id and valid_to is null and is_primary;
  end if;
  insert into core.family_membership (family_id, devotee_id, membership_type, is_primary, valid_from, reason)
  values (p_family_id, p_devotee_id, p_type, v_primary, p_from, nullif(btrim(p_reason), ''))
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function core.check_family_fields(p_name text, p_name_gu text, p_notes text)
returns void
language plpgsql
immutable
set search_path = ''
as $$
begin
  if length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'enter a family name' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(p_name)) > 120 or length(btrim(coalesce(p_name_gu, ''))) > 120 then
    raise exception 'the family name is too long' using errcode = 'invalid_parameter_value';
  end if;
  if length(coalesce(p_notes, '')) > 2000 then
    raise exception 'the notes are too long' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

create or replace function core.check_family_branch(p_branch_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_branch_id is null or not exists (select 1 from core.branch where id = p_branch_id and is_active) then
    raise exception 'choose the family''s branch' using errcode = 'invalid_parameter_value';
  end if;
  if not core.branch_in_scope(p_branch_id) then
    raise exception 'that branch is outside your areas' using errcode = 'insufficient_privilege';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- API: relationship types
-- -----------------------------------------------------------------------------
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
  if not (v_manage or core.has_permission('family.read')) then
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

create or replace function core.check_relationship_type(
  p_id uuid, p_label_en text, p_label_gu text, p_from_gender text, p_inverse_male uuid, p_inverse_female uuid
)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if length(btrim(coalesce(p_label_en, ''))) = 0 then
    raise exception 'enter a name' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(p_label_en)) > 60 or length(btrim(coalesce(p_label_gu, ''))) > 60 then
    raise exception 'the name is too long' using errcode = 'invalid_parameter_value';
  end if;
  if p_from_gender is not null and p_from_gender not in ('male', 'female') then
    raise exception 'choose who this relationship is for' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.relationship_type
             where lower(btrim(label_en)) = lower(btrim(p_label_en)) and id is distinct from p_id) then
    raise exception 'a relationship with this name already exists' using errcode = 'unique_violation';
  end if;
  if p_inverse_male is not null and p_inverse_male is distinct from p_id and not exists (
       select 1 from core.relationship_type where id = p_inverse_male and coalesce(from_gender, 'male') = 'male') then
    raise exception 'the reverse for a man must be a relationship a man can have' using errcode = 'invalid_parameter_value';
  end if;
  if p_inverse_female is not null and p_inverse_female is distinct from p_id and not exists (
       select 1 from core.relationship_type where id = p_inverse_female and coalesce(from_gender, 'female') = 'female') then
    raise exception 'the reverse for a woman must be a relationship a woman can have' using errcode = 'invalid_parameter_value';
  end if;
end;
$$;

-- An admin-added type. Its reverses may be set now or later; a type whose
-- own reverse is itself (such as "cousin") is set with the update.
create or replace function public.admin_relationship_type_create(
  p_label_en text, p_label_gu text default null, p_from_gender text default null,
  p_inverse_male_id uuid default null, p_inverse_female_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_active_user();
  perform core.require_permission('relationship_type.manage');
  perform core.check_relationship_type(null, p_label_en, p_label_gu, p_from_gender, p_inverse_male_id, p_inverse_female_id);
  insert into core.relationship_type (code, label_en, label_gu, from_gender, inverse_male_id, inverse_female_id, sort_order)
  values ('custom_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12),
          btrim(p_label_en), nullif(btrim(p_label_gu), ''), p_from_gender,
          p_inverse_male_id, p_inverse_female_id,
          (select coalesce(max(sort_order), 0) + 1 from core.relationship_type))
  returning id into v_id;
  return v_id;
end;
$$;

-- The seeded types keep their gender, reverses and on/off state, since
-- marriage and the family screen rely on them; their names can change.
create or replace function public.admin_relationship_type_update(
  p_id uuid, p_label_en text, p_label_gu text, p_from_gender text,
  p_inverse_male_id uuid, p_inverse_female_id uuid, p_is_active boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  t core.relationship_type;
begin
  perform core.require_active_user();
  perform core.require_permission('relationship_type.manage');
  select * into t from core.relationship_type where id = p_id for update;
  if not found then
    raise exception 'relationship type not found' using errcode = 'no_data_found';
  end if;
  if t.is_system then
    if p_from_gender is distinct from t.from_gender or p_inverse_male_id is distinct from t.inverse_male_id
       or p_inverse_female_id is distinct from t.inverse_female_id or p_is_active is distinct from t.is_active then
      raise exception 'only the names of a built-in relationship can change' using errcode = 'insufficient_privilege';
    end if;
  end if;
  perform core.check_relationship_type(p_id, p_label_en, p_label_gu, p_from_gender, p_inverse_male_id, p_inverse_female_id);
  update core.relationship_type
  set label_en = btrim(p_label_en), label_gu = nullif(btrim(p_label_gu), ''), from_gender = p_from_gender,
      inverse_male_id = p_inverse_male_id, inverse_female_id = p_inverse_female_id,
      is_active = coalesce(p_is_active, true)
  where id = p_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- API: relationships
-- -----------------------------------------------------------------------------

-- "p_from is the <type> of p_to". Both devotees must be in the user's area
-- and active. The reverse is added at the same time.
create or replace function public.devotee_add_relationship(
  p_from uuid, p_type_id uuid, p_to uuid, p_valid_from date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_family_editable(p_from);
  perform core.require_family_editable(p_to);
  return core.insert_relationship_pair(p_from, p_type_id, p_to, p_valid_from);
end;
$$;

-- End a relationship and its reverse: 'ended' (for example a divorce) or
-- 'mistake' (entered wrongly). Either person being in the user's area is
-- enough, so a relationship can be ended after one of them has moved away.
create or replace function public.devotee_end_relationship(
  p_relationship_id uuid, p_kind text, p_reason text, p_valid_to date default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r core.devotee_relationship;
  v_to date := coalesce(p_valid_to, current_date);
begin
  perform core.require_active_user();
  perform core.require_permission('family.manage');
  select * into r from core.devotee_relationship where id = p_relationship_id;
  if not found or not (core.devotee_in_scope(r.from_devotee_id) or core.devotee_in_scope(r.to_devotee_id)) then
    raise exception 'relationship not found' using errcode = 'no_data_found';
  end if;
  if r.valid_to is not null then
    raise exception 'this relationship has already ended' using errcode = 'invalid_parameter_value';
  end if;
  if p_kind is null or p_kind not in ('ended', 'mistake') then
    raise exception 'say whether it ended or was entered by mistake' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  if v_to > current_date then
    raise exception 'the end date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if r.valid_from is not null and v_to < r.valid_from then
    raise exception 'the end date is before the relationship started' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee_relationship
  set valid_to = v_to, end_kind = p_kind, end_reason = btrim(p_reason),
      ended_by = auth.uid(), ended_at = clock_timestamp()
  where pair_id = r.pair_id and valid_to is null;
end;
$$;

-- The family part of a profile: families the devotee belongs or belonged
-- to, the people related to them (entered and derived) and ended
-- relationships. Each relationship reads "<other> is the <label> of this
-- devotee".
create or replace function public.devotee_family(p_devotee_id uuid)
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
  return jsonb_build_object(
    'memberships', coalesce((
      select jsonb_agg(jsonb_build_object(
               'membership_id', m.id, 'family_id', f.id, 'family_code', f.family_code,
               'family_name', f.family_name, 'family_name_gu', f.family_name_gu,
               'branch_name', b.name, 'branch_name_gu', b.name_gu,
               'membership_type', m.membership_type, 'is_primary', m.is_primary,
               'valid_from', m.valid_from, 'valid_to', m.valid_to,
               'reason', m.reason, 'end_reason', m.end_reason,
               'in_scope', core.family_in_scope(f.id))
             order by m.valid_to nulls first, m.is_primary desc, m.added_at)
      from core.family_membership m
      join core.family f on f.id = m.family_id
      join core.branch b on b.id = f.home_branch_id
      where m.devotee_id = p_devotee_id), '[]'::jsonb),
    'relationships', coalesce((
      select jsonb_agg(jsonb_build_object(
               'relationship_id', r.id, 'type_id', k.id, 'code', k.code, 'kind', k.kind,
               'label_en', k.label_en, 'label_gu', k.label_gu,
               'valid_from', r.valid_from, 'verification_status', r.verification_status,
               'person', core.family_person(r.from_devotee_id))
             order by k.sort_order, d.date_of_birth nulls last, d.first_name)
      from core.devotee_relationship r
      join core.relationship_type k on k.id = r.relationship_type_id
      join core.devotee d on d.id = r.from_devotee_id
      where r.to_devotee_id = p_devotee_id and r.valid_to is null
        and d.record_status in ('active', 'archived')), '[]'::jsonb),
    'derived', coalesce((
      select jsonb_agg(jsonb_build_object(
               'code', k.code, 'label_en', k.label_en, 'label_gu', k.label_gu,
               'via_name', core.devotee_full_name(v.first_name, v.middle_name, v.surname),
               'via_name_gu', core.devotee_full_name(v.first_name_gu, v.middle_name_gu, v.surname_gu),
               'person', core.family_person(x.other_id))
             order by k.sort_order)
      from core.derived_relations(p_devotee_id) x
      join core.relationship_type k on k.code = x.code
      join core.devotee v on v.id = x.via_id), '[]'::jsonb),
    'history', coalesce((
      select jsonb_agg(jsonb_build_object(
               'relationship_id', r.id, 'code', k.code, 'kind', k.kind,
               'label_en', k.label_en, 'label_gu', k.label_gu,
               'valid_from', r.valid_from, 'valid_to', r.valid_to,
               'end_kind', r.end_kind, 'end_reason', r.end_reason,
               'ended_by', core.user_name(r.ended_by),
               'person', core.family_person(r.from_devotee_id))
             order by r.ended_at desc)
      from core.devotee_relationship r
      join core.relationship_type k on k.id = r.relationship_type_id
      join core.devotee d on d.id = r.from_devotee_id
      where r.to_devotee_id = p_devotee_id and r.valid_to is not null
        and d.record_status in ('active', 'archived')), '[]'::jsonb),
    'can_manage', core.has_permission('family.manage')
                  and (select record_status from core.devotee where id = p_devotee_id) = 'active'
  );
end;
$$;

-- -----------------------------------------------------------------------------
-- API: families
-- -----------------------------------------------------------------------------
create or replace function public.family_list(
  p_query text default null,
  p_branch_id uuid default null,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (id uuid, family_code text, family_name text, family_name_gu text,
               home_branch_id uuid, branch_name text, branch_name_gu text,
               member_count integer, head_name text, total_count bigint)
language plpgsql
stable
security definer
set search_path = extensions
as $$
declare
  v_q text := lower(btrim(coalesce(p_query, '')));
begin
  perform core.require_active_user();
  perform core.require_permission('family.read');
  return query
  with hits as (
    select f.*
    from core.family f
    where (p_branch_id is null or f.home_branch_id = p_branch_id)
      and core.family_in_scope(f.id)
      and (v_q = ''
           or lower(f.family_name) like '%' || v_q || '%'
           or lower(coalesce(f.family_name_gu, '')) like '%' || v_q || '%'
           or lower(f.family_code) = v_q
           or exists (select 1 from core.family_membership m join core.devotee d on d.id = m.devotee_id
                      where m.family_id = f.id and m.valid_to is null
                        and d.search_text like '%' || v_q || '%'))
  )
  select h.id, h.family_code, h.family_name, h.family_name_gu, h.home_branch_id, b.name, b.name_gu,
         (select count(*)::int from core.family_membership m where m.family_id = h.id and m.valid_to is null),
         (select core.devotee_full_name(d.first_name, d.middle_name, d.surname)
          from core.devotee d where d.id = h.head_devotee_id),
         count(*) over ()
  from hits h join core.branch b on b.id = h.home_branch_id
  order by lower(h.family_name), h.family_code
  limit least(greatest(coalesce(p_limit, 50), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- FAM-02: the family with its current members, each with how they are
-- related to p_for_devotee (the head when not given), and the members who
-- have left.
create or replace function public.family_get(p_family_id uuid, p_for_devotee uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  f core.family;
  v_for uuid;
begin
  perform core.require_family_access(p_family_id, 'family.read');
  select * into f from core.family where id = p_family_id;
  v_for := coalesce(p_for_devotee, f.head_devotee_id);
  return jsonb_build_object(
    'id', f.id, 'family_code', f.family_code, 'family_name', f.family_name, 'family_name_gu', f.family_name_gu,
    'home_branch_id', f.home_branch_id,
    'branch_name', (select name from core.branch where id = f.home_branch_id),
    'branch_name_gu', (select name_gu from core.branch where id = f.home_branch_id),
    'head_devotee_id', f.head_devotee_id,
    'notes', f.notes,
    'for_devotee_id', v_for,
    'can_manage', core.has_permission('family.manage'),
    'members', coalesce((
      select jsonb_agg(jsonb_build_object(
               'membership_id', m.id, 'membership_type', m.membership_type, 'is_primary', m.is_primary,
               'valid_from', m.valid_from, 'reason', m.reason,
               'person', core.family_person(m.devotee_id, true),
               'relation', case when v_for is null then null
                                when m.devotee_id = v_for then jsonb_build_object('code', 'self')
                                else core.relation_between(m.devotee_id, v_for) end)
             order by (m.devotee_id = f.head_devotee_id) desc, d.date_of_birth nulls last, d.first_name)
      from core.family_membership m join core.devotee d on d.id = m.devotee_id
      where m.family_id = p_family_id and m.valid_to is null), '[]'::jsonb),
    'history', coalesce((
      select jsonb_agg(jsonb_build_object(
               'membership_id', m.id, 'membership_type', m.membership_type,
               'valid_from', m.valid_from, 'valid_to', m.valid_to,
               'reason', m.reason, 'end_reason', m.end_reason,
               'ended_by', core.user_name(m.ended_by),
               'person', core.family_person(m.devotee_id))
             order by m.ended_at desc)
      from core.family_membership m
      where m.family_id = p_family_id and m.valid_to is not null), '[]'::jsonb)
  );
end;
$$;

create or replace function public.family_create(
  p_name text, p_name_gu text default null, p_home_branch_id uuid default null, p_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_active_user();
  perform core.require_permission('family.manage');
  perform core.check_family_fields(p_name, p_name_gu, p_notes);
  perform core.check_family_branch(p_home_branch_id);
  insert into core.family (family_name, family_name_gu, home_branch_id, notes)
  values (btrim(p_name), nullif(btrim(p_name_gu), ''), p_home_branch_id, nullif(btrim(p_notes), ''))
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.family_update(
  p_id uuid, p_name text, p_name_gu text, p_home_branch_id uuid, p_head_devotee_id uuid, p_notes text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  f core.family;
begin
  perform core.require_family_access(p_id, 'family.manage');
  perform core.check_family_fields(p_name, p_name_gu, p_notes);
  select * into f from core.family where id = p_id for update;
  if p_home_branch_id is distinct from f.home_branch_id then
    perform core.check_family_branch(p_home_branch_id);
  end if;
  if p_head_devotee_id is not null and not exists (
       select 1 from core.family_membership
       where family_id = p_id and devotee_id = p_head_devotee_id and valid_to is null) then
    raise exception 'the head of the family must be a current member' using errcode = 'invalid_parameter_value';
  end if;
  update core.family
  set family_name = btrim(p_name), family_name_gu = nullif(btrim(p_name_gu), ''),
      home_branch_id = p_home_branch_id, head_devotee_id = p_head_devotee_id,
      notes = nullif(btrim(p_notes), '')
  where id = p_id;
end;
$$;

-- Add a devotee to a family. p_make_primary null: primary only when they
-- have no primary family yet.
create or replace function public.family_add_member(
  p_family_id uuid, p_devotee_id uuid, p_membership_type text,
  p_valid_from date default null, p_reason text default null, p_make_primary boolean default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_family_access(p_family_id, 'family.manage');
  perform core.require_family_editable(p_devotee_id);
  return core.insert_membership(p_family_id, p_devotee_id, p_membership_type, p_valid_from, p_reason, p_make_primary);
end;
$$;

-- A member leaves the family. The row stays as history; a head who leaves is
-- no longer the head.
create or replace function public.family_end_membership(
  p_membership_id uuid, p_reason text, p_valid_to date default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m core.family_membership;
  v_to date := coalesce(p_valid_to, current_date);
begin
  select * into m from core.family_membership where id = p_membership_id;
  if not found then
    raise exception 'family not found' using errcode = 'no_data_found';
  end if;
  perform core.require_family_access(m.family_id, 'family.manage');
  if m.valid_to is not null then
    raise exception 'this membership has already ended' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  if v_to > current_date then
    raise exception 'the end date cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if m.valid_from is not null and v_to < m.valid_from then
    raise exception 'the end date is before they joined' using errcode = 'invalid_parameter_value';
  end if;
  update core.family_membership
  set valid_to = v_to, end_reason = btrim(p_reason), is_primary = false,
      ended_by = auth.uid(), ended_at = clock_timestamp()
  where id = m.id;
  update core.family set head_devotee_id = null
  where id = m.family_id and head_devotee_id = m.devotee_id;
end;
$$;

-- Make this the family the devotee is counted under today.
create or replace function public.family_set_primary(p_membership_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m core.family_membership;
begin
  perform core.require_active_user();
  perform core.require_permission('family.manage');
  select * into m from core.family_membership where id = p_membership_id;
  if not found or not core.devotee_in_scope(m.devotee_id) then
    raise exception 'family not found' using errcode = 'no_data_found';
  end if;
  perform core.require_family_editable(m.devotee_id);
  if m.valid_to is not null then
    raise exception 'this membership has ended' using errcode = 'invalid_parameter_value';
  end if;
  update core.family_membership set is_primary = false
  where devotee_id = m.devotee_id and valid_to is null and is_primary and id <> m.id;
  update core.family_membership set is_primary = true where id = m.id;
end;
$$;

-- -----------------------------------------------------------------------------
-- API: marriage (FAM-05)
-- -----------------------------------------------------------------------------

-- Record a marriage in one transaction:
-- 1. husband and wife relationships from the marriage date (if known);
-- 2. family: 'join' adds the moving spouse to p_family_id (usually the other
--    spouse's family) as their primary family; 'new' starts a family for the
--    couple, both primary members; 'none' changes no family. Earlier families
--    stay open, only no longer primary, so birth relationships and
--    memberships are never lost (BR-36);
-- 3. optionally moves the moving spouse to p_new_branch_id from the marriage
--    date (or today), keeping the old branch as history.
-- p_mover is 'bride' or 'groom'. Both spouses must be in the user's area,
-- active and alive.
create or replace function public.devotee_record_marriage(
  p_bride uuid,
  p_groom uuid,
  p_marriage_date date default null,
  p_mover text default 'bride',
  p_family_mode text default 'none',
  p_family_id uuid default null,
  p_new_family_name text default null,
  p_new_family_name_gu text default null,
  p_new_family_branch_id uuid default null,
  p_new_branch_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mover uuid;
  v_other uuid;
  v_pair uuid;
  v_family uuid;
  v_membership uuid;
  v_from date := coalesce(p_marriage_date, current_date);
  v_assign core.devotee_branch_assignment;
begin
  perform core.require_family_editable(p_bride);
  perform core.require_family_editable(p_groom);
  if (select gender from core.devotee where id = p_bride) <> 'female'
     or (select gender from core.devotee where id = p_groom) <> 'male' then
    raise exception 'choose the bride and the groom' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.devotee where id in (p_bride, p_groom) and life_status <> 'alive') then
    raise exception 'a marriage can only be recorded for living devotees; add the relationship instead'
      using errcode = 'invalid_parameter_value';
  end if;
  if p_mover is null or p_mover not in ('bride', 'groom') then
    raise exception 'choose who moves to the new family' using errcode = 'invalid_parameter_value';
  end if;
  if p_family_mode is null or p_family_mode not in ('join', 'new', 'none') then
    raise exception 'choose what happens to the families' using errcode = 'invalid_parameter_value';
  end if;
  v_mover := case p_mover when 'bride' then p_bride else p_groom end;
  v_other := case p_mover when 'bride' then p_groom else p_bride end;

  -- 1. The relationships.
  v_pair := core.insert_relationship_pair(
    p_groom, (select id from core.relationship_type where code = 'husband'), p_bride, p_marriage_date);

  -- 2. The families.
  if p_family_mode = 'join' then
    if p_family_id is null then
      raise exception 'choose the family to join' using errcode = 'invalid_parameter_value';
    end if;
    perform core.require_family_access(p_family_id, 'family.manage');
    v_family := p_family_id;
    select id into v_membership from core.family_membership
    where family_id = v_family and devotee_id = v_mover and valid_to is null;
    if v_membership is null then
      v_membership := core.insert_membership(v_family, v_mover, 'marriage', p_marriage_date, 'Marriage', true);
    else
      update core.family_membership set is_primary = false
      where devotee_id = v_mover and valid_to is null and is_primary and id <> v_membership;
      update core.family_membership set is_primary = true where id = v_membership;
    end if;
  elsif p_family_mode = 'new' then
    perform core.check_family_fields(p_new_family_name, p_new_family_name_gu, null);
    perform core.check_family_branch(p_new_family_branch_id);
    insert into core.family (family_name, family_name_gu, home_branch_id, head_devotee_id)
    values (btrim(p_new_family_name), nullif(btrim(p_new_family_name_gu), ''), p_new_family_branch_id, null)
    returning id into v_family;
    v_membership := core.insert_membership(v_family, v_mover, 'marriage', p_marriage_date, 'Marriage', true);
    perform core.insert_membership(v_family, v_other, 'marriage', p_marriage_date, 'Marriage', true);
  end if;

  -- 3. The branch.
  -- A marriage recorded late can be older than the current branch row; the
  -- move then counts from that row's start. Already in that branch: no move.
  if p_new_branch_id is not null then
    select * into v_assign from core.devotee_branch_assignment
    where devotee_id = v_mover and valid_to is null;
    if not found or v_assign.branch_id <> p_new_branch_id then
      perform public.devotee_change_branch(v_mover, p_new_branch_id, 'Marriage',
                                           greatest(v_from, coalesce(v_assign.valid_from, v_from)));
    end if;
  end if;

  return jsonb_build_object('pair_id', v_pair, 'family_id', v_family, 'membership_id', v_membership,
                            'mover_id', v_mover);
end;
$$;

-- -----------------------------------------------------------------------------
-- Grants: the app calls only the public functions, as a signed-in user.
-- -----------------------------------------------------------------------------
revoke execute on function core.family_in_scope(uuid)                               from public, anon, authenticated;
revoke execute on function core.require_family_access(uuid, text)                   from public, anon, authenticated;
revoke execute on function core.require_family_editable(uuid)                       from public, anon, authenticated;
revoke execute on function core.family_person(uuid, boolean)                        from public, anon, authenticated;
revoke execute on function core.derived_relations(uuid)                             from public, anon, authenticated;
revoke execute on function core.relation_between(uuid, uuid)                        from public, anon, authenticated;
revoke execute on function core.insert_relationship_pair(uuid, uuid, uuid, date)    from public, anon, authenticated;
revoke execute on function core.insert_membership(uuid, uuid, text, date, text, boolean) from public, anon, authenticated;
revoke execute on function core.check_family_fields(text, text, text)               from public, anon, authenticated;
revoke execute on function core.check_family_branch(uuid)                           from public, anon, authenticated;
revoke execute on function core.check_relationship_type(uuid, text, text, text, uuid, uuid) from public, anon, authenticated;

do $$
declare
  f text;
begin
  foreach f in array array[
    'public.relationship_type_list(boolean)',
    'public.admin_relationship_type_create(text, text, text, uuid, uuid)',
    'public.admin_relationship_type_update(uuid, text, text, text, uuid, uuid, boolean)',
    'public.devotee_add_relationship(uuid, uuid, uuid, date)',
    'public.devotee_end_relationship(uuid, text, text, date)',
    'public.devotee_family(uuid)',
    'public.family_list(text, uuid, integer, integer)',
    'public.family_get(uuid, uuid)',
    'public.family_create(text, text, uuid, text)',
    'public.family_update(uuid, text, text, uuid, uuid, text)',
    'public.family_add_member(uuid, uuid, text, date, text, boolean)',
    'public.family_end_membership(uuid, text, date)',
    'public.family_set_primary(uuid)',
    'public.devotee_record_marriage(uuid, uuid, date, text, text, uuid, text, text, uuid, uuid)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end;
$$;
