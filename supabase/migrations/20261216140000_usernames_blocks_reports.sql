-- Unique usernames (@name, chosen at sign-up, used to find people), blocking people, and
-- reports sent to the Petlee team.

-- ------------------------------------------------------------------ usernames
alter table public.profiles add column username text
  check (username is null or username ~ '^[a-z0-9_.]{3,20}$');
create unique index profiles_username_key on public.profiles (username);

-- Is this username free? (Asked on the sign-up screen, before there is an account.)
create or replace function public.username_available(p_username text)
returns boolean language sql stable security definer set search_path = '' as $$
  select lower(trim(p_username)) ~ '^[a-z0-9_.]{3,20}$'
    and not exists (select 1 from public.profiles where username = lower(trim(p_username)));
$$;
revoke all on function public.username_available(text) from public;
grant execute on function public.username_available(text) to anon, authenticated;

-- Sets the signed-in user's username (fails when someone else has it).
create or replace function public.set_username(p_username text)
returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); u text := lower(trim(p_username));
begin
  if me is null then raise exception 'Please log in again'; end if;
  if u !~ '^[a-z0-9_.]{3,20}$' then raise exception 'Use 3 to 20 letters, numbers, dots or underscores'; end if;
  if exists (select 1 from public.profiles where username = u and id <> me) then raise exception 'That username is taken. Try another one'; end if;
  insert into public.profiles (id, username) values (me, u)
    on conflict (id) do update set username = excluded.username, updated_at = now();
  return u;
end $$;
revoke all on function public.set_username(text) from public, anon;
grant execute on function public.set_username(text) to authenticated;

-- ------------------------------------------------------------------ blocking
create table public.user_blocks (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, blocked_id),
  check (user_id <> blocked_id)
);
alter table public.user_blocks enable row level security;
create policy "Own blocks: see" on public.user_blocks for select to authenticated using ((select auth.uid()) = user_id);
create policy "Own blocks: add" on public.user_blocks for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own blocks: remove" on public.user_blocks for delete to authenticated using ((select auth.uid()) = user_id);
grant select, insert, delete on public.user_blocks to authenticated;

-- Either of the two blocked the other.
create or replace function public.blocked_between(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_blocks where (user_id = a and blocked_id = b) or (user_id = b and blocked_id = a));
$$;
revoke all on function public.blocked_between(uuid, uuid) from public, anon;
grant execute on function public.blocked_between(uuid, uuid) to authenticated;

-- People the user blocked, with their names (Settings, Privacy).
create or replace function public.my_blocks()
returns table (user_id uuid, name text, username text, avatar_id text)
language sql stable security definer set search_path = '' as $$
  select b.blocked_id, coalesce(nullif(p.name, ''), 'Petlee user'), p.username, p.avatar_id
  from public.user_blocks b left join public.profiles p on p.id = b.blocked_id
  where b.user_id = (select auth.uid())
  order by b.created_at desc;
$$;
revoke all on function public.my_blocks() from public, anon;
grant execute on function public.my_blocks() to authenticated;

-- A direct chat stops working both ways while either person has blocked the other.
create or replace function public.can_send(p_chat uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.chats c
    join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid())
    where c.id = p_chat
      and (
        (c.community_id is null and not exists (
          select 1 from public.chat_members o
          where o.chat_id = c.id and o.user_id <> (select auth.uid()) and public.blocked_between((select auth.uid()), o.user_id)))
        or exists (
          select 1 from public.community_members cm
          where cm.community_id = c.community_id and cm.user_id = (select auth.uid())
            and (cm.muted_until is null or cm.muted_until < now())
            and ((c.kind = 'group' and not c.admins_only) or cm.role in ('owner', 'admin'))))
  );
$$;

create or replace function public.start_dm(p_user uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); cid uuid;
begin
  if p_user = me then raise exception 'That''s you'; end if;
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'This person is no longer on Petlee'; end if;
  if exists (select 1 from public.user_blocks where user_id = me and blocked_id = p_user) then raise exception 'You blocked this person. Unblock them first'; end if;
  if exists (select 1 from public.user_blocks where user_id = p_user and blocked_id = me) then raise exception 'You can''t message this person'; end if;
  select c.id into cid from public.chats c
    where c.kind = 'dm'
      and exists (select 1 from public.chat_members a where a.chat_id = c.id and a.user_id = me)
      and exists (select 1 from public.chat_members b where b.chat_id = c.id and b.user_id = p_user)
    limit 1;
  if cid is null then
    insert into public.chats (kind, created_by) values ('dm', me) returning id into cid;
    insert into public.chat_members (chat_id, user_id) values (cid, me), (cid, p_user);
  end if;
  return cid;
end $$;

-- ------------------------------------------------------------------ people lists now carry @username
drop function public.find_people(text);
create function public.find_people(p_query text)
returns table (id uuid, name text, avatar_id text, username text)
language sql stable security definer set search_path = '' as $$
  with q as (select trim(both from ltrim(trim(p_query), '@')) as t)
  select p.id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id, p.username
  from public.profiles p, q
  where (select auth.uid()) is not null and p.id <> (select auth.uid()) and char_length(q.t) >= 2
    and not public.blocked_between((select auth.uid()), p.id)
    and (p.username like lower(q.t) || '%'
      or p.name ilike q.t || '%' or p.name ilike '% ' || q.t || '%'
      or p.id = (select u.id from auth.users u where lower(u.email) = lower(q.t) limit 1))
  order by (p.username = lower(q.t)) desc, p.username, p.name
  limit 20;
$$;

drop function public.community_people(uuid);
create function public.community_people(p_id uuid)
returns table (user_id uuid, name text, avatar_id text, role text, muted_until timestamptz, username text)
language sql stable security definer set search_path = '' as $$
  select m.user_id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id, m.role, m.muted_until, p.username
  from public.community_members m left join public.profiles p on p.id = m.user_id
  where m.community_id = p_id and public.cm_role(p_id) is not null
  order by case m.role when 'owner' then 0 when 'admin' then 1 else 2 end, p.name;
$$;

revoke all on function public.find_people(text) from public, anon;
grant execute on function public.find_people(text) to authenticated;
revoke all on function public.community_people(uuid) from public, anon;
grant execute on function public.community_people(uuid) to authenticated;

-- ------------------------------------------------------------------ reports
-- What people report (a person, a message, a group, a community, a listing). Only the reporter
-- can add one; the Petlee team reads them in the Supabase dashboard.
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid default auth.uid() references auth.users (id) on delete set null,
  kind text not null check (kind in ('user', 'message', 'group', 'community', 'breed', 'lost', 'adopt', 'other')),
  ref text not null check (char_length(ref) between 1 and 80),
  reported_user uuid references auth.users (id) on delete set null,
  reason text not null check (char_length(reason) between 1 and 80),
  note text not null default '' check (char_length(note) <= 1000),
  snapshot text not null default '' check (char_length(snapshot) <= 2000),
  created_at timestamptz not null default now()
);
alter table public.reports enable row level security;
create policy "Own reports: add" on public.reports for insert to authenticated with check ((select auth.uid()) = reporter_id);
grant insert on public.reports to authenticated;
create index reports_created on public.reports (created_at desc);
