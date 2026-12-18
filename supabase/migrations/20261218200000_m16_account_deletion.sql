-- =============================================================================
-- M16 · Account deletion requests and legal erasure (DEV-14, BR-40, BR-44..47)
--
-- Google Play requires apps with accounts to let people ask for deletion in
-- the app. Any signed-in user can ask; an Admin with devotee.erase decides:
--
--   erase         remove the personal details of the linked devotee record
--                 and remove the sign-in account
--   account_only  remove the sign-in account and keep the devotee record
--                 (a reason is required, for example the sansthan must keep it)
--   reject        keep both (a reason is required)
--
-- An Admin can also erase a devotee record directly from its profile, for a
-- request that came in by email or post.
--
-- What erasure keeps (BR-45): the record id and devotee code, gender, life
-- status, and family relationships and memberships (relationships are never
-- deleted, BR-36). Names become "Erased" / "Devotee". Everything else about
-- the person is deleted, and their entries in the audit log are reduced to a
-- tombstone: the row stays with its date, action and who did it, but its
-- details are cleared (BR-40).
--
-- Photo files and the Supabase Auth user cannot be removed from SQL. The
-- functions here return what is left to clean up; the admin-users server
-- function removes it with the service key and then marks it done.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Erased records
-- -----------------------------------------------------------------------------
alter table core.devotee drop constraint devotee_record_status_check;
alter table core.devotee
  add constraint devotee_record_status_check
    check (record_status in ('pending', 'active', 'rejected', 'archived', 'merged', 'erased')),
  add column erased_at timestamptz,
  add constraint devotee_erased_at_check check ((record_status = 'erased') = (erased_at is not null));

comment on column core.devotee.erased_at is
  'When the personal details were erased (BR-40). Erased records are hidden from every list.';


-- Erased records are gone for every devotee function: nobody may read or
-- edit them again (an edit could put personal details back).
create or replace function core.require_devotee_access(p_devotee_id uuid, p_permission text)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  perform core.require_permission(p_permission);
  select record_status into v_status from core.devotee where id = p_devotee_id;
  if v_status is null or v_status = 'erased' or not core.devotee_in_scope(p_devotee_id)
     or (v_status in ('archived', 'merged') and not core.has_permission('devotee.archive')) then
    raise exception 'devotee not found' using errcode = 'no_data_found';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Erasure may remove rows that are otherwise never deleted. The flag is set
-- only inside core.erase_devotee and core.remove_login, for the length of
-- their transaction (set_config(..., true)). Clients cannot set it: they have
-- no direct table access and set_config is not exposed by the API.
-- -----------------------------------------------------------------------------
create or replace function core.erasing()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(current_setting('lb.erasing', true), '') = 'on';
$$;

create or replace function core.tg_block_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if core.erasing() then
    return old;
  end if;
  raise exception '% rows are never deleted; deactivate or close them instead', tg_table_name
    using errcode = 'insufficient_privilege';
end;
$$;

-- The audit log stays append-only: no deletes ever, and the only update
-- allowed is clearing an entry's details during an erasure.
drop trigger audit_log_no_update on audit.audit_log;
create trigger audit_log_no_delete
  before delete or truncate on audit.audit_log
  for each statement execute function audit.tg_block_change();

create or replace function audit.tg_allow_redaction()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if core.erasing()
     and new.id = old.id
     and new.at = old.at
     and new.actor_id is not distinct from old.actor_id
     and new.action = old.action
     and new.table_name is not distinct from old.table_name
     and new.record_id is not distinct from old.record_id
     and new.devotee_id is not distinct from old.devotee_id
     and new.diff is null
     and new.context = '{"erased": true}'::jsonb then
    return new;
  end if;
  raise exception 'audit_log is append-only'
    using errcode = 'insufficient_privilege';
end;
$$;

create trigger audit_log_redact_only
  before update on audit.audit_log
  for each row execute function audit.tg_allow_redaction();

-- -----------------------------------------------------------------------------
-- Deletion requests
-- -----------------------------------------------------------------------------
create table core.deletion_request (
  id            uuid primary key default gen_random_uuid(),
  -- 'self': asked for in the app. 'admin': an Admin erased a record directly.
  source        text not null check (source in ('self', 'admin')),
  -- No foreign key: the sign-in account is removed when the request completes.
  user_id       uuid,
  devotee_id    uuid references core.devotee (id),
  -- The requester's own words. Cleared when the request is decided.
  reason        text check (reason is null or length(btrim(reason)) between 1 and 500),
  status        text not null default 'pending'
                  check (status in ('pending', 'withdrawn', 'rejected', 'completed')),
  outcome       text check (outcome in ('erased', 'account_only')),
  review_note   text check (review_note is null or length(btrim(review_note)) between 1 and 500),
  requested_at  timestamptz not null default clock_timestamp(),
  reviewed_by   uuid,
  reviewed_at   timestamptz,
  -- What the server function still has to remove:
  -- {"user_id": uuid or null, "photo_paths": [text]}. Null when nothing.
  cleanup       jsonb,
  cleaned_at    timestamptz,
  check (source = 'admin' or user_id is not null),
  check ((status = 'completed') = (outcome is not null)),
  check ((status in ('rejected', 'completed')) = (reviewed_at is not null)),
  check (status not in ('rejected', 'completed') or reason is null),
  check (cleaned_at is null or cleanup is not null)
);
create unique index deletion_request_one_pending on core.deletion_request (user_id)
  where status = 'pending';
create index deletion_request_queue on core.deletion_request (status, requested_at);

alter table core.deletion_request enable row level security;
revoke all on core.deletion_request from public, anon, authenticated;

-- Requests are logged with explicit audit entries that hold no personal text.

-- -----------------------------------------------------------------------------
-- Internal: clear audit details
-- -----------------------------------------------------------------------------
create or replace function core.redact_audit(p_devotee_id uuid, p_user_id uuid, p_request_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update audit.audit_log a
  set diff = null, context = '{"erased": true}'::jsonb
  where (a.diff is not null or a.context is distinct from '{"erased": true}'::jsonb)
    and (   (p_devotee_id is not null and a.devotee_id = p_devotee_id)
         or (p_devotee_id is not null and a.table_name = 'core.devotee' and a.record_id = p_devotee_id::text)
         or (p_user_id is not null and a.table_name = 'core.app_user' and a.record_id = p_user_id::text)
         or (p_user_id is not null and a.table_name in ('core.user_role', 'core.user_permission',
                                                        'core.user_geo_scope', 'core.saved_filter')
             and (a.diff -> 'old' ->> 'user_id' = p_user_id::text or a.diff -> 'new' ->> 'user_id' = p_user_id::text))
         or (a.table_name = 'core.change_request' and a.record_id = any (coalesce(p_request_ids, '{}')::text[])));
end;
$$;

-- -----------------------------------------------------------------------------
-- Internal: remove a sign-in account's data. Returns nothing; the caller
-- records the user id for the server function to delete from Supabase Auth.
-- -----------------------------------------------------------------------------
create or replace function core.remove_login(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_requests uuid[];
begin
  if not exists (select 1 from core.app_user where id = p_user_id) then
    return;
  end if;
  perform set_config('lb.erasing', 'on', true);

  select coalesce(array_agg(id), '{}') into v_requests
  from core.change_request where user_id = p_user_id;
  delete from core.change_request where user_id = p_user_id;
  delete from core.saved_filter where user_id = p_user_id;
  delete from core.user_geo_scope where user_id = p_user_id;
  delete from core.app_user where id = p_user_id;  -- roles and extra permissions cascade

  perform core.redact_audit(null, p_user_id, v_requests);
  perform set_config('lb.erasing', 'off', true);
end;
$$;

-- -----------------------------------------------------------------------------
-- Internal: erase a devotee's personal details. Returns the photo file paths
-- for the server function to remove from storage. The files are unreadable
-- from this moment, because storage access checks core.devotee_photo.
-- -----------------------------------------------------------------------------
create or replace function core.erase_devotee(p_devotee_id uuid)
returns text[]
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_paths    text[];
  v_requests uuid[];
begin
  perform set_config('lb.erasing', 'on', true);

  select coalesce(array_agg(p) filter (where p is not null), '{}') into v_paths
  from core.devotee_photo ph, lateral unnest(array[ph.storage_path, ph.thumb_path]) p
  where ph.devotee_id = p_devotee_id;

  select coalesce(array_agg(id), '{}') into v_requests
  from core.change_request where devotee_id = p_devotee_id;

  delete from core.devotee_photo where devotee_id = p_devotee_id;
  delete from core.devotee_contact where devotee_id = p_devotee_id;
  delete from core.devotee_address where devotee_id = p_devotee_id;
  delete from core.devotee_language where devotee_id = p_devotee_id;
  delete from core.devotee_vehicle where devotee_id = p_devotee_id;
  delete from core.devotee_branch_assignment where devotee_id = p_devotee_id;
  delete from core.devotee_life_status_history where devotee_id = p_devotee_id;
  delete from core.devotee_association_status_history where devotee_id = p_devotee_id;
  delete from core.devotee_admin_profile where devotee_id = p_devotee_id;
  delete from core.admin_note where devotee_id = p_devotee_id;
  delete from core.devotee_category_assignment where devotee_id = p_devotee_id;
  delete from core.devotee_sant where devotee_id = p_devotee_id;
  delete from core.devotee_seva where devotee_id = p_devotee_id;
  delete from core.change_request where devotee_id = p_devotee_id;
  update core.import_row
  set raw = '{}'::jsonb, normalized = null, match_mobile = null, match_name = null
  where devotee_id = p_devotee_id;

  update core.devotee
  set first_name = 'Erased', middle_name = null, surname = 'Devotee',
      first_name_gu = null, middle_name_gu = null, surname_gu = null,
      father_name = null, date_of_birth = null, dob_is_approximate = false,
      education = null, occupation = null, blood_group = null,
      joined_sansthan_on = null, joined_through_text = null, notes = null,
      archived_at = null, archive_reason = null,
      record_status = 'erased', erased_at = now()
  where id = p_devotee_id;

  perform core.redact_audit(p_devotee_id, null, v_requests);
  perform set_config('lb.erasing', 'off', true);
  return v_paths;
end;
$$;

revoke all on function core.erasing() from public;
revoke all on function core.redact_audit(uuid, uuid, uuid[]) from public;
revoke all on function core.remove_login(uuid) from public;
revoke all on function core.erase_devotee(uuid) from public;
grant execute on function core.erasing() to authenticated, service_role;

-- Carry out a decision. Returns the cleanup for the server function.
create or replace function core.carry_out_deletion(p_user_id uuid, p_devotee_id uuid, p_erase boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_paths text[] := '{}';
  v_user  uuid := p_user_id;
begin
  -- Erasing a record also removes the login linked to it.
  if p_erase and v_user is null and p_devotee_id is not null then
    select id into v_user from core.app_user where devotee_id = p_devotee_id;
  end if;
  if v_user is not null then
    perform core.remove_login(v_user);
  end if;
  if p_erase and p_devotee_id is not null then
    v_paths := core.erase_devotee(p_devotee_id);
  end if;
  if v_user is null and cardinality(v_paths) = 0 then
    return null;
  end if;
  return jsonb_build_object('user_id', v_user, 'photo_paths', to_jsonb(v_paths));
end;
$$;
revoke all on function core.carry_out_deletion(uuid, uuid, boolean) from public;

-- =============================================================================
-- Functions for the app
-- =============================================================================

-- Ask for my account to be deleted. Any signed-in user may ask.
create or replace function public.account_deletion_request(p_reason text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user    uuid := auth.uid();
  v_devotee uuid;
  v_reason  text := nullif(btrim(coalesce(p_reason, '')), '');
  v_id      uuid;
begin
  select devotee_id into v_devotee from core.app_user where id = v_user and is_active;
  if v_user is null or not found then
    raise exception 'sign in first' using errcode = 'insufficient_privilege';
  end if;
  if length(v_reason) > 500 then
    raise exception 'keep the reason under 500 characters' using errcode = 'invalid_parameter_value';
  end if;
  if exists (select 1 from core.deletion_request where user_id = v_user and status = 'pending') then
    raise exception 'you have already asked for your account to be deleted' using errcode = 'unique_violation';
  end if;
  insert into core.deletion_request (source, user_id, devotee_id, reason)
  values ('self', v_user, v_devotee, v_reason)
  returning id into v_id;
  perform audit.log('account_deletion.request', 'core.deletion_request', v_id::text, null, null,
                    jsonb_build_object('request_id', v_id));
  return v_id;
end;
$$;

create or replace function public.account_deletion_withdraw()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  update core.deletion_request set status = 'withdrawn', reason = null
  where user_id = auth.uid() and status = 'pending'
  returning id into v_id;
  if v_id is null then
    raise exception 'there is no deletion request to withdraw' using errcode = 'no_data_found';
  end if;
  perform audit.log('account_deletion.withdraw', 'core.deletion_request', v_id::text, null, null,
                    jsonb_build_object('request_id', v_id));
end;
$$;

-- My open request, or null.
create or replace function public.my_account_deletion()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('id', r.id, 'status', r.status, 'requested_at', r.requested_at)
  from core.deletion_request r
  where r.user_id = auth.uid() and r.status = 'pending';
$$;

-- The queue for Admins.
create or replace function public.account_deletion_list(p_status text default 'pending')
returns table (
  id              uuid,
  source          text,
  status          text,
  outcome         text,
  requested_at    timestamptz,
  reviewed_at     timestamptz,
  reviewed_by     text,
  display_name    text,
  devotee_id      uuid,
  devotee_code    text,
  devotee_name    text,
  has_login       boolean,
  is_mine         boolean,
  reason          text,
  review_note     text,
  cleanup_pending boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('devotee.erase');
  if p_status not in ('pending', 'done') then
    raise exception 'status must be pending or done' using errcode = 'invalid_parameter_value';
  end if;
  return query
  select r.id, r.source, r.status, r.outcome, r.requested_at, r.reviewed_at,
         core.user_name(r.reviewed_by),
         u.display_name,
         r.devotee_id, d.devotee_code,
         case when d.record_status = 'erased' then null
              else core.devotee_full_name(d.first_name, d.middle_name, d.surname) end,
         u.id is not null,
         r.user_id = auth.uid(),
         r.reason, r.review_note,
         r.cleanup is not null and r.cleaned_at is null
  from core.deletion_request r
  left join core.app_user u on u.id = r.user_id
  left join core.devotee d on d.id = r.devotee_id
  where (p_status = 'pending' and r.status = 'pending')
     or (p_status = 'done' and r.status <> 'pending')
  order by case when p_status = 'pending' then r.requested_at end asc,
           coalesce(r.reviewed_at, r.requested_at) desc
  limit 200;
end;
$$;

-- Decide a request. Returns the cleanup for the server function, or null.
create or replace function public.account_deletion_review(p_id uuid, p_action text, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req     core.deletion_request;
  v_note    text := nullif(btrim(coalesce(p_note, '')), '');
  v_cleanup jsonb;
begin
  perform core.require_permission('devotee.erase');
  if p_action not in ('erase', 'account_only', 'reject') then
    raise exception 'action must be erase, account_only or reject' using errcode = 'invalid_parameter_value';
  end if;
  if length(v_note) > 500 then
    raise exception 'keep the note under 500 characters' using errcode = 'invalid_parameter_value';
  end if;
  if p_action <> 'erase' and v_note is null then
    raise exception 'give a reason' using errcode = 'invalid_parameter_value';
  end if;

  select * into v_req from core.deletion_request where id = p_id for update;
  if not found or v_req.status <> 'pending' then
    raise exception 'request not found or already decided' using errcode = 'no_data_found';
  end if;
  if v_req.user_id = auth.uid() then
    raise exception 'another Admin must decide your own request' using errcode = 'insufficient_privilege';
  end if;

  if p_action = 'reject' then
    update core.deletion_request
    set status = 'rejected', reason = null, review_note = v_note,
        reviewed_by = auth.uid(), reviewed_at = now()
    where id = p_id;
  else
    v_cleanup := core.carry_out_deletion(v_req.user_id, v_req.devotee_id, p_action = 'erase');
    update core.deletion_request
    set status = 'completed', outcome = case p_action when 'erase' then 'erased' else 'account_only' end,
        reason = null, review_note = v_note,
        reviewed_by = auth.uid(), reviewed_at = now(), cleanup = v_cleanup
    where id = p_id;
  end if;

  perform audit.log('account_deletion.' || p_action, 'core.deletion_request', p_id::text, null, null,
                    jsonb_build_object('request_id', p_id, 'erased_devotee', case when p_action = 'erase' then v_req.devotee_id end));
  return case when v_cleanup is null then null
              else v_cleanup || jsonb_build_object('request_id', p_id) end;
end;
$$;

-- Erase a devotee record directly (a request that came by email or post).
create or replace function public.devotee_erase(p_devotee_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reason  text := nullif(btrim(coalesce(p_reason, '')), '');
  v_id      uuid;
  v_cleanup jsonb;
begin
  perform core.require_devotee_access(p_devotee_id, 'devotee.erase');
  if v_reason is null or length(v_reason) > 500 then
    raise exception 'give a reason of up to 500 characters, such as the request reference'
      using errcode = 'invalid_parameter_value';
  end if;
  if core.is_own_record(p_devotee_id) then
    raise exception 'another Admin must erase your own record' using errcode = 'insufficient_privilege';
  end if;
  perform 1 from core.devotee where id = p_devotee_id for update;

  v_cleanup := core.carry_out_deletion(null, p_devotee_id, true);

  -- An open request for this record or its login is answered by this erasure.
  update core.deletion_request
  set status = 'completed', outcome = 'erased', reason = null, review_note = v_reason,
      reviewed_by = auth.uid(), reviewed_at = now()
  where status = 'pending'
    and (devotee_id = p_devotee_id or user_id = (v_cleanup ->> 'user_id')::uuid);

  insert into core.deletion_request (source, user_id, devotee_id, status, outcome, review_note,
                                     reviewed_by, reviewed_at, cleanup)
  values ('admin', (v_cleanup ->> 'user_id')::uuid, p_devotee_id, 'completed', 'erased', v_reason,
          auth.uid(), now(), v_cleanup)
  returning id into v_id;

  perform audit.log('devotee.erase', 'core.devotee', p_devotee_id::text, null, null,
                    jsonb_build_object('request_id', v_id));
  return case when v_cleanup is null then null
              else v_cleanup || jsonb_build_object('request_id', v_id) end;
end;
$$;

-- What a completed request still has to remove (for a retry), or null.
create or replace function public.account_deletion_cleanup(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_cleanup jsonb;
begin
  perform core.require_permission('devotee.erase');
  select cleanup into v_cleanup from core.deletion_request
  where id = p_id and status = 'completed' and cleaned_at is null;
  return case when v_cleanup is null then null
              else v_cleanup || jsonb_build_object('request_id', p_id) end;
end;
$$;

create or replace function public.account_deletion_cleaned(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform core.require_permission('devotee.erase');
  update core.deletion_request set cleaned_at = now()
  where id = p_id and cleanup is not null and cleaned_at is null;
end;
$$;

-- Pending deletion requests join the other review counts.
create or replace function public.account_deletion_count()
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when core.has_permission('devotee.erase')
              then (select count(*)::int from core.deletion_request where status = 'pending')
              else 0 end;
$$;

revoke all on function public.account_deletion_request(text) from public, anon;
revoke all on function public.account_deletion_withdraw() from public, anon;
revoke all on function public.my_account_deletion() from public, anon;
revoke all on function public.account_deletion_list(text) from public, anon;
revoke all on function public.account_deletion_review(uuid, text, text) from public, anon;
revoke all on function public.devotee_erase(uuid, text) from public, anon;
revoke all on function public.account_deletion_cleanup(uuid) from public, anon;
revoke all on function public.account_deletion_cleaned(uuid) from public, anon;
revoke all on function public.account_deletion_count() from public, anon;
grant execute on function public.account_deletion_request(text) to authenticated;
grant execute on function public.account_deletion_withdraw() to authenticated;
grant execute on function public.my_account_deletion() to authenticated;
grant execute on function public.account_deletion_list(text) to authenticated;
grant execute on function public.account_deletion_review(uuid, text, text) to authenticated;
grant execute on function public.devotee_erase(uuid, text) to authenticated;
grant execute on function public.account_deletion_cleanup(uuid) to authenticated;
grant execute on function public.account_deletion_cleaned(uuid) to authenticated;
grant execute on function public.account_deletion_count() to authenticated;
