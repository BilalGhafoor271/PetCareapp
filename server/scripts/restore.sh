#!/bin/sh
# Restores a backup made by backup.sh, REPLACING the current database and files.
#   sh scripts/restore.sh backups/petlee-<stamp>.dump backups/storage-<stamp>.tar.gz
set -eu
cd "$(dirname "$0")/.."
dump="${1:?usage: sh scripts/restore.sh backups/petlee-<stamp>.dump backups/storage-<stamp>.tar.gz}"
files="${2:?give the storage archive too}"
printf 'This REPLACES the Petlee database and files with %s. Type yes to go on: ' "$dump"
read -r answer
[ "$answer" = yes ] || { echo "Stopped."; exit 1; }
docker compose stop api
docker compose exec -T db pg_restore -U postgres -d petlee --clean --if-exists --no-owner < "$dump"
rm -rf data/storage.old && mv data/storage data/storage.old && mkdir -p data && tar -C data -xzf "$files" && chown -R 1000:1000 data/storage
docker compose up -d api
echo "Restored. The previous files are in data/storage.old until you remove them."
