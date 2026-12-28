-- Petlee on plain Postgres: the few pieces Supabase normally provides, so every file in
-- supabase/migrations/ runs unchanged (tables, functions, Row Level Security, storage rules).
-- Run once on an empty database, as the database owner (postgres), before the migrations.

-- ------------------------------------------------------------------ extensions
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions; -- extensions.crypt (username login)

-- ------------------------------------------------------------------ roles
-- anon: not signed in. authenticated: signed in. The API logs in as petlee_api (01_api.sql) and
-- switches to one of these for each request, so the security rules decide what is visible.
do $$
begin
  if not exists (select from pg_roles where rolname = 'anon') then create role anon nologin noinherit; end if;
  if not exists (select from pg_roles where rolname = 'authenticated') then create role authenticated nologin noinherit; end if;
  if not exists (select from pg_roles where rolname = 'service_role') then create role service_role nologin noinherit bypassrls; end if;
end $$;

grant usage on schema public, extensions to anon, authenticated, service_role;

-- The same defaults as the live Supabase project (checked in its catalog, 2026-12-28): a new table
-- or sequence in public gives anon and authenticated nothing, so each migration grants exactly what
-- the app may do (e.g. reports: insert only). New functions keep Postgres' own default (PUBLIC may
-- run them), which a migration takes away with `revoke ... from public`. Row Level Security still
-- decides the rows. (Live also gives these roles TRUNCATE/TRIGGER/REFERENCES on tables; nothing the
-- API does can use those, and TRUNCATE ignores row security, so they are left out here.)

-- ------------------------------------------------------------------ auth
create schema if not exists auth;
grant usage on schema auth to anon, authenticated, service_role;

-- The columns the migrations and the API use (a subset of Supabase's auth.users).
create table if not exists auth.users (
  id uuid primary key default gen_random_uuid(),
  email text,
  encrypted_password text,                 -- bcrypt, same format as Supabase ($2a$...)
  email_confirmed_at timestamptz,
  raw_user_meta_data jsonb not null default '{}'::jsonb,
  raw_app_meta_data jsonb not null default '{}'::jsonb,
  last_sign_in_at timestamptz,
  banned_until timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists users_email_key on auth.users (lower(email));
revoke all on auth.users from public, anon, authenticated;

-- Who is asking, from the claims the API sets for each request (same names as Supabase).
create or replace function auth.jwt() returns jsonb
language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb
$$;
create or replace function auth.uid() returns uuid
language sql stable as $$
  select nullif(auth.jwt() ->> 'sub', '')::uuid
$$;
create or replace function auth.email() returns text
language sql stable as $$
  select auth.jwt() ->> 'email'
$$;
create or replace function auth.role() returns text
language sql stable as $$
  select auth.jwt() ->> 'role'
$$;
grant execute on function auth.jwt(), auth.uid(), auth.email(), auth.role() to anon, authenticated, service_role;

-- ------------------------------------------------------------------ storage
create schema if not exists storage;
grant usage on schema storage to anon, authenticated, service_role;

create table if not exists storage.buckets (
  id text primary key,
  name text not null unique,
  owner uuid,
  public boolean not null default false,
  file_size_limit bigint,
  allowed_mime_types text[],
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One row per stored file; the file itself is on disk at <storage dir>/<bucket_id>/<name>.
create table if not exists storage.objects (
  id uuid primary key default gen_random_uuid(),
  bucket_id text not null references storage.buckets (id),
  name text not null,
  owner uuid,
  owner_id text,
  metadata jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_accessed_at timestamptz not null default now(),
  unique (bucket_id, name)
);
alter table storage.buckets enable row level security;
alter table storage.objects enable row level security;
grant select on storage.buckets to anon, authenticated, service_role;
grant select, insert, update, delete on storage.objects to anon, authenticated, service_role;
drop policy if exists "Bucket settings are public" on storage.buckets;
create policy "Bucket settings are public" on storage.buckets for select using (true);

-- "a/b/c.jpg" -> {a,b}
create or replace function storage.foldername(name text) returns text[]
language sql immutable as $$
  select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1]
$$;
-- "a/b/c.jpg" -> "c.jpg"
create or replace function storage.filename(name text) returns text
language sql immutable as $$
  select (string_to_array(name, '/'))[array_length(string_to_array(name, '/'), 1)]
$$;
-- "a/b/c.jpg" -> "jpg"
create or replace function storage.extension(name text) returns text
language sql immutable as $$
  select reverse(split_part(reverse(storage.filename(name)), '.', 1))
$$;
grant execute on function storage.foldername(text), storage.filename(text), storage.extension(text) to anon, authenticated, service_role;

-- ------------------------------------------------------------------ live updates
-- communities.sql adds public.messages to this publication; our API uses pg_notify instead (01_api.sql).
do $$
begin
  if not exists (select from pg_publication where pubname = 'supabase_realtime') then create publication supabase_realtime; end if;
end $$;
