#!/bin/sh
# Builds or updates the Petlee database:
#   00_compat.sql  -> the Supabase pieces the migrations expect (safe to run again)
#   supabase/migrations/*.sql, in order, each once (remembered in meta.migrations)
#   01_api.sql     -> what our API adds (safe to run again)
# Connection: the usual PG* variables (PGHOST, PGPORT, PGUSER, PGDATABASE, PGPASSWORD), as the
# database owner. MIGRATIONS_DIR overrides where the migrations are. Stops at the first error;
# each migration runs in one transaction, so a failed one leaves nothing half-done.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
migrations="${MIGRATIONS_DIR:-$here/../../supabase/migrations}"
PSQL="${PSQL:-psql}"

q() { "$PSQL" -X -q -v ON_ERROR_STOP=1 "$@"; }

echo "== 00_compat.sql"
q -f "$here/00_compat.sql" >/dev/null
q -c "create schema if not exists meta; create table if not exists meta.migrations (name text primary key, applied_at timestamptz not null default now()); revoke all on schema meta from public;" >/dev/null

for f in "$migrations"/*.sql; do
  name="$(basename "$f")"
  done_already="$("$PSQL" -X -A -t -v ON_ERROR_STOP=1 -c "select 1 from meta.migrations where name = '$name'")"
  [ -n "$done_already" ] && continue
  echo "== $name"
  # the file and its record in one transaction
  { cat "$f"; printf '\ninsert into meta.migrations (name) values (%s);\n' "'$name'"; } | q --single-transaction -f - >/dev/null
done

echo "== 01_api.sql"
q -f "$here/01_api.sql" >/dev/null
echo "database ready"
