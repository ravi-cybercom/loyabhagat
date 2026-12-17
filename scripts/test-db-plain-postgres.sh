#!/usr/bin/env bash
# Runs the migrations and pgTAP tests on a plain PostgreSQL server (no Docker,
# no Supabase CLI), using a small stand-in for Supabase's auth schema.
# CI uses the real Supabase stack instead (`supabase test db`).
#
# Needs: psql, pg_prove, and the postgis + pgtap extensions on the server.
# Usage: PGHOST=... PGPORT=... PGUSER=postgres scripts/test-db-plain-postgres.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
db="loyabhagat_test_$$"

createdb "$db"
trap 'dropdb --if-exists "$db"' EXIT

psql -q -v ON_ERROR_STOP=1 -d "$db" -f "$root/supabase/tests/local_shim/00_supabase_shim.sql"
for f in "$root"/supabase/migrations/*.sql; do
  echo "migrate: $(basename "$f")"
  psql -q -v ON_ERROR_STOP=1 -d "$db" -f "$f"
done
pg_prove -d "$db" "$root"/supabase/tests/database/*.test.sql
