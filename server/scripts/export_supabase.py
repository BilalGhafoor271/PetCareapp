#!/usr/bin/env python3
"""Copies everything out of the Supabase project into a folder, for loading into our own server.

Run on the Mac (where app/supabase/.env.local is):   python3 -I server/scripts/export_supabase.py

It reads (never prints) SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF and SUPABASE_URL, then saves:
  public.<table>.json   every row of every app table
  auth.users.json       accounts: id, email, password hash (bcrypt), name, dates
  storage.objects.json  the list of stored files
  storage/<bucket>/...  the files themselves (downloaded with the project's secret key, held in
                        memory only for this run)
  counts.json           rows per table and files per bucket, to check the copy against
Nothing is changed in Supabase: it only reads.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

APP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
API = "https://api.supabase.com/v1/projects"


def read_env(path):
    env = {}
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip().strip('"').strip("'")
    return env


env = read_env(os.path.join(APP, "supabase", ".env.local"))
TOKEN, REF, URL = env["SUPABASE_ACCESS_TOKEN"], env["SUPABASE_PROJECT_REF"], env["SUPABASE_URL"].rstrip("/")


def request(url, data=None, headers=None, tries=4):
    for i in range(tries):
        req = urllib.request.Request(url, data=data, headers={"User-Agent": "petlee-export", **(headers or {})})
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and i < tries - 1:
                time.sleep(2 * (i + 1))
                continue
            raise RuntimeError(f"{e.code} from {urllib.parse.urlsplit(url).path}: {e.read()[:200]!r}") from None


def sql(query):
    body = json.dumps({"query": query}).encode()
    out = request(f"{API}/{REF}/database/query", body, {"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"})
    return json.loads(out)


def ident(name):
    return '"' + name.replace('"', '""') + '"'


def dump(query_from, order, chunk=1000):
    """All rows of a query, a chunk at a time, in a stable order."""
    rows, offset = [], 0
    while True:
        part = sql(f"select coalesce(json_agg(t), '[]'::json) as j from (select * from {query_from} order by {order} limit {chunk} offset {offset}) t")[0]["j"]
        if isinstance(part, str):
            part = json.loads(part)
        rows += part
        if len(part) < chunk:
            return rows
        offset += chunk


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(APP, "server", "data", "import", time.strftime("export-%Y%m%d-%H%M%S"))
    os.makedirs(out, exist_ok=True)
    counts = {"tables": {}, "files": {}, "bytes": {}}

    tables = [r["tablename"] for r in sql("select tablename from pg_tables where schemaname = 'public' order by 1")]
    pks = {r["t"]: r["cols"] for r in sql("""
        select c.relname t, string_agg(quote_ident(a.attname), ', ' order by k.ord) cols
          from pg_constraint con join pg_class c on c.oid = con.conrelid
          cross join lateral unnest(con.conkey) with ordinality k(att, ord)
          join pg_attribute a on a.attrelid = c.oid and a.attnum = k.att
         where con.contype = 'p' and c.relnamespace = 'public'::regnamespace group by c.relname""")}
    for t in tables:
        rows = dump(f"public.{ident(t)}", pks.get(t, "ctid"))
        json.dump(rows, open(os.path.join(out, f"public.{t}.json"), "w"))
        counts["tables"][f"public.{t}"] = len(rows)
        print(f"public.{t}: {len(rows)} rows")

    users = dump("""(select id, email, encrypted_password, email_confirmed_at, raw_user_meta_data, raw_app_meta_data,
                            last_sign_in_at, banned_until, created_at, updated_at from auth.users) u""", "id")
    json.dump(users, open(os.path.join(out, "auth.users.json"), "w"))
    counts["tables"]["auth.users"] = len(users)
    print(f"auth.users: {len(users)} accounts")

    objects = dump("(select id, bucket_id, name, owner, owner_id, metadata, created_at, updated_at from storage.objects) o", "bucket_id, name")
    json.dump(objects, open(os.path.join(out, "storage.objects.json"), "w"))
    counts["tables"]["storage.objects"] = len(objects)

    # the secret key, only in memory, only to download the files
    keys = json.loads(request(f"{API}/{REF}/api-keys?reveal=true", headers={"Authorization": f"Bearer {TOKEN}"}))
    secret = next((k.get("api_key") for k in keys if k.get("type") == "secret" and k.get("api_key")), None) or \
        next((k.get("api_key") for k in keys if k.get("name") == "service_role" and k.get("api_key")), None)
    if not secret:
        raise SystemExit("Could not get the project's secret key to download files.")
    headers = {"apikey": secret} if secret.startswith("sb_secret_") else {"apikey": secret, "Authorization": f"Bearer {secret}"}
    for o in objects:
        b, name = o["bucket_id"], o["name"]
        path = os.path.join(out, "storage", b, *name.split("/"))
        if os.path.commonpath([path, os.path.join(out, "storage")]) != os.path.join(out, "storage"):
            raise SystemExit(f"unsafe file name in {b}: {name!r}")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        data = request(f"{URL}/storage/v1/object/authenticated/{urllib.parse.quote(b)}/{urllib.parse.quote(name)}", headers=headers)
        open(path, "wb").write(data)
        counts["files"][b] = counts["files"].get(b, 0) + 1
        counts["bytes"][b] = counts["bytes"].get(b, 0) + len(data)
    del secret, headers
    print("files:", counts["files"])

    json.dump(counts, open(os.path.join(out, "counts.json"), "w"), indent=1)
    print("saved to", out)


if __name__ == "__main__":
    main()
