-- PawPilot: each person's app data, kept in sync with the phone.
-- The app saves one JSON document per data store (account, pets, health, money, community, ai)
-- on the phone, and copies it here when online. Row Level Security: a person can only ever
-- see and change their own rows.

create table public.user_stores (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  store_key text not null check (store_key ~ '^[a-z_]{1,40}$'),
  data jsonb not null,
  -- when the phone last changed this store (used to keep the newest copy)
  updated_at timestamptz not null default now(),
  primary key (user_id, store_key)
);

alter table public.user_stores enable row level security;

create policy "Own data: read" on public.user_stores
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Own data: add" on public.user_stores
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own data: change" on public.user_stores
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Own data: remove" on public.user_stores
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.user_stores from anon;
grant select, insert, update, delete on public.user_stores to authenticated;

-- "Delete account" in the app: removes the person's login, and with it (cascade) all their data.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
