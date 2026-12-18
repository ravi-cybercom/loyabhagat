-- Seeds 50,000 devotees for the speed checks (perf-search.sql, perf-map.sql):
-- twenty branches, each covering one district, with a mobile, a home address
-- and a language for every devotee. Scratch databases only.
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
