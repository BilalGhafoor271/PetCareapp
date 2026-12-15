-- Lost & found: reports shared with every signed-in user, with where the pet was lost or found.

create table public.lost_found (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null check (kind in ('lost', 'found')),
  name text not null check (char_length(name) between 1 and 80),
  species text not null check (char_length(species) between 1 and 30),
  looks text not null default '' check (char_length(looks) <= 80),
  area text not null check (char_length(area) between 1 and 160),
  description text not null default '' check (char_length(description) <= 1000),
  phone text not null default '' check (char_length(phone) <= 30),
  poster_name text not null default '' check (char_length(poster_name) <= 60),
  avatar jsonb not null default '{}'::jsonb,
  pet_id text,
  -- where it was last seen / found: always saved, from the phone's location
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  status text not null default 'open' check (status in ('open', 'reunited')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index lost_found_open_idx on public.lost_found (status, created_at desc);

create table public.lost_found_sightings (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.lost_found (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  by_name text not null default '' check (char_length(by_name) <= 60),
  text text not null check (char_length(text) between 1 and 500),
  created_at timestamptz not null default now()
);

create index lost_found_sightings_report_idx on public.lost_found_sightings (report_id);

alter table public.lost_found enable row level security;
alter table public.lost_found_sightings enable row level security;

-- every signed-in person can see reports and sightings
create policy "Signed in: read reports" on public.lost_found for select to authenticated using (true);
create policy "Signed in: read sightings" on public.lost_found_sightings for select to authenticated using (true);

-- only the poster can add, change or delete their own report
create policy "Own report: add" on public.lost_found for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own report: change" on public.lost_found for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Own report: remove" on public.lost_found for delete to authenticated using ((select auth.uid()) = user_id);

-- anyone signed in can add a sighting, as themselves; they can remove their own
create policy "Own sighting: add" on public.lost_found_sightings for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own sighting: remove" on public.lost_found_sightings for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.lost_found, public.lost_found_sightings from anon;
grant select, insert, update, delete on public.lost_found to authenticated;
grant select, insert, delete on public.lost_found_sightings to authenticated;

-- keep updated_at current
create or replace function public.touch_updated_at() returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
create trigger lost_found_touch before update on public.lost_found for each row execute function public.touch_updated_at();
