#!/usr/bin/env bash
# Speed check for a 20,000-row import with 50,000 seeded devotees, on a scratch
# database that is created and dropped here (plain PostgreSQL, same shim as
# test-db-plain-postgres.sh). Prints the slowest call of each kind.
# Usage: PGHOST=... PGPORT=... PGUSER=postgres scripts/perf-import.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
db="loyabhagat_perfimport_$$"
createdb "$db"
trap 'dropdb --if-exists "$db"' EXIT
psql -q -v ON_ERROR_STOP=1 -d "$db" -f "$root/scripts/plain-postgres-supabase-shim.sql"
for f in "$root"/supabase/migrations/*.sql; do
  psql -q -v ON_ERROR_STOP=1 -d "$db" -f "$f" 2>&1 | grep -v NOTICE || true
done
psql -v ON_ERROR_STOP=1 -d "$db" -f "$root/scripts/perf-import.sql"
