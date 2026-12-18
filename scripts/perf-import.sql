-- Speed check for the spreadsheet import (roadmap M14: a 20,000-row file
-- imports without running out of memory). Seeds 50,000 devotees, then runs
-- a 20,000-row import the way the app does: rows sent 1,000 at a time,
-- checked 1,000 at a time, saved 200 at a time. Prints the slowest call of
-- each kind; each must stay well under the 8-second request limit.
--   psql -d <scratch db> -f scripts/perf-import.sql
-- It changes the database it runs on, so never point it at real data.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
\ir perf-seed.sql
analyze;

create temp table perf (step text, calls int, slowest_ms numeric, total_ms numeric);

do $$
declare
  admin uuid := '00000000-0000-0000-0000-00000000f001';
  job uuid;
  t0 timestamptz;
  ms numeric;
  slow numeric;
  total numeric;
  calls int;
  r jsonb;
  b int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', admin, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  job := public.import_job_create(jsonb_build_object(
    'file_name', 'perf.csv', 'file_type', 'csv', 'total_rows', 20000,
    'headers', jsonb_build_array('First', 'Surname', 'Father', 'Gender', 'DOB', 'Mobile', 'Branch',
                                 'State', 'District', 'Address', 'Owned')));
  perform public.import_job_set_mapping(job, jsonb_build_object(
    'first_name', 'First', 'surname', 'Surname', 'father_name', 'Father', 'gender', 'Gender',
    'date_of_birth', 'DOB', 'mobile', 'Mobile', 'branch', 'Branch', 'home_state', 'State',
    'home_district', 'District', 'home_address', 'Address', 'home_ownership', 'Owned'));

  -- Send: 20 batches of 1,000. Every 50th row reuses a seeded mobile
  -- (a duplicate), every 40th has a bad gender (invalid).
  slow := 0; total := 0; calls := 0;
  for b in 0 .. 19 loop
    t0 := clock_timestamp();
    perform public.import_stage_batch(job, (
      select jsonb_agg(jsonb_build_object('row_number', i, 'values', jsonb_build_object(
        'First', 'Imp' || i, 'Surname', 'Test' || (i % 300), 'Father', 'Dad' || (i % 900),
        'Gender', case when i % 40 = 0 then 'X' when i % 2 = 0 then 'M' else 'F' end,
        'DOB', to_char(date '1950-01-01' + (i * 7 % 20000), 'DD-MM-YYYY'),
        'Mobile', case when i % 50 = 0 then '98' || lpad(i::text, 8, '0')
                       else '97' || lpad(i::text, 8, '0') end,
        'Branch', 'PB1', 'State', 'Gujarat', 'District', 'Ahmedabad',
        'Address', 'House ' || i, 'Owned', 'owned')))
      from generate_series(b * 1000 + 1, b * 1000 + 1000) i));
    ms := extract(epoch from clock_timestamp() - t0) * 1000;
    slow := greatest(slow, ms); total := total + ms; calls := calls + 1;
  end loop;
  insert into perf values ('send rows (1,000 a call)', calls, round(slow), round(total));

  slow := 0; total := 0; calls := 0;
  loop
    t0 := clock_timestamp();
    r := public.import_validate(job, 1000);
    ms := extract(epoch from clock_timestamp() - t0) * 1000;
    slow := greatest(slow, ms); total := total + ms; calls := calls + 1;
    exit when (r ->> 'unchecked')::int = 0;
  end loop;
  insert into perf values ('check rows (1,000 a call)', calls, round(slow), round(total));
  raise warning 'after checks: %', r;

  slow := 0; total := 0; calls := 0;
  loop
    t0 := clock_timestamp();
    r := public.import_commit_batch(job, 200);
    ms := extract(epoch from clock_timestamp() - t0) * 1000;
    slow := greatest(slow, ms); total := total + ms; calls := calls + 1;
    exit when (r ->> 'remaining')::int = 0;
  end loop;
  insert into perf values ('save rows (200 a call)', calls, round(slow), round(total));
  raise warning 'after save: %', r -> 'counts';

  t0 := clock_timestamp();
  r := public.import_failed_rows(job);
  insert into perf values ('failed-rows file (' || jsonb_array_length(r -> 'rows') || ' rows)', 1,
    round(extract(epoch from clock_timestamp() - t0) * 1000), null);
  t0 := clock_timestamp();
  r := public.import_rows(job, 'duplicate', 0, 50);
  insert into perf values ('preview page of 50', 1,
    round(extract(epoch from clock_timestamp() - t0) * 1000), null);
end $$;

select step, calls, slowest_ms, total_ms,
       case when slowest_ms < 3000 then 'PASS' else 'SLOW' end as result
from perf;
