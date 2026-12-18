#!/usr/bin/env bash
# Backup and restore drill (roadmap M15). On scratch databases that are made
# and dropped here (plain PostgreSQL with the same shim as the test runner):
#   1. builds a database from the migrations with 50,000 seeded devotees,
#   2. backs it up with pg_dump (custom format, as for a manual backup),
#   3. restores the backup into a new, empty database,
#   4. checks the copy: same rows in every table (count and checksum), Row
#      Level Security and grants intact, the activity log still append-only,
#      and the app's functions answering as an admin.
# Never point it at real data. Usage:
#   PGHOST=... PGPORT=... PGUSER=postgres scripts/backup-restore-drill.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="loyabhagat_drill_src_$$"
dst="loyabhagat_drill_dst_$$"
dump="$(mktemp -d)/drill.dump"
cleanup() {
  dropdb --if-exists "$src"
  dropdb --if-exists "$dst"
  rm -rf "$(dirname "$dump")"
}
trap cleanup EXIT

echo "== 1. Build a database with seeded data"
createdb "$src"
psql -q -v ON_ERROR_STOP=1 -d "$src" -f "$root/scripts/plain-postgres-supabase-shim.sql"
for f in "$root"/supabase/migrations/*.sql; do
  psql -q -v ON_ERROR_STOP=1 -d "$src" -f "$f" 2>&1 | grep -v NOTICE || true
done
(cd "$root/scripts" && psql -q -v ON_ERROR_STOP=1 -d "$src" -f perf-seed.sql >/dev/null)

echo "== 2. Back up"
start=$(date +%s)
pg_dump -Fc -d "$src" -f "$dump"
echo "backup: $(du -h "$dump" | cut -f1) in $(( $(date +%s) - start )) s"

echo "== 3. Restore into an empty database"
start=$(date +%s)
createdb "$dst"
pg_restore --exit-on-error -d "$dst" "$dump"
echo "restore: $(( $(date +%s) - start )) s"

echo "== 4. Check the copy"
# One line per table: schema.table, row count, checksum of all rows in a
# fixed order. Tables in the app's schemas and auth.users.
fingerprint() {
  psql -X -At -v ON_ERROR_STOP=1 -d "$1" <<'SQL'
do $$
declare
  t record;
  n bigint;
  h text;
begin
  create temp table fp (t text, n bigint, h text);
  for t in
    select c.oid::regclass::text as name
    from pg_class c join pg_namespace s on s.oid = c.relnamespace
    where c.relkind in ('r', 'p')
      and (s.nspname in ('core', 'audit', 'public') or c.oid = 'auth.users'::regclass)
    order by 1
  loop
    execute format(
      'select count(*), coalesce(md5(string_agg(r::text, %L order by r::text)), %L) from %s r',
      E'\n', '-', t.name)
    into n, h;
    insert into fp values (t.name, n, h);
  end loop;
end $$;
select t || ' ' || n || ' ' || h from fp order by t;
-- Security settings that must survive a restore.
select 'rls ' || c.oid::regclass || ' ' || c.relrowsecurity
from pg_class c join pg_namespace s on s.oid = c.relnamespace
where s.nspname in ('core', 'audit') and c.relkind = 'r' order by 1;
select 'acl ' || p.oid::regprocedure || ' ' || coalesce(p.proacl::text, '-')
from pg_proc p join pg_namespace s on s.oid = p.pronamespace
where s.nspname in ('public', 'core', 'audit') order by 1;
select 'trigger ' || tgrelid::regclass || ' ' || tgname
from pg_trigger where not tgisinternal order by 1;
SQL
}
fingerprint "$src" > "$(dirname "$dump")/src.txt"
fingerprint "$dst" > "$(dirname "$dump")/dst.txt"
tables=$(grep -cv '^\(rls\|acl\|trigger\) ' "$(dirname "$dump")/src.txt")
rows=$(grep -v '^\(rls\|acl\|trigger\) ' "$(dirname "$dump")/src.txt" | awk '{s += $2} END {print s}')
if ! diff -q "$(dirname "$dump")/src.txt" "$(dirname "$dump")/dst.txt" >/dev/null; then
  diff "$(dirname "$dump")/src.txt" "$(dirname "$dump")/dst.txt" | head -20
  echo "FAIL: the restored copy differs from the original"
  exit 1
fi
echo "same data in $tables tables ($rows rows), same security settings and triggers"

# The restored copy still behaves: the log refuses changes and an admin's
# requests answer.
psql -X -q -At -v ON_ERROR_STOP=1 -d "$dst" <<'SQL'
do $$
begin
  begin
    delete from audit.audit_log where id = (select min(id) from audit.audit_log);
    raise exception 'the activity log accepted a delete';
  exception when others then
    if sqlerrm not like '%append-only%' then raise; end if;
  end;
end $$;
do $$ begin
  perform set_config('request.jwt.claims',
    '{"sub": "00000000-0000-0000-0000-00000000f001", "role": "authenticated", "aal": "aal2"}', false);
end $$;
select 'devotees counted by the dashboard: ' || (public.dashboard_stats('{}') ->> 'total');
select 'activity log answers: ' || jsonb_array_length(public.audit_list('{}') -> 'entries') || ' entries';
select 'consent in force: ' || (public.app_settings() -> 'consent' ->> 'version');
SQL
echo "PASS: backup restored and checked"
