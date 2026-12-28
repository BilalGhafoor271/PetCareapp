#!/bin/sh
# Nightly backup: the database (pg_dump) and the stored files, kept 14 days in backups/.
# Run from cron as root, e.g.:  15 3 * * *  cd /opt/petlee/app/server && sh scripts/backup.sh >> backups/backup.log 2>&1
# Set BACKUP_COPY_TO (rsync target, e.g. user@other-host:/backups/petlee) in .env for an off-server copy.
set -eu
cd "$(dirname "$0")/.."
umask 077
mkdir -p backups
stamp="$(date -u +%Y%m%d-%H%M%S)"
docker compose exec -T db pg_dump -U postgres -d petlee -Fc > "backups/petlee-$stamp.dump"
tar -C data -czf "backups/storage-$stamp.tar.gz" storage
find backups -name 'petlee-*.dump' -mtime +14 -delete
find backups -name 'storage-*.tar.gz' -mtime +14 -delete
copy_to="$(grep -E '^BACKUP_COPY_TO=' .env 2>/dev/null | cut -d= -f2- | sed -e "s/^'//" -e "s/'\$//" || true)"
if [ -n "$copy_to" ]; then rsync -a backups/ "$copy_to/"; fi
echo "$(date -u) backup $stamp done ($(du -sh "backups/petlee-$stamp.dump" | cut -f1) db)"
