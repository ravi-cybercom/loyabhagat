-- Speed check for public.map_points with 50,000 devotees (roadmap M12:
-- smooth with 5,000 markers). Run on a scratch database that has the
-- migrations:  psql -d <scratch db> -f scripts/perf-map.sql
-- It changes the database it runs on, so never point it at real data.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
\ir perf-seed.sql

-- Every home gets a point spread over Gujarat (deterministic).
update core.devotee_address
set location = extensions.st_setsrid(extensions.st_makepoint(
      68.5 + ((hashtext(id::text) & 65535) / 65535.0) * 6.0,
      20.0 + (((hashtext(id::text) >> 16) & 65535) / 65535.0) * 4.5), 4326)::extensions.geography,
    location_source = 'imported'
where location is null;
insert into core.user_permission (user_id, permission_code) values
  ('00000000-0000-0000-0000-00000000f002', 'map.view'),
  ('00000000-0000-0000-0000-00000000f002', 'location.view_coordinates')
on conflict do nothing;
analyze;

create temp table perf (who text, what text, ms numeric, mode text, total int, sent int);
create or replace function pg_temp.time_it(p_who uuid, p_label text, p_what text,
  w float8, s float8, e float8, n float8, p_filters jsonb default '{}')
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
    r := public.map_points(w, s, e, n, p_filters, 5000);
    best := least(coalesce(best, 1e9), extract(epoch from clock_timestamp() - t0) * 1000);
  end loop;
  insert into perf values (p_label, p_what, round(best, 1), r ->> 'mode', (r ->> 'total')::int,
                           jsonb_array_length(r -> 'points') + jsonb_array_length(r -> 'clusters'));
end $$;

do $$
declare
  admin uuid := '00000000-0000-0000-0000-00000000f001';
  editor uuid := '00000000-0000-0000-0000-00000000f002';
begin
  perform pg_temp.time_it(admin, 'admin', 'all of India', 60, 5, 100, 38);
  perform pg_temp.time_it(admin, 'admin', 'all of Gujarat', 68, 20, 75, 25);
  perform pg_temp.time_it(admin, 'admin', 'half of Gujarat', 68, 20, 71.5, 25);
  perform pg_temp.time_it(admin, 'admin', 'a city-sized area', 72.4, 22.9, 72.8, 23.2);
  perform pg_temp.time_it(admin, 'admin', 'Gujarat, women', 68, 20, 75, 25, '{"gender": "female"}');
  perform pg_temp.time_it(admin, 'admin', 'Gujarat, name patel', 68, 20, 75, 25, '{"q": "patel"}');
  perform pg_temp.time_it(editor, 'editor', 'all of Gujarat, two branches', 68, 20, 75, 25);
end $$;

select who, what, ms as best_ms, mode, total, sent from perf order by who, what;
select case when max(ms) < 1000 then 'PASS' else 'FAIL' end as under_1_second,
       max(ms) as slowest_ms,
       (select count(*) from core.devotee) as devotees
from perf;
