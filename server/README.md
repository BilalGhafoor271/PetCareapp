# Petlee backend (own server)

Postgres 17 + the Petlee API (Node.js, `api/`) + Caddy for HTTPS, run with Docker Compose.
It replaces Supabase: the database keeps every table, function and security rule from
`../supabase/migrations/` unchanged (`db/00_compat.sql` gives plain Postgres the few Supabase pieces
they expect), and the API runs each request as the signed-in person so those rules still decide
what everyone can see.

| Path | What it is |
|---|---|
| `Caddyfile.host` | The site block for a Caddy already running on the server (Linveo VPS) |
| `Caddyfile` | Our own Caddy in Docker, for a server with no web server (`--profile caddy`) |
| `db/00_compat.sql` | `auth.users`, `auth.uid()`, `storage.objects`, roles: what Supabase used to provide |
| `db/01_api.sql` | Refresh tokens, reset codes, rate limits, live-chat trigger, the API's own login |
| `db/apply.sh` | Builds or updates the database (each migration once, remembered in `meta.migrations`) |
| `db/test_rls.sql` | Security check: three users, what each can see and do (rolls back) |
| `api/` | The API: logins, `/db/*`, `/rpc/*`, `/storage/*`, `/live`, `/ai/ask-petlee` |
| `scripts/export_supabase.py` | Copies all data and files out of Supabase (run on the Mac) |
| `scripts/import.sh` | Loads such a copy into this server (replaces everything) |
| `scripts/backup.sh`, `restore.sh` | Nightly backups (14 days) and restoring one |
| `scripts/add_avatars.sh` | Puts new avatar pictures in the public `avatars` bucket |

## First setup on the VPS
1. Ubuntu LTS with Docker; firewall open only for 22, 80, 443; SSH with keys only.
2. Copy the `app/` folder (or clone the repo) to the server, e.g. `/opt/petlee/app`.
3. In `server/`: `cp .env.example .env && chmod 600 .env`, fill it in (passwords and the JWT secret:
   `openssl rand -hex 32`; the OpenRouter key you paste yourself).
4. DNS: an A record for `API_DOMAIN` pointing to the server.
5. `mkdir -p data/storage && chown 1000:1000 data/storage`
6. `docker compose up -d db && docker compose run --rm migrate && docker compose up -d --build`
   - Server already has Caddy (our VPS, shared with another project): add `Caddyfile.host` to
     `/etc/caddy/Caddyfile`, `caddy validate --config /etc/caddy/Caddyfile`, `systemctl reload caddy`.
   - No web server yet: `docker compose --profile caddy up -d --build` (uses `Caddyfile`).
7. `curl https://$API_DOMAIN/health` gives `{"ok":true}`.
8. Backups: add `scripts/backup.sh` to root's crontab (see the script).

## Settings you paste yourself
Generated on the server and never shown: `POSTGRES_PASSWORD`, `API_DB_PASSWORD`, `JWT_SECRET`.
Pasted by you, hidden while typing (the script restarts the API):
`ssh -t root@<server> sh /opt/petlee/app/server/scripts/set_secret.sh OPENROUTER_API_KEY`.
Forgotten passwords: the app asks for a **reset link by email**; the link opens a page on this
server (`/reset-password`, in `api/src/reset.ts`) where a new password is set (once, within 1 hour;
only a hash of the link's token is kept, and the link is never logged). Emails go out through
Resend's HTTPS API (`RESEND_API_KEY`, pasted with `set_secret.sh`), so Linveo's blocked mail ports
don't matter. Until a domain is verified in Resend (its DNS records added), Resend only delivers to
the Resend account's own email; after that, set `MAIL_FROM` to an address on that domain.

## Sharing a server with another project
Our VPS also runs another project. Petlee is kept apart (checked 2026-12-28):
- its own Postgres in a container; the database network has no address on the server
  (`gateway_mode_ipv4: isolated`), so nothing on the machine but the API container can connect;
- the API container can't reach the other project's app, database or Caddy admin (firewall), runs
  as a plain user with no capabilities, read-only, with memory/process limits;
- `/opt/petlee` is root-only (750), `.env` 600, backups 700; other users can't use Docker;
- one shared piece: the server's Caddy. Each project has its own site block and certificate; no
  access logs. Back up and `caddy validate` before every edit, then check both sites answer.
- Anyone with **root** on the server can still read both projects. Only give root to people
  trusted with Petlee's data.

## Updating
New migration in `../supabase/migrations/`: `docker compose run --rm migrate`.
New API code: `docker compose up -d --build api`.

## Tests (on a development machine)
`cd api && npm ci --ignore-scripts && TEST_PGHOST=... TEST_PGPORT=... npm test` builds a fresh
`petlee_test` database with `db/apply.sh` and runs the API tests against it.
