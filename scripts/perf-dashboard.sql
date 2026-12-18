-- Speed check for public.dashboard_stats and public.devotee_find with 50,000
-- devotees (roadmap M13: the dashboard opens in under a second). Run on a
-- scratch database that has the migrations:
--   psql -d <scratch db> -f scripts/perf-dashboard.sql
-- It changes the database it runs on, so never point it at real data.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
\ir perf-seed.sql
analyze;

create temp table perf (who text, what text, ms numeric, total int);
create or replace function pg_temp.time_it(p_who uuid, p_label text, p_what text,
  p_fn text, p_filters jsonb default '{}')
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
    if p_fn = 'dashboard' then
      r := public.dashboard_stats(p_filters);
    else
      r := public.devotee_find(p_filters);
    end if;
    best := least(coalesce(best, 1e9), extract(epoch from clock_timestamp() - t0) * 1000);
  end loop;
  insert into perf values (p_label, p_fn || ': ' || p_what, round(best, 1), (r ->> 'total')::int);
end $$;

do $$
declare
  admin uuid := '00000000-0000-0000-0000-00000000f001';
  editor uuid := '00000000-0000-0000-0000-00000000f002';
begin
  perform pg_temp.time_it(admin, 'admin', 'everyone', 'dashboard');
  perform pg_temp.time_it(admin, 'admin', 'women', 'dashboard', '{"gender": "female"}');
  perform pg_temp.time_it(admin, 'admin', 'name patel', 'dashboard', '{"q": "patel"}');
  perform pg_temp.time_it(admin, 'admin', 'living and dead', 'dashboard', '{"life": "any"}');
  perform pg_temp.time_it(admin, 'admin', 'outside home city', 'dashboard', '{"outside_home_city": true}');
  perform pg_temp.time_it(admin, 'admin', 'rented homes', 'dashboard', '{"ownership": ["rented"]}');
  perform pg_temp.time_it(editor, 'editor', 'two branches', 'dashboard');
  perform pg_temp.time_it(admin, 'admin', 'everyone, first page', 'list');
  perform pg_temp.time_it(admin, 'admin', 'name patel, first page', 'list', '{"q": "patel"}');
  perform pg_temp.time_it(editor, 'editor', 'two branches, first page', 'list');
end $$;

select who, what, ms as best_ms, total from perf order by who, what;
select case when max(ms) < 1000 then 'PASS' else 'FAIL' end as under_1_second,
       max(ms) as slowest_ms,
       (select count(*) from core.devotee) as devotees
from perf;
