#!/bin/sh
# Puts avatar pictures on this server (the public `avatars` bucket), replacing
# `supabase storage cp`. Run from the server folder, after the migration that lists them:
#   docker compose run --rm migrate
#   sh scripts/add_avatars.sh ../supabase/avatars/husky-2.webp ../supabase/avatars/milo_rig4.webp
set -eu
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || { echo "usage: sh scripts/add_avatars.sh <file.webp>..."; exit 1; }
mkdir -p data/storage/avatars
for f in "$@"; do
  name="$(basename "$f")"
  case "$name" in *[!A-Za-z0-9._-]*|.*) echo "Skipped $name: use letters, digits, . _ - only."; continue;; esac
  case "$name" in *.webp) ;; *) echo "Skipped $name: avatars are .webp files."; continue;; esac
  size="$(wc -c < "$f" | tr -d ' ')"
  cp "$f" "data/storage/avatars/$name"
  chown 1000:1000 "data/storage/avatars/$name" 2>/dev/null || true
  docker compose exec -T db psql -XAtq -v ON_ERROR_STOP=1 -U postgres -d petlee \
    -v name="$name" -v size="$size" <<'SQL'
insert into storage.objects (bucket_id, name, metadata)
values ('avatars', :'name', jsonb_build_object('mimetype', 'image/webp', 'size', (:'size')::bigint))
on conflict (bucket_id, name) do update set metadata = excluded.metadata, updated_at = now();
SQL
  echo "Added $name"
done
