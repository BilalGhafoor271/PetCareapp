#!/bin/sh
# Saves one setting in .env without showing it on screen (nobody else sees it either), then
# restarts the API with it. Run it yourself over SSH, for example:
#   ssh -t root@199.246.88.164 sh /opt/petlee/app/server/scripts/set_secret.sh OPENROUTER_API_KEY
#   ... set_secret.sh RESEND_API_KEY   ... set_secret.sh MAIL_FROM   (e.g. Petlee <no-reply@your.domain>)
set -eu
cd "$(dirname "$0")/.."
name="${1:?usage: sh scripts/set_secret.sh NAME}"
case "$name" in
  OPENROUTER_API_KEY|RESEND_API_KEY|MAIL_FROM|BACKUP_COPY_TO) ;;
  *) echo "Not a setting to paste here: $name"; exit 1 ;;
esac
[ -t 0 ] || { echo "Run it with ssh -t so it can ask for the value."; exit 1; }
printf 'Paste %s (it will not show), then press Enter: ' "$name"
stty -echo; trap 'stty echo' EXIT INT TERM
IFS= read -r value
stty echo; echo
[ -n "$value" ] || { echo "Nothing pasted, nothing changed."; exit 1; }
case "$value" in *"'"*) echo "Values with a ' (single quote) can't be stored; choose another password."; exit 1 ;; esac
umask 077
tmp="$(mktemp .env.XXXXXX)"
grep -v "^$name=" .env > "$tmp" || true
printf "%s='%s'\n" "$name" "$value" >> "$tmp"
mv "$tmp" .env && chmod 600 .env
docker compose up -d api >/dev/null 2>&1
echo "$name saved; the API restarted with it."
