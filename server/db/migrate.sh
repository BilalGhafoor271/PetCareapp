#!/bin/sh
# Runs inside the "migrate" container: builds or updates the database, then sets the API's
# database password from the server's .env (it is never stored in the repo).
set -eu
sh /db/apply.sh
psql -X -q -v ON_ERROR_STOP=1 -v pw="$API_DB_PASSWORD" <<'SQL'
alter role petlee_api password :'pw';
SQL
echo "API database password set"
