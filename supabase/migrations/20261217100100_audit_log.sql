-- =============================================================================
-- M1 · Audit log (append-only)
-- See docs/02-database-design.md section 3.12.
-- =============================================================================

create table audit.audit_log (
  id          bigint generated always as identity primary key,
  at          timestamptz not null default now(),
  actor_id    uuid default auth.uid(),
  action      text not null,
  table_name  text,
  record_id   text,
  devotee_id  uuid,
  diff        jsonb,
  context     jsonb
);

create index audit_log_at_idx       on audit.audit_log (at desc);
create index audit_log_actor_idx    on audit.audit_log (actor_id, at desc);
create index audit_log_record_idx   on audit.audit_log (table_name, record_id);
create index audit_log_devotee_idx  on audit.audit_log (devotee_id, at desc) where devotee_id is not null;

alter table audit.audit_log enable row level security;
revoke all on audit.audit_log from public, anon, authenticated;

-- Nobody may change or remove audit rows, not even the table owner during a
-- normal request. (A superuser can still disable the trigger for a documented
-- legal erasure, see BR-40.)
create or replace function audit.tg_block_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_log is append-only'
    using errcode = 'insufficient_privilege';
end;
$$;

create trigger audit_log_no_update
  before update or delete or truncate on audit.audit_log
  for each statement execute function audit.tg_block_change();

-- -----------------------------------------------------------------------------
-- audit.log(): explicit entries written by business functions.
-- -----------------------------------------------------------------------------
create or replace function audit.log(
  p_action     text,
  p_table_name text default null,
  p_record_id  text default null,
  p_devotee_id uuid default null,
  p_diff       jsonb default null,
  p_context    jsonb default null
)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into audit.audit_log (action, table_name, record_id, devotee_id, diff, context)
  values (p_action, p_table_name, p_record_id, p_devotee_id, p_diff, p_context);
$$;

-- -----------------------------------------------------------------------------
-- audit.tg_log_change(): generic row trigger for business tables.
-- INSERT logs the new row, UPDATE only the changed columns (old and new),
-- DELETE the old row. Columns listed in TG_ARGV are never logged.
-- -----------------------------------------------------------------------------
create or replace function audit.tg_log_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old     jsonb;
  v_new     jsonb;
  v_diff    jsonb := '{}'::jsonb;
  v_key     text;
  v_skip    text[] := coalesce(tg_argv::text[], '{}') || array['updated_at', 'updated_by'];
  v_id      text;
  v_devotee uuid;
begin
  if tg_op in ('UPDATE', 'DELETE') then v_old := to_jsonb(old) - v_skip; end if;
  if tg_op in ('INSERT', 'UPDATE') then v_new := to_jsonb(new) - v_skip; end if;

  if tg_op = 'UPDATE' then
    for v_key in select jsonb_object_keys(v_new) loop
      if v_new -> v_key is distinct from v_old -> v_key then
        v_diff := v_diff || jsonb_build_object(v_key, jsonb_build_object('old', v_old -> v_key, 'new', v_new -> v_key));
      end if;
    end loop;
    if v_diff = '{}'::jsonb then
      return new;  -- nothing meaningful changed
    end if;
  elsif tg_op = 'INSERT' then
    v_diff := jsonb_build_object('new', v_new);
  else
    v_diff := jsonb_build_object('old', v_old);
  end if;

  v_id := coalesce(v_new ->> 'id', v_old ->> 'id');
  v_devotee := nullif(coalesce(v_new ->> 'devotee_id', v_old ->> 'devotee_id'), '')::uuid;

  insert into audit.audit_log (action, table_name, record_id, devotee_id, diff)
  values (lower(tg_op), tg_table_schema || '.' || tg_table_name, v_id, v_devotee, v_diff);

  return coalesce(new, old);
end;
$$;
