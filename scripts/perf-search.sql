-- Speed check for public.devotee_find with 50,000 devotees (roadmap M10:
-- under 500 ms a page). Run on a scratch database that has the migrations:
--   psql -d <scratch db> -f scripts/perf-search.sql
-- It seeds data, times common searches as an admin and as an editor, and
-- prints one line per search. It changes the database it runs on, so never
-- point it at real data.
\set ON_ERROR_STOP 1
set client_min_messages = warning;

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000f001', 'perf-admin@test.local', '{}'),
  ('00000000-0000-0000-0000-00000000f002', 'perf-editor@test.local', '{}')
on conflict do nothing;
insert into core.user_role (user_id, role_id)
select v.uid::uuid, r.id
from (values ('00000000-0000-0000-0000-00000000f001', 'admin'),
             ('00000000-0000-0000-0000-00000000f002', 'editor')) v(uid, code)
join core.role r on r.code = v.code
on conflict do nothing;

-- Twenty branches, each covering one seeded district.
insert into core.branch (code, name, sansthan_id)
select 'PB' || n, 'Perf branch ' || n, (select id from core.sansthan limit 1)
from generate_series(1, 20) n
on conflict do nothing;
insert into core.branch_coverage (branch_id, geo_unit_id, valid_from)
select b.id, g.id, date '2000-01-01'
from (select id, row_number() over (order by code) n from core.branch where code like 'PB%') b
join (select g.id, row_number() over (order by g.name) n
      from core.geo_unit g join core.geo_level l on l.id = g.level_id
      where l.code = 'district') g on g.n = b.n;
insert into core.user_geo_scope (user_id, branch_id)
select '00000000-0000-0000-0000-00000000f002', id from core.branch where code in ('PB1', 'PB2');

-- 50,000 devotees with a branch, a mobile, a home address and a language.
create temp table seed_names (i int, first text, surname text);
insert into seed_names
select n,
  (array['Ramesh','Kokila','Priya','Amit','Nita','Kiran','Suresh','Mehul','Hetal','Jignesh',
         'Bhavna','Dipak','Sonal','Vipul','Rekha','Paresh','Manisha','Hitesh','Asha','Chirag'])[1 + n % 20],
  (array['Patel','Shah','Desai','Mehta','Joshi','Trivedi','Pandya','Bhatt','Vyas','Parmar',
         'Chauhan','Solanki','Rathod','Thakkar','Modi','Gajjar','Panchal','Dave','Raval','Soni'])[1 + (n / 20) % 20]
         || case when n % 7 = 0 then '' else (n % 997)::text end
from generate_series(1, 50000) n;

insert into core.devotee (first_name, surname, gender, date_of_birth, life_status, father_name)
select first, surname, case when i % 2 = 0 then 'male' else 'female' end,
       date '1940-01-01' + (i * 13 % 25000), case when i % 50 = 0 then 'deceased' else 'alive' end,
       'Father ' || (i % 500)
from seed_names;

insert into core.devotee_branch_assignment (devotee_id, branch_id, valid_from)
select d.id, b.id, date '2010-01-01'
from (select id, row_number() over (order by id) n from core.devotee
      where not exists (select 1 from core.devotee_branch_assignment a where a.devotee_id = devotee.id)) d
join (select id, row_number() over (order by code) - 1 n from core.branch where code like 'PB%') b
  on b.n = d.n % 20;

insert into core.devotee_contact (devotee_id, contact_type, value, is_primary, is_whatsapp)
select d.id, 'mobile', '+9198' || lpad((row_number() over (order by d.id))::text, 8, '0'), true, true
from core.devotee d
where not exists (select 1 from core.devotee_contact c where c.devotee_id = d.id);

insert into core.devotee_address (devotee_id, address_type, house_ownership, geo_unit_id, full_address, valid_from)
select a.devotee_id, 'current_residential', 'owned', c.geo_unit_id, 'House ' || row_number() over (), date '2010-01-01'
from core.devotee_branch_assignment a
join core.branch_coverage c on c.branch_id = a.branch_id
where a.valid_to is null
  and not exists (select 1 from core.devotee_address x where x.devotee_id = a.devotee_id);

insert into core.devotee_language (devotee_id, language)
select id, 'gu' from core.devotee
on conflict do nothing;

analyze;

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
