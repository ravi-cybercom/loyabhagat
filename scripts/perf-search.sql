-- Speed check for public.devotee_find with 50,000 devotees (roadmap M10:
-- under 500 ms a page). Run on a scratch database that has the migrations:
--   psql -d <scratch db> -f scripts/perf-search.sql
-- It seeds data, times common searches as an admin and as an editor, and
-- prints one line per search. It changes the database it runs on, so never
-- point it at real data.
\set ON_ERROR_STOP 1
set client_min_messages = warning;

\ir perf-seed.sql

create temp table perf (who text, what text, filters jsonb, ms numeric, total int, rows int);
create or replace function pg_temp.time_it(p_who uuid, p_label text, p_what text, p_filters jsonb, p_after jsonb default null)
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
    r := public.devotee_find(p_filters, p_after, 50);
    best := least(coalesce(best, 1e9), extract(epoch from clock_timestamp() - t0) * 1000);
  end loop;
  insert into perf values (p_label, p_what, p_filters, round(best, 1),
                           (r ->> 'total')::int, jsonb_array_length(r -> 'rows'));
end $$;

do $$
declare
  admin uuid := '00000000-0000-0000-0000-00000000f001';
  editor uuid := '00000000-0000-0000-0000-00000000f002';
  next jsonb;
begin
  perform pg_temp.time_it(admin, 'admin', 'first page, no filters', '{}');
  perform set_config('request.jwt.claims', json_build_object('sub', admin, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  next := public.devotee_find('{}', null, 50) -> 'next';
  perform pg_temp.time_it(admin, 'admin', 'second page, no filters', '{}', next);
  perform pg_temp.time_it(admin, 'admin', 'name: patel', '{"q": "patel"}');
  perform pg_temp.time_it(admin, 'admin', 'name: kokila shah', '{"q": "kokila shah"}');
  perform pg_temp.time_it(admin, 'admin', 'phone: 98000123', '{"q": "98000123"}');
  perform pg_temp.time_it(admin, 'admin', 'women aged 30 to 40', '{"gender": "female", "age_min": 30, "age_max": 40}');
  perform pg_temp.time_it(admin, 'admin', 'deceased', '{"life": "deceased"}');
  perform pg_temp.time_it(admin, 'admin', 'place: a district',
    jsonb_build_object('geo_unit_id', (select geo_unit_id from core.branch_coverage limit 1)));
  perform pg_temp.time_it(editor, 'editor', 'first page, two branches', '{}');
  perform pg_temp.time_it(editor, 'editor', 'name: shah', '{"q": "shah"}');
  perform pg_temp.time_it(editor, 'editor', 'men, language gu', '{"gender": "male", "languages": ["gu"]}');
end $$;

select who, what, ms as best_ms, total, rows from perf order by who, what;
select case when max(ms) < 500 then 'PASS' else 'FAIL' end as under_500_ms,
       max(ms) as slowest_ms,
       (select count(*) from core.devotee) as devotees
from perf;
