-- What our own API adds on top of the migrations. Run after supabase/migrations/*.sql.

-- ------------------------------------------------------------------ sign-in sessions
-- Refresh tokens are stored only as SHA-256 hashes. Each use replaces the token (rotation); reusing an
-- old one revokes the whole family (someone copied it).
create table if not exists auth.refresh_tokens (
  token_hash text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  family uuid not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz
);
create index if not exists refresh_tokens_user on auth.refresh_tokens (user_id);
create index if not exists refresh_tokens_family on auth.refresh_tokens (family);

-- Password-reset links (emailed): the token is in the link, only its sha256 is kept; 1 hour, once.
create table if not exists auth.reset_tokens (
  token_hash text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  used_at timestamptz
);
create index if not exists reset_tokens_user on auth.reset_tokens (user_id);
drop table if exists auth.recovery_keys;  -- recovery codes (replaced by emailed links)
drop table if exists auth.recovery_codes; -- the earliest emailed 6-digit codes

-- Failed sign-ins and reset requests per email or IP address, for rate limits.
create table if not exists auth.attempts (
  id bigint generated always as identity primary key,
  kind text not null,           -- 'login' | 'reset' | 'signup'
  key text not null,            -- lower(email) or 'ip:<address>'
  at timestamptz not null default now()
);
create index if not exists attempts_key on auth.attempts (kind, key, at desc);

revoke all on auth.refresh_tokens, auth.reset_tokens, auth.attempts from public, anon, authenticated;

-- ------------------------------------------------------------------ live chat
-- New and changed messages are announced to the API, which re-reads each one as every connected user,
-- so Row Level Security decides who receives it (as Supabase Realtime did).
create or replace function public._notify_message() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_notify('petlee_messages', json_build_object('op', tg_op, 'id', new.id, 'chat_id', new.chat_id)::text);
  return null;
end $$;
revoke execute on function public._notify_message() from public, anon, authenticated;
drop trigger if exists messages_notify on public.messages;
create trigger messages_notify after insert or update on public.messages
  for each row execute function public._notify_message();

-- ------------------------------------------------------------------ the API's own login
-- No password here: it is set at deploy from the server's .env (never in the repo).
-- noinherit: outside a request it has only the grants below; inside one it switches to anon or
-- authenticated and gets exactly what the security rules allow.
do $$
begin
  if not exists (select from pg_roles where rolname = 'petlee_api') then create role petlee_api login noinherit; end if;
end $$;
grant anon, authenticated to petlee_api;
grant usage on schema auth, storage, public to petlee_api;
grant select, insert, update, delete on auth.users, auth.refresh_tokens, auth.reset_tokens, auth.attempts to petlee_api;
grant usage on all sequences in schema auth to petlee_api;
grant select on storage.buckets to petlee_api;
grant execute on function auth.jwt(), auth.uid(), auth.email(), auth.role() to petlee_api;
