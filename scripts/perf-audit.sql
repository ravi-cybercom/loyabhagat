-- Speed check for public.audit_list and public.devotee_history with 50,000
-- devotees and about a million activity rows (roadmap M15: the activity log
-- and a devotee's history open in under a second). Run on a scratch database
-- that has the migrations:
--   psql -d <scratch db> -f scripts/perf-audit.sql
-- It changes the database it runs on, so never point it at real data.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
\ir perf-seed.sql

-- A few more people who make changes: one busy, one rare.
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f003', 'perf-busy@test.local', '{}'),
  ('00000000-0000-0000-0000-00000000f004', 'perf-rare@test.local', '{}')
on conflict do nothing;

-- A million activity rows spread over two years, written straight into the
-- log (the append-only guard only blocks changes, not inserts).
create temp table seed_devotees as
  select id, row_number() over (order by id) n from core.devotee;
create index on seed_devotees (n);
insert into audit.audit_log (at, actor_id, action, table_name, record_id, devotee_id, diff)
select now() - (g % 730) * interval '1 day' - (g % 86400) * interval '1 second',
  case when g % 1000 = 0 then '00000000-0000-0000-0000-00000000f004'::uuid
       when g % 3 = 0 then '00000000-0000-0000-0000-00000000f003'::uuid
       when g % 3 = 1 then '00000000-0000-0000-0000-00000000f001'::uuid
       else '00000000-0000-0000-0000-00000000f002'::uuid end,
  (array['update', 'update', 'update', 'insert', 'delete'])[1 + g % 5],
  (array['core.devotee', 'core.devotee_contact', 'core.devotee_address',
         'core.admin_note', 'core.devotee_category_assignment'])[1 + (g / 5) % 5],
  gen_random_uuid()::text,
  d.id,
  jsonb_build_object('first_name', jsonb_build_object('old', 'A' || g, 'new', 'B' || g))
from generate_series(1, 1000000) g
join seed_devotees d on d.n = 1 + (g::bigint * 7919) % 50000;
analyze;

create temp table perf (who text, what text, ms numeric, rows int);
create or replace function pg_temp.time_it(p_who uuid, p_label text, p_what text,
  p_fn text, p_arg jsonb default '{}')
returns void language plpgsql as $$
declare
  t0 timestamptz;
  r jsonb;
  best numeric := null;
  i int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_who, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  for i in 1..3 loop
    t0 := clock_timestamp();
    if p_fn = 'log' then
      r := public.audit_list(p_arg);
    else
      r := public.devotee_history((p_arg ->> 'devotee')::uuid,
                                  nullif(p_arg ->> 'before', '')::bigint);
    end if;
    best := least(coalesce(best, 1e9), extract(epoch from clock_timestamp() - t0) * 1000);
  end loop;
  insert into perf values (p_label, p_fn || ': ' || p_what, round(best, 1),
                           jsonb_array_length(r -> 'entries'));
end $$;

do $$
declare
  admin uuid := '00000000-0000-0000-0000-00000000f001';
  dev uuid := (select id from seed_devotees where n = 1234);
  later bigint;
begin
  perform pg_temp.time_it(admin, 'admin', 'newest page', 'log');
  later := (select max(id) - 500000 from audit.audit_log);
  perform pg_temp.time_it(admin, 'admin', 'page half way back', 'log',
    jsonb_build_object('before_id', later));
  perform pg_temp.time_it(admin, 'admin', 'one devotee', 'log',
    jsonb_build_object('devotee_id', dev));
  perform pg_temp.time_it(admin, 'admin', 'busy person', 'log',
    '{"actor_id": "00000000-0000-0000-0000-00000000f003"}');
  perform pg_temp.time_it(admin, 'admin', 'rare person', 'log',
    '{"actor_id": "00000000-0000-0000-0000-00000000f004"}');
  perform pg_temp.time_it(admin, 'admin', 'one day', 'log',
    jsonb_build_object('from', current_date - 400, 'to', current_date - 400));
  perform pg_temp.time_it(admin, 'admin', 'deletes only', 'log', '{"action": "delete"}');
  perform pg_temp.time_it(admin, 'admin', 'notes table', 'log', '{"table_name": "core.admin_note"}');
  perform pg_temp.time_it(admin, 'admin', 'one devotee', 'history',
    jsonb_build_object('devotee', dev));
end $$;

select who, what, ms as best_ms, rows from perf order by who, what;
select case when max(ms) < 1000 then 'PASS' else 'FAIL' end as under_1_second,
       max(ms) as slowest_ms,
       (select count(*) from audit.audit_log) as activity_rows
from perf;
