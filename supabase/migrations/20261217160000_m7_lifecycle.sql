-- =============================================================================
-- M7 · Life status and the admin-only association status
--
-- Life status (BR-20..BR-24): devotee.life_status holds the current value and
-- devotee_life_status_history keeps every change. Marking a devotee deceased
-- needs devotee.life_status.update (Admin and Restricted Admin by default),
-- deactivates any login linked to the devotee and deletes nothing. Putting a
-- devotee back to alive (a data-entry mistake) needs the new permission
-- devotee.life_status.restore, which only Admin holds by default.
--
-- Association status (BR-30..BR-32, BR-15): devotee_admin_profile holds the
-- current value, devotee_association_status_history every change. Nothing
-- changes it automatically: no trigger or scheduled job touches it after the
-- row is first written.
--
-- Admin notes: admin_note, visible to admin_note.read holders; notes marked
-- admin_only are seen only by users with an all-areas role (Admin, Restricted
-- Admin).
--
-- BR-31: nobody reads the association status or admin notes of their own
-- devotee record, whatever their role, and nobody changes their own life or
-- association status.
-- =============================================================================

insert into core.permission (code, module, description) values
  ('devotee.life_status.restore', 'lifecycle', 'Put a devotee marked deceased by mistake back to alive');
-- core.tg_grant_new_permission_to_admin gives it to Admin; no other role.

-- -----------------------------------------------------------------------------
-- Tables
-- -----------------------------------------------------------------------------
create table core.devotee_life_status_history (
  id                    uuid primary key default gen_random_uuid(),
  devotee_id            uuid not null references core.devotee (id),
  status                text not null check (status in ('alive', 'deceased')),
  date_of_death         date,
  death_is_approximate  boolean not null default false,
  death_location        text check (death_location is null or length(death_location) <= 200),
  notes                 text check (notes is null or length(notes) <= 2000),
  reason                text check (reason is null or length(reason) <= 500),
  changed_by            uuid default auth.uid(),
  changed_at            timestamptz not null default clock_timestamp(),
  check ((status = 'deceased') = (date_of_death is not null)),
  check (status = 'deceased' or (death_location is null and not death_is_approximate)),
  check (status = 'deceased' or reason is not null)
);
create index devotee_life_status_history_devotee on core.devotee_life_status_history (devotee_id, changed_at desc);

create table core.devotee_admin_profile (
  devotee_id               uuid primary key references core.devotee (id),
  association_status       text not null
                             check (association_status in ('active', 'inactive', 'temporarily_away', 'under_review')),
  association_status_since timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  updated_by               uuid
);
create index devotee_admin_profile_status on core.devotee_admin_profile (association_status);

create table core.devotee_association_status_history (
  id              uuid primary key default gen_random_uuid(),
  devotee_id      uuid not null references core.devotee (id),
  previous_status text check (previous_status in ('active', 'inactive', 'temporarily_away', 'under_review')),
  new_status      text not null check (new_status in ('active', 'inactive', 'temporarily_away', 'under_review')),
  reason          text not null check (length(btrim(reason)) between 1 and 500),
  admin_notes     text check (admin_notes is null or length(admin_notes) <= 2000),
  changed_by      uuid default auth.uid(),
  changed_at      timestamptz not null default clock_timestamp(),
  check (previous_status is distinct from new_status)
);
create index devotee_association_history_devotee on core.devotee_association_status_history (devotee_id, changed_at desc);

create table core.admin_note (
  id            uuid primary key default gen_random_uuid(),
  devotee_id    uuid not null references core.devotee (id),
  note_type     text not null check (note_type in ('general', 'status', 'family', 'verification')),
  note          text not null check (length(btrim(note)) between 1 and 4000),
  visibility    text not null check (visibility in ('admin_only', 'admin_and_editor')),
  created_by    uuid default auth.uid(),
  created_at    timestamptz not null default clock_timestamp(),
  removed_at    timestamptz,
  removed_by    uuid,
  remove_reason text,
  check ((removed_at is null) = (remove_reason is null))
);
create index admin_note_devotee on core.admin_note (devotee_id, created_at desc);

-- Audit, and nothing here is ever deleted.
create trigger devotee_admin_profile_set_updated before update on core.devotee_admin_profile
  for each row execute function core.tg_set_updated();

create trigger devotee_life_status_history_audit after insert or update or delete on core.devotee_life_status_history
  for each row execute function audit.tg_log_change();
create trigger devotee_admin_profile_audit after insert or update or delete on core.devotee_admin_profile
  for each row execute function audit.tg_log_change();
create trigger devotee_association_history_audit after insert or update or delete on core.devotee_association_status_history
  for each row execute function audit.tg_log_change();
create trigger admin_note_audit after insert or update or delete on core.admin_note
  for each row execute function audit.tg_log_change();

create trigger devotee_life_status_history_no_delete before delete on core.devotee_life_status_history
  for each row execute function core.tg_block_delete();
create trigger devotee_admin_profile_no_delete before delete on core.devotee_admin_profile
  for each row execute function core.tg_block_delete();
create trigger devotee_association_history_no_delete before delete on core.devotee_association_status_history
  for each row execute function core.tg_block_delete();
create trigger admin_note_no_delete before delete on core.admin_note
  for each row execute function core.tg_block_delete();

-- History rows are written once and never edited.
create or replace function core.tg_block_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception '% rows cannot be changed', tg_table_name using errcode = 'insufficient_privilege';
end;
$$;
create trigger devotee_life_status_history_no_update before update on core.devotee_life_status_history
  for each row execute function core.tg_block_update();
create trigger devotee_association_history_no_update before update on core.devotee_association_status_history
  for each row execute function core.tg_block_update();

alter table core.devotee_life_status_history         enable row level security;
alter table core.devotee_admin_profile               enable row level security;
alter table core.devotee_association_status_history  enable row level security;
alter table core.admin_note                          enable row level security;
revoke all on core.devotee_life_status_history, core.devotee_admin_profile,
              core.devotee_association_status_history, core.admin_note
  from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Starting association status. Every devotee gets an admin profile when the
-- record is created: 'under_review' while the record waits for approval
-- (self-registration, later), otherwise 'active' (Q7 working assumption).
-- This is the first value, not a change; it is the only time the database
-- sets it on its own.
-- -----------------------------------------------------------------------------
create or replace function core.tg_devotee_admin_profile_init()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text := case when new.record_status = 'pending' then 'under_review' else 'active' end;
begin
  insert into core.devotee_admin_profile (devotee_id, association_status, association_status_since)
  values (new.id, v_status, new.created_at);
  insert into core.devotee_association_status_history (devotee_id, previous_status, new_status, reason, changed_at)
  values (new.id, null, v_status, 'Record created', new.created_at);
  return new;
end;
$$;
create trigger devotee_admin_profile_init after insert on core.devotee
  for each row execute function core.tg_devotee_admin_profile_init();

-- Devotees added before M7.
insert into core.devotee_admin_profile (devotee_id, association_status, association_status_since)
select d.id, case when d.record_status = 'pending' then 'under_review' else 'active' end, d.created_at
from core.devotee d
on conflict do nothing;
insert into core.devotee_association_status_history (devotee_id, previous_status, new_status, reason, changed_at)
select p.devotee_id, null, p.association_status, 'Record created', p.association_status_since
from core.devotee_admin_profile p
where not exists (select 1 from core.devotee_association_status_history h where h.devotee_id = p.devotee_id);

-- -----------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------

-- Is this devotee record the signed-in user's own (any role, active or not)?
create or replace function core.is_own_record(p_devotee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from core.app_user u where u.id = auth.uid() and u.devotee_id = p_devotee_id);
$$;
grant execute on function core.is_own_record(uuid) to authenticated, service_role;

-- May the user see admin-only data (association status, admin notes) for
-- this devotee? Needs devotee.read in their area, and never their own record.
create or replace function core.can_read_admin_data(p_devotee_id uuid, p_permission text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select core.has_permission(p_permission)
     and core.has_permission('devotee.read')
     and not core.is_own_record(p_devotee_id)
     and core.devotee_in_scope(p_devotee_id)
     and exists (select 1 from core.devotee d where d.id = p_devotee_id
                 and (d.record_status = 'active' or core.has_permission('devotee.archive')));
$$;
grant execute on function core.can_read_admin_data(uuid, text) to authenticated, service_role;

create or replace function core.user_name(p_user_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  -- The display name, else the part of the email before the @.
  select coalesce(nullif(btrim(u.display_name), ''), split_part(au.email::text, '@', 1), 'Unknown user')
  from core.app_user u left join auth.users au on au.id = u.id
  where u.id = p_user_id;
$$;

create or replace function core.require_not_own_record(p_devotee_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if core.is_own_record(p_devotee_id) then
    raise exception 'you cannot change this on your own record' using errcode = 'insufficient_privilege';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Life status
-- -----------------------------------------------------------------------------

-- Death details and life status history for the profile.
create or replace function public.devotee_life_status(p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_own    boolean := core.is_own_record(p_devotee_id);
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  select life_status into v_status from core.devotee where id = p_devotee_id;
  return jsonb_build_object(
    'life_status', v_status,
    'death', (select jsonb_build_object(
                'date_of_death', h.date_of_death, 'is_approximate', h.death_is_approximate,
                'location', h.death_location, 'notes', h.notes,
                'recorded_at', h.changed_at, 'recorded_by', core.user_name(h.changed_by))
              from core.devotee_life_status_history h
              where h.devotee_id = p_devotee_id and v_status = 'deceased'
              order by h.changed_at desc limit 1),
    'history', coalesce((select jsonb_agg(jsonb_build_object(
                  'id', h.id, 'status', h.status, 'date_of_death', h.date_of_death,
                  'is_approximate', h.death_is_approximate, 'location', h.death_location,
                  'notes', h.notes, 'reason', h.reason,
                  'changed_at', h.changed_at, 'changed_by', core.user_name(h.changed_by))
                  order by h.changed_at desc)
                from core.devotee_life_status_history h where h.devotee_id = p_devotee_id), '[]'::jsonb),
    'can_mark_deceased', v_status = 'alive' and not v_own
                         and core.has_permission('devotee.life_status.update')
                         and (select record_status from core.devotee where id = p_devotee_id) = 'active',
    'can_restore', v_status = 'deceased' and not v_own
                   and core.has_permission('devotee.life_status.restore')
  );
end;
$$;

-- BR-21, BR-22: mark deceased. Writes history, sets the status and switches
-- off any login linked to the devotee. Family, addresses, photos and branch
-- history are not touched. Returns the login's user id (or null) so the
-- admin-users Edge Function can also block it in Supabase Auth.
create or replace function public.devotee_mark_deceased(
  p_devotee_id uuid,
  p_date_of_death date,
  p_is_approximate boolean default false,
  p_location text default null,
  p_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  d core.devotee;
  v_user uuid;
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.life_status.update');
  perform core.require_not_own_record(p_devotee_id);
  select * into d from core.devotee where id = p_devotee_id for update;
  if d.record_status <> 'active' then
    raise exception 'restore the record first' using errcode = 'invalid_parameter_value';
  end if;
  if d.life_status = 'deceased' then
    raise exception 'this devotee is already marked deceased' using errcode = 'invalid_parameter_value';
  end if;
  if p_date_of_death is null then
    raise exception 'enter the date of death (an approximate date is fine)' using errcode = 'invalid_parameter_value';
  end if;
  if p_date_of_death > current_date then
    raise exception 'the date of death cannot be in the future' using errcode = 'invalid_parameter_value';
  end if;
  if d.date_of_birth is not null and p_date_of_death < d.date_of_birth then
    raise exception 'the date of death is before the date of birth' using errcode = 'invalid_parameter_value';
  end if;

  insert into core.devotee_life_status_history
    (devotee_id, status, date_of_death, death_is_approximate, death_location, notes)
  values (p_devotee_id, 'deceased', p_date_of_death, coalesce(p_is_approximate, false),
          nullif(btrim(p_location), ''), nullif(btrim(p_notes), ''));
  update core.devotee set life_status = 'deceased' where id = p_devotee_id;

  update core.app_user
  set is_active = false, deactivated_at = now(), deactivation_reason = 'Marked deceased'
  where devotee_id = p_devotee_id
  returning id into v_user;
  return v_user;
end;
$$;

-- Put a devotee marked deceased by mistake back to alive. Admin only by
-- default; a reason is required and the change is kept in history. Any login
-- stays switched off until an admin turns it back on in user management.
create or replace function public.devotee_restore_alive(p_devotee_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.life_status.restore');
  perform core.require_not_own_record(p_devotee_id);
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  update core.devotee set life_status = 'alive'
  where id = p_devotee_id and life_status = 'deceased';
  if not found then
    raise exception 'this devotee is not marked deceased' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.devotee_life_status_history (devotee_id, status, reason)
  values (p_devotee_id, 'alive', btrim(p_reason));
end;
$$;

-- A login linked to a deceased devotee cannot be switched back on.
create or replace function public.admin_set_user_active(p_user_id uuid, p_active boolean, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('user.manage');

  if p_user_id = auth.uid() and not p_active then
    raise exception 'you cannot deactivate your own account' using errcode = 'insufficient_privilege';
  end if;
  if p_active and exists (select 1 from core.app_user u join core.devotee d on d.id = u.devotee_id
                          where u.id = p_user_id and d.life_status = 'deceased') then
    raise exception 'this login belongs to a devotee marked deceased' using errcode = 'invalid_parameter_value';
  end if;

  update core.app_user
  set is_active = p_active,
      deactivated_at = case when p_active then null else now() end,
      deactivation_reason = case when p_active then null else p_reason end
  where id = p_user_id;

  if not found then
    raise exception 'user % not found', p_user_id using errcode = 'no_data_found';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Association status and admin notes
-- -----------------------------------------------------------------------------

-- The profile's Admin section. Each part is null when the user may not see
-- it; a devotee user, or anyone looking at their own record, gets nulls.
create or replace function public.devotee_admin_section(p_devotee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_assoc  boolean;
  v_notes  boolean;
  v_admin  boolean := core.has_global_scope();
  v_active boolean;
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.read');
  v_assoc := core.can_read_admin_data(p_devotee_id, 'devotee.association_status.read')
          or core.can_read_admin_data(p_devotee_id, 'devotee.association_status.update');
  v_notes := core.can_read_admin_data(p_devotee_id, 'admin_note.read');
  v_active := (select record_status from core.devotee where id = p_devotee_id) = 'active';

  return jsonb_build_object(
    'association', case when v_assoc then (
      select jsonb_build_object(
        'status', p.association_status,
        'since', p.association_status_since,
        'history', coalesce((select jsonb_agg(jsonb_build_object(
                      'id', h.id, 'previous_status', h.previous_status, 'new_status', h.new_status,
                      'reason', h.reason, 'admin_notes', h.admin_notes,
                      'changed_at', h.changed_at, 'changed_by', core.user_name(h.changed_by))
                      order by h.changed_at desc)
                    from core.devotee_association_status_history h
                    where h.devotee_id = p_devotee_id), '[]'::jsonb))
      from core.devotee_admin_profile p where p.devotee_id = p_devotee_id) end,
    'can_set_association', v_assoc and v_active
                           and core.has_permission('devotee.association_status.update'),
    'notes', case when v_notes then coalesce((select jsonb_agg(jsonb_build_object(
                'id', n.id, 'note_type', n.note_type, 'note', n.note, 'visibility', n.visibility,
                'created_at', n.created_at, 'created_by', core.user_name(n.created_by),
                'can_remove', core.has_permission('admin_note.write')
                              and (v_admin or n.created_by = auth.uid()))
                order by n.created_at desc)
              from core.admin_note n
              where n.devotee_id = p_devotee_id and n.removed_at is null
                and (n.visibility = 'admin_and_editor' or v_admin)), '[]'::jsonb) end,
    'can_write_note', v_notes and v_active and core.has_permission('admin_note.write'),
    'can_write_admin_only', v_admin
  );
end;
$$;

-- BR-30, BR-32: change the association status with a reason; the previous
-- value goes into history.
create or replace function public.devotee_set_association_status(
  p_devotee_id uuid,
  p_status text,
  p_reason text,
  p_admin_notes text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old text;
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.association_status.update');
  perform core.require_not_own_record(p_devotee_id);
  if (select record_status from core.devotee where id = p_devotee_id) <> 'active' then
    raise exception 'restore the record first' using errcode = 'invalid_parameter_value';
  end if;
  if p_status is null or p_status not in ('active', 'inactive', 'temporarily_away', 'under_review') then
    raise exception 'unknown association status' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason for the change' using errcode = 'invalid_parameter_value';
  end if;

  select association_status into v_old from core.devotee_admin_profile
  where devotee_id = p_devotee_id for update;
  if v_old = p_status then
    raise exception 'the status is already %', p_status using errcode = 'invalid_parameter_value';
  end if;

  insert into core.devotee_association_status_history (devotee_id, previous_status, new_status, reason, admin_notes)
  values (p_devotee_id, v_old, p_status, btrim(p_reason), nullif(btrim(p_admin_notes), ''));
  insert into core.devotee_admin_profile (devotee_id, association_status, association_status_since)
  values (p_devotee_id, p_status, now())
  on conflict (devotee_id) do update
    set association_status = excluded.association_status,
        association_status_since = excluded.association_status_since;
end;
$$;

create or replace function public.admin_note_add(
  p_devotee_id uuid,
  p_note_type text,
  p_note text,
  p_visibility text default 'admin_and_editor'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform core.require_devotee_access(p_devotee_id, 'admin_note.write');
  if not core.can_read_admin_data(p_devotee_id, 'admin_note.read') then
    raise exception 'you may not write notes for this devotee' using errcode = 'insufficient_privilege';
  end if;
  if (select record_status from core.devotee where id = p_devotee_id) <> 'active' then
    raise exception 'restore the record first' using errcode = 'invalid_parameter_value';
  end if;
  if p_visibility = 'admin_only' and not core.has_global_scope() then
    raise exception 'only admins can write admin-only notes' using errcode = 'insufficient_privilege';
  end if;
  if p_visibility is null or p_visibility not in ('admin_only', 'admin_and_editor') then
    raise exception 'unknown visibility' using errcode = 'invalid_parameter_value';
  end if;
  if p_note_type is null or p_note_type not in ('general', 'status', 'family', 'verification') then
    raise exception 'unknown note type' using errcode = 'invalid_parameter_value';
  end if;
  if length(btrim(coalesce(p_note, ''))) = 0 then
    raise exception 'write the note first' using errcode = 'invalid_parameter_value';
  end if;
  insert into core.admin_note (devotee_id, note_type, note, visibility)
  values (p_devotee_id, p_note_type, btrim(p_note), p_visibility)
  returning id into v_id;
  return v_id;
end;
$$;

-- Take a note off the profile. The note stays in the table and the audit log.
create or replace function public.admin_note_remove(p_note_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  n core.admin_note;
begin
  select * into n from core.admin_note where id = p_note_id and removed_at is null for update;
  if n.id is null
     or not core.can_read_admin_data(n.devotee_id, 'admin_note.read')
     or (n.visibility = 'admin_only' and not core.has_global_scope()) then
    raise exception 'note not found' using errcode = 'no_data_found';
  end if;
  perform core.require_devotee_access(n.devotee_id, 'admin_note.write');
  if not core.has_global_scope() and n.created_by is distinct from auth.uid() then
    raise exception 'only the writer or an admin can remove this note' using errcode = 'insufficient_privilege';
  end if;
  if length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;
  update core.admin_note set removed_at = now(), removed_by = auth.uid(), remove_reason = btrim(p_reason)
  where id = p_note_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
revoke execute on function core.user_name(uuid)                    from public, anon, authenticated;
revoke execute on function core.require_not_own_record(uuid)       from public, anon, authenticated;
revoke execute on function public.devotee_life_status(uuid)                                    from public, anon;
revoke execute on function public.devotee_mark_deceased(uuid, date, boolean, text, text)       from public, anon;
revoke execute on function public.devotee_restore_alive(uuid, text)                            from public, anon;
revoke execute on function public.admin_set_user_active(uuid, boolean, text)                   from public, anon;
revoke execute on function public.devotee_admin_section(uuid)                                  from public, anon;
revoke execute on function public.devotee_set_association_status(uuid, text, text, text)       from public, anon;
revoke execute on function public.admin_note_add(uuid, text, text, text)                       from public, anon;
revoke execute on function public.admin_note_remove(uuid, text)                                from public, anon;
grant execute on function public.devotee_life_status(uuid)                                    to authenticated;
grant execute on function public.devotee_mark_deceased(uuid, date, boolean, text, text)       to authenticated;
grant execute on function public.devotee_restore_alive(uuid, text)                            to authenticated;
grant execute on function public.admin_set_user_active(uuid, boolean, text)                   to authenticated;
grant execute on function public.devotee_admin_section(uuid)                                  to authenticated;
grant execute on function public.devotee_set_association_status(uuid, text, text, text)       to authenticated;
grant execute on function public.admin_note_add(uuid, text, text, text)                       to authenticated;
grant execute on function public.admin_note_remove(uuid, text)                                to authenticated;
