#!/bin/sh
# Loads an export (from export_supabase.py) into this server: database and files.
# REPLACES everything. Run from the server folder:  sh scripts/import.sh data/import/<export folder>
set -eu
cd "$(dirname "$0")/.."
dir="${1:?usage: sh scripts/import.sh data/import/<export folder>}"
full="$(cd "$dir" && pwd)"
case "$full" in "$(pwd)/data/import/"*) ;; *) echo "Put the export folder under data/import/ first."; exit 1;; esac
[ -f "$full/counts.json" ] || { echo "Not an export folder (no counts.json)."; exit 1; }
name="$(basename "$full")"
printf 'This REPLACES all Petlee accounts, data and files on this server with %s.\nType yes to go on: ' "$name"
read -r answer
[ "$answer" = yes ] || { echo "Stopped."; exit 1; }

docker compose stop api
docker compose run --rm -T --entrypoint sh migrate /db/import.sh "/import/$name"
mkdir -p data/storage
rsync -a --delete "$full/storage/" data/storage/ 2>/dev/null || { rm -rf data/storage && cp -a "$full/storage" data/storage; }
chown -R 1000:1000 data/storage
docker compose up -d api
echo "Compare the counts above with $dir/counts.json"
