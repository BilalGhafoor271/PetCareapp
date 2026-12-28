#!/bin/sh
# Runs inside the "migrate" container (see scripts/import.sh): loads an export made by
# scripts/export_supabase.py, REPLACING all accounts and app data, in one transaction
# (if anything fails, nothing changes). Triggers and checks between tables are paused while
# loading, as the copied data already passed them on Supabase.
set -eu
dir="$1"
[ -f "$dir/counts.json" ] || { echo "not an export folder: $dir"; exit 1; }

load() { # load <file> <target table> <select list>
  printf '\\set data `cat %s`\n' "$1"
  printf "insert into %s overriding system value select %s from json_populate_recordset(null::%s, :'data');\n" "$2" "$3" "$2"
}

{
  echo '\set ON_ERROR_STOP 1'
  echo 'begin;'
  echo 'set local session_replication_role = replica;'
  echo "do \$\$ declare t text; begin for t in select tablename from pg_tables where schemaname = 'public' loop execute format('truncate public.%I cascade', t); end loop; end \$\$;"
  echo 'delete from storage.objects; delete from auth.refresh_tokens; delete from auth.reset_tokens; delete from auth.attempts; delete from auth.users;'
  load "$dir/auth.users.json" auth.users "id, email, encrypted_password, email_confirmed_at, coalesce(raw_user_meta_data, '{}'), coalesce(raw_app_meta_data, '{}'), last_sign_in_at, banned_until, coalesce(created_at, now()), coalesce(updated_at, now())"
  for f in "$dir"/public.*.json; do
    t="$(basename "$f" .json)"; t="${t#public.}"
    case "$t" in *[!a-z0-9_]*) echo "bad table name $t" >&2; exit 1;; esac
    load "$f" "public.$t" '*'
  done
  load "$dir/storage.objects.json" storage.objects "id, bucket_id, name, owner, owner_id, metadata, coalesce(created_at, now()), coalesce(updated_at, now()), now()"
  # identity counters continue after the copied rows
  echo "do \$\$ declare r record; begin for r in select c.relname t, a.attname col from pg_attribute a join pg_class c on c.oid = a.attrelid where c.relnamespace = 'public'::regnamespace and a.attidentity <> '' loop execute format('select setval(pg_get_serial_sequence(%L, %L), greatest(coalesce((select max(%I) from public.%I), 0), 1))', 'public.' || r.t, r.col, r.col, r.t); end loop; end \$\$;"
  echo 'commit;'
  echo "\\echo 'rows after loading:'"
  echo "select 'auth.users' t, count(*) from auth.users union all select 'storage.objects', count(*) from storage.objects;"
  for f in "$dir"/public.*.json; do t="$(basename "$f" .json)"; echo "select '$t' t, count(*) from $t;"; done
} | psql -X -q -A -t -F ' '
