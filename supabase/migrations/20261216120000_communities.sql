-- Communities and groups (like WhatsApp Communities), direct messages, and breeding listings,
-- all shared through Supabase between Petlee users.
--
-- A community has an owner, admins and members, an Announcements chat (only admins post) and
-- groups people join. People get in by an invite they accept, a join request an admin approves,
-- or the community's invite link. Every rule (who may invite, remove, post, …) is checked here in
-- the database: the tables can only be read through Row Level Security, and every change goes
-- through the functions below, which check the caller's role.

-- ------------------------------------------------------------------ people

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null default '' check (char_length(name) <= 60),
  avatar_id text check (avatar_id is null or avatar_id ~ '^[a-z0-9_]{1,40}$'),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "Signed in: see names" on public.profiles for select to authenticated using (true);
create policy "Own profile: add" on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
create policy "Own profile: change" on public.profiles for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
grant select, insert, update on public.profiles to authenticated;

-- ------------------------------------------------------------------ communities

create table public.communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 60),
  description text not null default '' check (char_length(description) <= 500),
  avatar_id text check (avatar_id is null or avatar_id ~ '^[a-z0-9_]{1,40}$'),
  is_public boolean not null default false,          -- shows in search; anyone can ask to join
  needs_approval boolean not null default true,      -- link and requests wait for an admin
  members_invite boolean not null default false,     -- members may invite people too
  members_create_groups boolean not null default false,
  link_token text unique check (link_token is null or link_token ~ '^[a-z0-9]{20}$'), -- null: link off
  owner_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.community_members (
  community_id uuid not null references public.communities (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  muted_until timestamptz,
  joined_at timestamptz not null default now(),
  primary key (community_id, user_id)
);
create index on public.community_members (user_id);

create table public.community_bans (
  community_id uuid not null references public.communities (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

create table public.community_invites (
  community_id uuid not null references public.communities (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  invited_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (community_id, user_id)
);
create index on public.community_invites (user_id);

create table public.join_requests (
  community_id uuid not null references public.communities (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  note text not null default '' check (char_length(note) <= 200),
  created_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

-- ------------------------------------------------------------------ chats and messages

-- 'announce': a community's announcements (only admins post), 'group': a community's group,
-- 'dm': two people (no community).
create table public.chats (
  id uuid primary key default gen_random_uuid(),
  community_id uuid references public.communities (id) on delete cascade,
  kind text not null check (kind in ('announce', 'group', 'dm')),
  name text not null default '' check (char_length(name) <= 60),
  avatar_id text check (avatar_id is null or avatar_id ~ '^[a-z0-9_]{1,40}$'),
  admins_only boolean not null default false,
  is_default boolean not null default false,   -- new members join it automatically
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  check ((kind = 'dm') = (community_id is null))
);
create index on public.chats (community_id);

create table public.chat_members (
  chat_id uuid not null references public.chats (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  last_read_at timestamptz not null default now(),
  joined_at timestamptz not null default now(),
  primary key (chat_id, user_id)
);
create index on public.chat_members (user_id);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.chats (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  kind text not null default 'text' check (kind in ('text', 'system')),
  body text not null default '' check (char_length(body) <= 2000),
  photo text check (photo is null or photo ~ ('^' || chat_id::text || '/[0-9a-f-]{36}\.(jpg|png)$')),
  reply_to uuid references public.messages (id) on delete set null,
  deleted boolean not null default false,
  created_at timestamptz not null default now(),
  check (body <> '' or photo is not null or deleted)
);
create index on public.messages (chat_id, created_at desc);

-- ------------------------------------------------------------------ helpers (used by the rules)

create or replace function public.cm_role(p_community uuid)
returns text language sql stable security definer set search_path = '' as $$
  select role from public.community_members where community_id = p_community and user_id = (select auth.uid());
$$;

create or replace function public.is_chat_member(p_chat uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.chat_members where chat_id = p_chat and user_id = (select auth.uid()));
$$;

-- a community's chats are listed for all its members (to join them); a DM only for its two people
create or replace function public.can_see_chat(p_chat uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.chats c
    where c.id = p_chat
      and (public.is_chat_member(c.id) or (c.community_id is not null and public.cm_role(c.community_id) is not null))
  );
$$;

create or replace function public.can_see_community(p_community uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.communities c
    where c.id = p_community
      and (c.is_public
        or public.cm_role(c.id) is not null
        or exists (select 1 from public.community_invites i where i.community_id = c.id and i.user_id = (select auth.uid()))
        or exists (select 1 from public.join_requests r where r.community_id = c.id and r.user_id = (select auth.uid())))
  );
$$;

-- may the caller post in this chat now (a member; not muted; admins only where it says so)
create or replace function public.can_send(p_chat uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.chats c
    join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid())
    where c.id = p_chat
      and (c.community_id is null
        or exists (
          select 1 from public.community_members cm
          where cm.community_id = c.community_id and cm.user_id = (select auth.uid())
            and (cm.muted_until is null or cm.muted_until < now())
            and ((c.kind = 'group' and not c.admins_only) or cm.role in ('owner', 'admin'))))
  );
$$;

do $$
declare f text;
begin
  foreach f in array array['cm_role(uuid)', 'is_chat_member(uuid)', 'can_see_chat(uuid)', 'can_see_community(uuid)', 'can_send(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ------------------------------------------------------------------ reading (Row Level Security)

alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.community_bans enable row level security;
alter table public.community_invites enable row level security;
alter table public.join_requests enable row level security;
alter table public.chats enable row level security;
alter table public.chat_members enable row level security;
alter table public.messages enable row level security;

create policy "See public, own and invited communities" on public.communities for select to authenticated using (public.can_see_community(id));
create policy "Members see members" on public.community_members for select to authenticated using (public.cm_role(community_id) is not null);
create policy "Admins see bans" on public.community_bans for select to authenticated using (public.cm_role(community_id) in ('owner', 'admin'));
create policy "See own invites; admins see all" on public.community_invites for select to authenticated
  using (user_id = (select auth.uid()) or public.cm_role(community_id) in ('owner', 'admin'));
create policy "See own requests; admins see all" on public.join_requests for select to authenticated
  using (user_id = (select auth.uid()) or public.cm_role(community_id) in ('owner', 'admin'));
create policy "Members see chats" on public.chats for select to authenticated using (public.can_see_chat(id));
create policy "Members see chat members" on public.chat_members for select to authenticated using (public.can_see_chat(chat_id));
create policy "Chat members read messages" on public.messages for select to authenticated using (public.is_chat_member(chat_id));
-- the only direct write: sending a message (everything else goes through the functions)
create policy "Send where allowed" on public.messages for insert to authenticated
  with check (user_id = (select auth.uid()) and kind = 'text' and not deleted and public.can_send(chat_id));

grant select on public.communities, public.community_members, public.community_bans, public.community_invites,
  public.join_requests, public.chats, public.chat_members to authenticated;
grant select, insert on public.messages to authenticated;

-- a new message moves its chat to the top
create or replace function public.touch_chat()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.chats set last_message_at = new.created_at where id = new.chat_id;
  return new;
end $$;
create trigger messages_touch_chat after insert on public.messages for each row execute function public.touch_chat();
revoke all on function public.touch_chat() from public, anon, authenticated;

-- live messages
alter publication supabase_realtime add table public.messages;

-- ------------------------------------------------------------------ internal helpers (not callable)

create or replace function public._me()
returns uuid language plpgsql stable security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then raise exception 'Please sign in first'; end if;
  return (select auth.uid());
end $$;

create or replace function public._name(p_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(nullif((select name from public.profiles where id = p_user), ''), 'Someone');
$$;

create or replace function public._sys(p_chat uuid, p_actor uuid, p_body text)
returns void language sql security definer set search_path = '' as $$
  insert into public.messages (chat_id, user_id, kind, body) values (p_chat, p_actor, 'system', left(p_body, 2000));
$$;

create or replace function public._announce(p_community uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.chats where community_id = p_community and kind = 'announce' limit 1;
$$;

create or replace function public._require_admin(p_community uuid)
returns text language plpgsql stable security definer set search_path = '' as $$
declare r text := public.cm_role(p_community);
begin
  if r is null or r not in ('owner', 'admin') then raise exception 'Only admins can do this'; end if;
  return r;
end $$;

-- adds someone to a community: the announcements and its default groups
create or replace function public._join(p_community uuid, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.community_members (community_id, user_id, role) values (p_community, p_user, p_role)
    on conflict (community_id, user_id) do nothing;
  insert into public.chat_members (chat_id, user_id)
    select id, p_user from public.chats where community_id = p_community and (kind = 'announce' or is_default)
    on conflict do nothing;
  delete from public.community_invites where community_id = p_community and user_id = p_user;
  delete from public.join_requests where community_id = p_community and user_id = p_user;
end $$;

create or replace function public._drop(p_community uuid, p_user uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.chat_members where user_id = p_user and chat_id in (select id from public.chats where community_id = p_community);
  delete from public.community_members where community_id = p_community and user_id = p_user;
$$;

create or replace function public._new_token()
returns text language sql volatile security definer set search_path = '' as $$
  select substr(replace(pg_catalog.gen_random_uuid()::text || pg_catalog.gen_random_uuid()::text, '-', ''), 1, 20);
$$;

do $$
declare f text;
begin
  foreach f in array array['_me()', '_name(uuid)', '_sys(uuid, uuid, text)', '_announce(uuid)', '_require_admin(uuid)',
                           '_join(uuid, uuid, text)', '_drop(uuid, uuid)', '_new_token()'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ------------------------------------------------------------------ communities: create, settings, link

create or replace function public.create_community(p_name text, p_description text, p_avatar_id text, p_public boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); cid uuid; ann uuid; gen uuid;
begin
  if (select count(*) from public.communities where owner_id = me) >= 20 then raise exception 'You can own up to 20 communities'; end if;
  insert into public.communities (name, description, avatar_id, is_public, owner_id)
    values (trim(p_name), trim(coalesce(p_description, '')), p_avatar_id, coalesce(p_public, false), me) returning id into cid;
  insert into public.chats (community_id, kind, name, created_by) values (cid, 'announce', 'Announcements', me) returning id into ann;
  insert into public.chats (community_id, kind, name, is_default, created_by) values (cid, 'group', 'General', true, me) returning id into gen;
  perform public._join(cid, me, 'owner');
  perform public._sys(ann, me, public._name(me) || ' created the community');
  return cid;
end $$;

create or replace function public.update_community(p_id uuid, p_name text, p_description text, p_avatar_id text, p_public boolean,
  p_needs_approval boolean, p_members_invite boolean, p_members_create_groups boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_admin(p_id);
  update public.communities set
    name = trim(p_name), description = trim(coalesce(p_description, '')), avatar_id = p_avatar_id, is_public = p_public,
    needs_approval = p_needs_approval, members_invite = p_members_invite, members_create_groups = p_members_create_groups
  where id = p_id;
end $$;

-- the invite link: p_on false turns it off; p_new makes a new one (the old one stops working)
create or replace function public.community_link(p_id uuid, p_on boolean, p_new boolean)
returns text language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  perform public._require_admin(p_id);
  if not p_on then
    update public.communities set link_token = null where id = p_id;
    return null;
  end if;
  select link_token into t from public.communities where id = p_id;
  if t is null or p_new then
    t := public._new_token();
    update public.communities set link_token = t where id = p_id;
  end if;
  return t;
end $$;

-- what someone with the link (or a search result) sees before joining
create or replace function public.community_preview(p_id uuid, p_token text)
returns json language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public._me(); c public.communities;
begin
  if p_token is not null then
    select * into c from public.communities where link_token = p_token;
  else
    select * into c from public.communities where id = p_id and public.can_see_community(id);
  end if;
  if c.id is null then return null; end if;
  return json_build_object(
    'id', c.id, 'name', c.name, 'description', c.description, 'avatar_id', c.avatar_id, 'is_public', c.is_public,
    'needs_approval', c.needs_approval,
    'members', (select count(*) from public.community_members where community_id = c.id),
    'status', case
      when exists (select 1 from public.community_members where community_id = c.id and user_id = me) then 'member'
      when exists (select 1 from public.community_bans where community_id = c.id and user_id = me) then 'banned'
      when exists (select 1 from public.community_invites where community_id = c.id and user_id = me) then 'invited'
      when exists (select 1 from public.join_requests where community_id = c.id and user_id = me) then 'requested'
      else 'none' end);
end $$;

-- join (or ask to join) by the invite link, or a public community from search
create or replace function public.join_community(p_id uuid, p_token text, p_note text)
returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); c public.communities;
begin
  if p_token is not null then
    select * into c from public.communities where link_token = p_token;
    if c.id is null then raise exception 'This invite link no longer works'; end if;
  else
    select * into c from public.communities where id = p_id and is_public;
    if c.id is null then raise exception 'This community is private. Ask an admin for an invite'; end if;
  end if;
  if exists (select 1 from public.community_members where community_id = c.id and user_id = me) then return 'member'; end if;
  if exists (select 1 from public.community_bans where community_id = c.id and user_id = me) then raise exception 'You can''t join this community'; end if;
  if exists (select 1 from public.community_invites where community_id = c.id and user_id = me) or not c.needs_approval then
    perform public._join(c.id, me, 'member');
    perform public._sys(public._announce(c.id), me, public._name(me) || ' joined');
    return 'joined';
  end if;
  insert into public.join_requests (community_id, user_id, note) values (c.id, me, left(trim(coalesce(p_note, '')), 200))
    on conflict (community_id, user_id) do update set note = excluded.note;
  return 'requested';
end $$;

create or replace function public.cancel_request(p_id uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.join_requests where community_id = p_id and user_id = public._me();
$$;

-- ------------------------------------------------------------------ invites and requests

create or replace function public.invite_people(p_id uuid, p_users uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); r text := public.cm_role(p_id); n int;
begin
  if r is null then raise exception 'Only members can invite'; end if;
  if r = 'member' and not (select members_invite from public.communities where id = p_id) then raise exception 'Only admins can invite people here'; end if;
  insert into public.community_invites (community_id, user_id, invited_by)
    select p_id, u, me from unnest(p_users) as u
    where u <> me
      and exists (select 1 from auth.users where id = u)
      and not exists (select 1 from public.community_members where community_id = p_id and user_id = u)
      and not exists (select 1 from public.community_bans where community_id = p_id and user_id = u)
    on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.cancel_invite(p_id uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_admin(p_id);
  delete from public.community_invites where community_id = p_id and user_id = p_user;
end $$;

create or replace function public.respond_invite(p_id uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); by_user uuid;
begin
  select invited_by into by_user from public.community_invites where community_id = p_id and user_id = me;
  if not found then raise exception 'This invitation is no longer open'; end if;
  if p_accept then
    perform public._join(p_id, me, 'member');
    perform public._sys(public._announce(p_id), me, public._name(by_user) || ' added ' || public._name(me));
  else
    delete from public.community_invites where community_id = p_id and user_id = me;
  end if;
end $$;

create or replace function public.respond_request(p_id uuid, p_user uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  perform public._require_admin(p_id);
  if not exists (select 1 from public.join_requests where community_id = p_id and user_id = p_user) then
    raise exception 'This request is no longer open';
  end if;
  if p_approve then
    perform public._join(p_id, p_user, 'member');
    perform public._sys(public._announce(p_id), me, public._name(me) || ' added ' || public._name(p_user));
  else
    delete from public.join_requests where community_id = p_id and user_id = p_user;
  end if;
end $$;

-- ------------------------------------------------------------------ members: remove, admin, mute, leave

create or replace function public.remove_member(p_id uuid, p_user uuid, p_ban boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); mine text := public._require_admin(p_id); theirs text;
begin
  select role into theirs from public.community_members where community_id = p_id and user_id = p_user;
  if theirs is null then raise exception 'They are not in this community'; end if;
  if p_user = me then raise exception 'Use Leave to leave the community'; end if;
  if theirs = 'owner' then raise exception 'The owner can''t be removed'; end if;
  if theirs = 'admin' and mine <> 'owner' then raise exception 'Only the owner can remove an admin'; end if;
  perform public._drop(p_id, p_user);
  if p_ban then insert into public.community_bans (community_id, user_id) values (p_id, p_user) on conflict do nothing; end if;
  perform public._sys(public._announce(p_id), me, public._name(me) || ' removed ' || public._name(p_user));
end $$;

create or replace function public.unban_member(p_id uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public._require_admin(p_id);
  delete from public.community_bans where community_id = p_id and user_id = p_user;
end $$;

create or replace function public.set_admin(p_id uuid, p_user uuid, p_admin boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  if public.cm_role(p_id) is distinct from 'owner' then raise exception 'Only the owner can change admins'; end if;
  if p_user = me then raise exception 'You are the owner'; end if;
  update public.community_members set role = case when p_admin then 'admin' else 'member' end
    where community_id = p_id and user_id = p_user and role <> 'owner';
  if not found then raise exception 'They are not in this community'; end if;
  perform public._sys(public._announce(p_id), me,
    public._name(p_user) || case when p_admin then ' is now an admin' else ' is no longer an admin' end);
end $$;

-- p_hours 0 lets them talk again
create or replace function public.mute_member(p_id uuid, p_user uuid, p_hours int)
returns void language plpgsql security definer set search_path = '' as $$
declare mine text := public._require_admin(p_id); theirs text;
begin
  select role into theirs from public.community_members where community_id = p_id and user_id = p_user;
  if theirs is null then raise exception 'They are not in this community'; end if;
  if theirs = 'owner' or (theirs = 'admin' and mine <> 'owner') then raise exception 'You can''t mute an admin'; end if;
  update public.community_members
    set muted_until = case when p_hours > 0 then now() + make_interval(hours => least(p_hours, 24 * 30)) end
    where community_id = p_id and user_id = p_user;
end $$;

create or replace function public.transfer_owner(p_id uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  if public.cm_role(p_id) is distinct from 'owner' then raise exception 'Only the owner can do this'; end if;
  if not exists (select 1 from public.community_members where community_id = p_id and user_id = p_user and user_id <> me) then
    raise exception 'They are not in this community';
  end if;
  update public.community_members set role = 'owner' where community_id = p_id and user_id = p_user;
  update public.community_members set role = 'admin' where community_id = p_id and user_id = me;
  update public.communities set owner_id = p_user where id = p_id;
  perform public._sys(public._announce(p_id), me, public._name(p_user) || ' is now the owner');
end $$;

create or replace function public.leave_community(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); r text := public.cm_role(p_id);
begin
  if r is null then return; end if;
  if r = 'owner' then raise exception 'Make someone else the owner first, or delete the community'; end if;
  perform public._sys(public._announce(p_id), me, public._name(me) || ' left');
  perform public._drop(p_id, me);
end $$;

create or replace function public.delete_community(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.cm_role(p_id) is distinct from 'owner' then raise exception 'Only the owner can delete the community'; end if;
  delete from public.communities where id = p_id;
end $$;

-- ------------------------------------------------------------------ groups

create or replace function public.create_group(p_id uuid, p_name text, p_avatar_id text, p_admins_only boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); r text := public.cm_role(p_id); gid uuid;
begin
  if r is null then raise exception 'Only members can do this'; end if;
  if r = 'member' and not (select members_create_groups from public.communities where id = p_id) then raise exception 'Only admins can create groups here'; end if;
  if (select count(*) from public.chats where community_id = p_id) >= 50 then raise exception 'A community can have up to 50 groups'; end if;
  insert into public.chats (community_id, kind, name, avatar_id, admins_only, created_by)
    values (p_id, 'group', trim(p_name), p_avatar_id, coalesce(p_admins_only, false), me) returning id into gid;
  insert into public.chat_members (chat_id, user_id) values (gid, me);
  perform public._sys(gid, me, public._name(me) || ' created the group');
  return gid;
end $$;

create or replace function public.update_group(p_chat uuid, p_name text, p_admins_only boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare cid uuid;
begin
  select community_id into cid from public.chats where id = p_chat and kind = 'group';
  if cid is null then raise exception 'Group not found'; end if;
  perform public._require_admin(cid);
  update public.chats set name = trim(p_name), admins_only = coalesce(p_admins_only, false) where id = p_chat;
end $$;

create or replace function public.delete_group(p_chat uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare cid uuid;
begin
  select community_id into cid from public.chats where id = p_chat and kind = 'group';
  if cid is null then raise exception 'Group not found'; end if;
  perform public._require_admin(cid);
  delete from public.chats where id = p_chat;
end $$;

create or replace function public.join_group(p_chat uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); cid uuid;
begin
  select community_id into cid from public.chats where id = p_chat and kind = 'group';
  if cid is null or public.cm_role(cid) is null then raise exception 'Join the community first'; end if;
  insert into public.chat_members (chat_id, user_id) values (p_chat, me) on conflict do nothing;
  if found then perform public._sys(p_chat, me, public._name(me) || ' joined'); end if;
end $$;

create or replace function public.leave_group(p_chat uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  if not exists (select 1 from public.chats where id = p_chat and kind = 'group') then raise exception 'Group not found'; end if;
  delete from public.chat_members where chat_id = p_chat and user_id = me;
  if found then perform public._sys(p_chat, me, public._name(me) || ' left'); end if;
end $$;

-- ------------------------------------------------------------------ direct messages and messages

create or replace function public.start_dm(p_user uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); cid uuid;
begin
  if p_user = me then raise exception 'That''s you'; end if;
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'This person is no longer on Petlee'; end if;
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

-- your own message, or any message in your community if you're an admin
create or replace function public.delete_message(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me(); m public.messages; cid uuid;
begin
  select * into m from public.messages where id = p_id;
  if m.id is null or m.kind <> 'text' then raise exception 'Message not found'; end if;
  select community_id into cid from public.chats where id = m.chat_id;
  if m.user_id is distinct from me and (cid is null or public.cm_role(cid) not in ('owner', 'admin') or public.cm_role(cid) is null) then
    raise exception 'You can only delete your own messages';
  end if;
  update public.messages set deleted = true, body = '', photo = null where id = p_id;
end $$;

create or replace function public.mark_read(p_chat uuid)
returns void language sql security definer set search_path = '' as $$
  update public.chat_members set last_read_at = now() where chat_id = p_chat and user_id = public._me();
$$;

-- ------------------------------------------------------------------ lists for the app

-- every chat the caller is in, newest first, with its last message and unread count
create or replace function public.my_chats()
returns table (
  chat_id uuid, kind text, name text, avatar_id text, community_id uuid, community_name text, community_avatar text,
  peer_id uuid, admins_only boolean, role text, last_at timestamptz, last_body text, last_kind text, last_photo boolean,
  last_deleted boolean, last_by text, last_mine boolean, unread int
) language sql stable security definer set search_path = '' as $$
  select c.id, c.kind,
    case when c.kind = 'dm' then coalesce(nullif(p.name, ''), 'Petlee user') else c.name end,
    case when c.kind = 'dm' then p.avatar_id else c.avatar_id end,
    co.id, co.name, co.avatar_id, o.user_id, c.admins_only, ccm.role, c.last_message_at,
    lm.body, lm.kind, lm.photo is not null, lm.deleted, nullif(lp.name, ''), lm.user_id = (select auth.uid()),
    (select count(*) from public.messages m2
      where m2.chat_id = c.id and m2.created_at > cm.last_read_at and m2.user_id is distinct from (select auth.uid()) and not m2.deleted and m2.kind = 'text')::int
  from public.chat_members cm
  join public.chats c on c.id = cm.chat_id
  left join public.communities co on co.id = c.community_id
  left join public.community_members ccm on ccm.community_id = co.id and ccm.user_id = (select auth.uid())
  left join lateral (select x.user_id from public.chat_members x where c.kind = 'dm' and x.chat_id = c.id and x.user_id <> (select auth.uid()) limit 1) o on true
  left join public.profiles p on p.id = o.user_id
  left join lateral (select * from public.messages m where m.chat_id = c.id order by m.created_at desc limit 1) lm on true
  left join public.profiles lp on lp.id = lm.user_id
  where cm.user_id = (select auth.uid())
  order by c.last_message_at desc;
$$;

-- the caller's communities
create or replace function public.my_communities()
returns table (id uuid, name text, description text, avatar_id text, is_public boolean, needs_approval boolean,
  members_invite boolean, members_create_groups boolean, link_token text, role text, members int, requests int)
language sql stable security definer set search_path = '' as $$
  select c.id, c.name, c.description, c.avatar_id, c.is_public, c.needs_approval, c.members_invite, c.members_create_groups,
    case when m.role in ('owner', 'admin') then c.link_token end, m.role,
    (select count(*) from public.community_members x where x.community_id = c.id)::int,
    case when m.role in ('owner', 'admin') then (select count(*) from public.join_requests r where r.community_id = c.id)::int else 0 end
  from public.community_members m join public.communities c on c.id = m.community_id
  where m.user_id = (select auth.uid())
  order by c.name;
$$;

-- a community's groups, for its members (joined or not)
create or replace function public.community_groups(p_id uuid)
returns table (chat_id uuid, kind text, name text, avatar_id text, admins_only boolean, members int, joined boolean, last_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.name, c.avatar_id, c.admins_only,
    (select count(*) from public.chat_members x where x.chat_id = c.id)::int,
    exists (select 1 from public.chat_members x where x.chat_id = c.id and x.user_id = (select auth.uid())),
    c.last_message_at
  from public.chats c
  where c.community_id = p_id and public.cm_role(p_id) is not null
  order by (c.kind = 'announce') desc, c.is_default desc, c.name;
$$;

create or replace function public.community_people(p_id uuid)
returns table (user_id uuid, name text, avatar_id text, role text, muted_until timestamptz)
language sql stable security definer set search_path = '' as $$
  select m.user_id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id, m.role, m.muted_until
  from public.community_members m left join public.profiles p on p.id = m.user_id
  where m.community_id = p_id and public.cm_role(p_id) is not null
  order by case m.role when 'owner' then 0 when 'admin' then 1 else 2 end, p.name;
$$;

-- for admins: open requests, invitations sent, and blocked people
create or replace function public.community_waiting(p_id uuid)
returns table (what text, user_id uuid, name text, avatar_id text, note text, at timestamptz)
language sql stable security definer set search_path = '' as $$
  select 'request', r.user_id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id, r.note, r.created_at
    from public.join_requests r left join public.profiles p on p.id = r.user_id
    where r.community_id = p_id and public.cm_role(p_id) in ('owner', 'admin')
  union all
  select 'invite', i.user_id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id, '', i.created_at
    from public.community_invites i left join public.profiles p on p.id = i.user_id
    where i.community_id = p_id and public.cm_role(p_id) in ('owner', 'admin')
  union all
  select 'banned', b.user_id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id, '', b.created_at
    from public.community_bans b left join public.profiles p on p.id = b.user_id
    where b.community_id = p_id and public.cm_role(p_id) in ('owner', 'admin')
  order by 6 desc;
$$;

-- invitations waiting for the caller
create or replace function public.my_invites()
returns table (community_id uuid, name text, avatar_id text, members int, invited_by text, at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.id, c.name, c.avatar_id, (select count(*) from public.community_members x where x.community_id = c.id)::int,
    coalesce(nullif(p.name, ''), 'Someone'), i.created_at
  from public.community_invites i join public.communities c on c.id = i.community_id
  left join public.profiles p on p.id = i.invited_by
  where i.user_id = (select auth.uid())
  order by i.created_at desc;
$$;

-- public communities by name
create or replace function public.find_communities(p_query text)
returns table (id uuid, name text, description text, avatar_id text, members int, status text)
language sql stable security definer set search_path = '' as $$
  select c.id, c.name, c.description, c.avatar_id, (select count(*) from public.community_members x where x.community_id = c.id)::int,
    case
      when exists (select 1 from public.community_members x where x.community_id = c.id and x.user_id = (select auth.uid())) then 'member'
      when exists (select 1 from public.join_requests x where x.community_id = c.id and x.user_id = (select auth.uid())) then 'requested'
      else 'none' end
  from public.communities c
  where c.is_public and (coalesce(trim(p_query), '') = '' or c.name ilike '%' || trim(p_query) || '%')
    and not exists (select 1 from public.community_bans b where b.community_id = c.id and b.user_id = (select auth.uid()))
  order by 5 desc, c.name
  limit 30;
$$;

-- Petlee users to invite: by name (starts with), or one exact email. Never lists emails.
create or replace function public.find_people(p_query text)
returns table (id uuid, name text, avatar_id text)
language sql stable security definer set search_path = '' as $$
  select p.id, coalesce(nullif(p.name, ''), 'Petlee user'), p.avatar_id
  from public.profiles p
  where (select auth.uid()) is not null and p.id <> (select auth.uid()) and char_length(trim(p_query)) >= 2
    and (p.name ilike trim(p_query) || '%' or p.name ilike '% ' || trim(p_query) || '%'
      or p.id = (select u.id from auth.users u where lower(u.email) = lower(trim(p_query)) limit 1))
  order by p.name
  limit 20;
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'create_community(text, text, text, boolean)', 'update_community(uuid, text, text, text, boolean, boolean, boolean, boolean)',
    'community_link(uuid, boolean, boolean)', 'community_preview(uuid, text)', 'join_community(uuid, text, text)', 'cancel_request(uuid)',
    'invite_people(uuid, uuid[])', 'cancel_invite(uuid, uuid)', 'respond_invite(uuid, boolean)', 'respond_request(uuid, uuid, boolean)',
    'remove_member(uuid, uuid, boolean)', 'unban_member(uuid, uuid)', 'set_admin(uuid, uuid, boolean)', 'mute_member(uuid, uuid, int)',
    'transfer_owner(uuid, uuid)', 'leave_community(uuid)', 'delete_community(uuid)',
    'create_group(uuid, text, text, boolean)', 'update_group(uuid, text, boolean)', 'delete_group(uuid)', 'join_group(uuid)', 'leave_group(uuid)',
    'start_dm(uuid)', 'delete_message(uuid)', 'mark_read(uuid)',
    'my_chats()', 'my_communities()', 'community_groups(uuid)', 'community_people(uuid)', 'community_waiting(uuid)', 'my_invites()',
    'find_communities(text)', 'find_people(text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ------------------------------------------------------------------ chat photos

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-photos', 'chat-photos', false, 3145728, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

create policy "Chat members see chat photos" on storage.objects for select to authenticated
  using (bucket_id = 'chat-photos' and public.is_chat_member(((storage.foldername(name))[1])::uuid));
create policy "Chat members add chat photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-photos' and public.can_send(((storage.foldername(name))[1])::uuid));

-- ------------------------------------------------------------------ breeding listings

create table public.breed_listings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  pet_id text not null check (char_length(pet_id) <= 80),
  name text not null check (char_length(name) between 1 and 60),
  species text not null check (char_length(species) between 1 and 30),
  breed text not null default '' check (char_length(breed) <= 80),
  sex text not null check (sex in ('m', 'f')),
  age_years numeric check (age_years is null or age_years between 0 and 40),
  note text not null default '' check (char_length(note) <= 500),
  traits text[] not null default '{}' check (cardinality(traits) <= 10),
  avatar_id text check (avatar_id is null or avatar_id ~ '^[a-z0-9_]{1,40}$'),
  poster_name text not null default '' check (char_length(poster_name) <= 60),
  -- roughly where (about 1 km), for "2 km away"
  lat double precision check (lat is null or lat between -90 and 90),
  lng double precision check (lng is null or lng between -180 and 180),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, pet_id)
);
alter table public.breed_listings enable row level security;
create policy "Signed in: see listings" on public.breed_listings for select to authenticated using (true);
create policy "Own listing: add" on public.breed_listings for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own listing: change" on public.breed_listings for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "Own listing: remove" on public.breed_listings for delete to authenticated using ((select auth.uid()) = user_id);
grant select, insert, update, delete on public.breed_listings to authenticated;
