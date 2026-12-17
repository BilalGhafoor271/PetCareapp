-- The admin portal (Settings → Admin portal, admins only).
--   * one owner and any number of admins; any admin adds admins by email, only the owner removes them
--   * suspensions can end by themselves (1 day, 7 days, 30 days) or be permanent
--   * every admin action is written to admin_log, which all admins can read
-- The owner is set once by hand (SQL editor), by user id, so no email lives in this file.

-- ------------------------------------------------------------------ admins: owner and admins

alter table public.app_admins
  add column role text not null default 'admin' check (role in ('owner', 'admin')),
  add column added_by uuid references auth.users (id) on delete set null;
create unique index app_admins_one_owner on public.app_admins (role) where role = 'owner';

create or replace function public._owner()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  if not exists (select 1 from public.app_admins where user_id = me and role = 'owner') then
    raise exception 'Only the owner can do this';
  end if;
  return me;
end $$;
revoke all on function public._owner() from public, anon, authenticated;

-- 'owner', 'admin' or null
create or replace function public.my_admin_role()
returns text language sql stable security definer set search_path = '' as $$
  select role from public.app_admins where user_id = (select auth.uid());
$$;
revoke all on function public.my_admin_role() from public, anon;
grant execute on function public.my_admin_role() to authenticated;

-- ------------------------------------------------------------------ suspensions that end

alter table public.suspended_users add column until timestamptz; -- null: until lifted

create or replace function public._suspended(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.suspended_users s where s.user_id = p_user and (s.until is null or s.until > now()));
$$;
revoke all on function public._suspended(uuid) from public, anon, authenticated;

create or replace function public.am_i_suspended()
returns boolean language sql stable security definer set search_path = '' as $$
  select public._suspended((select auth.uid()));
$$;

-- for the note the suspended person sees: {"until": null | time}, or null when not suspended
create or replace function public.my_suspension()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('until', s.until) from public.suspended_users s
  where s.user_id = (select auth.uid()) and (s.until is null or s.until > now());
$$;
revoke all on function public.my_suspension() from public, anon;
grant execute on function public.my_suspension() to authenticated;

create or replace function public._not_suspended()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is not null
     and public._suspended((select auth.uid()))
     and (tg_table_name <> 'messages' or to_jsonb(new) ->> 'kind' = 'text') then
    raise exception 'Your account is suspended for breaking the community rules';
  end if;
  return new;
end $$;

-- ------------------------------------------------------------------ the activity log

create table public.admin_log (
  id bigint generated always as identity primary key,
  admin_id uuid references auth.users (id) on delete set null,
  admin_name text not null default '',
  action text not null,
  target_kind text not null default '',
  target_id text,
  target_name text not null default '',
  detail text not null default '',
  at timestamptz not null default now()
);
create index admin_log_at on public.admin_log (at desc);
alter table public.admin_log enable row level security; -- no policies: read through admin_log_list

create or replace function public._log(p_action text, p_kind text, p_id text, p_name text, p_detail text default '')
returns void language sql security definer set search_path = '' as $$
  insert into public.admin_log (admin_id, admin_name, action, target_kind, target_id, target_name, detail)
  values ((select auth.uid()), public._name((select auth.uid())), p_action, p_kind, p_id, coalesce(p_name, ''), left(coalesce(p_detail, ''), 300));
$$;
revoke all on function public._log(text, text, text, text, text) from public, anon, authenticated;

create or replace function public.admin_log_list(p_limit int default 100)
returns table (id bigint, admin_name text, action text, target_kind text, target_id text, target_name text, detail text, at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._admin();
  return query select l.id, l.admin_name, l.action, l.target_kind, l.target_id, l.target_name, l.detail, l.at
    from public.admin_log l order by l.at desc limit least(greatest(p_limit, 1), 500);
end $$;

-- ------------------------------------------------------------------ home numbers

create or replace function public.admin_stats()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._admin();
  return jsonb_build_object(
    'people', (select count(*) from auth.users),
    'people_week', (select count(*) from auth.users where created_at > now() - interval '7 days'),
    'communities', (select count(*) from public.communities),
    'groups', (select count(*) from public.chats where kind = 'group'),
    'messages_today', (select count(*) from public.messages where kind = 'text' and created_at > now() - interval '1 day'),
    'messages_week', (select count(*) from public.messages where kind = 'text' and created_at > now() - interval '7 days'),
    'open_reports', (select count(*) from public.reports where status = 'open'),
    'suspended', (select count(*) from public.suspended_users where until is null or until > now()),
    'lost', (select count(*) from public.lost_found),
    'breed', (select count(*) from public.breed_listings),
    'admins', (select count(*) from public.app_admins)
  );
end $$;

-- ------------------------------------------------------------------ people

-- p_filter: 'all', 'reported', 'suspended' or 'admins'; an empty search lists the newest
create or replace function public.admin_find_people(p_q text default '', p_filter text default 'all')
returns table (id uuid, name text, username text, email text, joined timestamptz, last_seen timestamptz,
  reports bigint, suspended boolean, suspended_until timestamptz, role text)
language plpgsql stable security definer set search_path = '' as $$
declare q text := lower(trim(coalesce(p_q, '')));
begin
  perform public._admin();
  q := ltrim(q, '@');
  return query
    select u.id, coalesce(p.name, ''), p.username, u.email::text, u.created_at, u.last_sign_in_at,
      (select count(*) from public.reports r where r.reported_user = u.id),
      public._suspended(u.id),
      (select s.until from public.suspended_users s where s.user_id = u.id),
      (select a.role from public.app_admins a where a.user_id = u.id)
    from auth.users u left join public.profiles p on p.id = u.id
    where (q = '' or lower(coalesce(p.name, '')) like '%' || q || '%' or coalesce(p.username, '') like '%' || q || '%' or lower(u.email) like '%' || q || '%')
      and (coalesce(p_filter, 'all') = 'all'
        or (p_filter = 'reported' and exists (select 1 from public.reports r where r.reported_user = u.id))
        or (p_filter = 'suspended' and public._suspended(u.id))
        or (p_filter = 'admins' and exists (select 1 from public.app_admins a where a.user_id = u.id)))
    order by u.created_at desc
    limit 100;
end $$;

-- one person in detail
create or replace function public.admin_person(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u auth.users; p public.profiles; s public.suspended_users;
begin
  perform public._admin();
  select * into u from auth.users where id = p_user;
  if u.id is null then raise exception 'This account is gone'; end if;
  select * into p from public.profiles where id = p_user;
  select * into s from public.suspended_users where user_id = p_user and (until is null or until > now());
  return jsonb_build_object(
    'id', u.id, 'name', coalesce(p.name, ''), 'username', p.username, 'email', u.email,
    'joined', u.created_at, 'last_seen', u.last_sign_in_at,
    'role', (select role from public.app_admins where user_id = p_user),
    'suspended', s.user_id is not null, 'suspended_until', s.until, 'suspended_reason', s.reason,
    'suspended_by', case when s.user_id is null then null else public._name(s.suspended_by) end,
    'reported', (select count(*) from public.reports where reported_user = p_user),
    'reports_sent', (select count(*) from public.reports where reporter_id = p_user),
    'blocked_by', (select count(*) from public.user_blocks where blocked_id = p_user),
    'communities', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', m.role) order by c.name)
      from public.community_members m join public.communities c on c.id = m.community_id where m.user_id = p_user), '[]'::jsonb),
    'reports', coalesce((select jsonb_agg(x order by x->>'at' desc) from (
      select jsonb_build_object('id', r.id, 'reason', r.reason, 'note', r.note, 'status', r.status, 'at', r.created_at, 'by', public._name(r.reporter_id)) x
      from public.reports r where r.reported_user = p_user order by r.created_at desc limit 20) t), '[]'::jsonb)
  );
end $$;

-- their latest messages; looking is written to the log
create or replace function public.admin_person_messages(p_user uuid)
returns table (id uuid, chat_name text, body text, photo text, deleted boolean, created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  perform public._admin();
  perform public._log('viewed_messages', 'user', p_user::text, public._name(p_user));
  return query
    select m.id,
      case when c.kind = 'dm' then 'Direct chat' else coalesce(cm.name, '') || ' › ' || c.name end,
      m.body, m.photo, m.deleted, m.created_at
    from public.messages m join public.chats c on c.id = m.chat_id
    left join public.communities cm on cm.id = c.community_id
    where m.user_id = p_user and m.kind = 'text'
    order by m.created_at desc limit 50;
end $$;

-- p_days null: until lifted
create or replace function public.admin_suspend(p_user uuid, p_reason text, p_days int default null)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._admin(); until_at timestamptz;
begin
  if p_user = me then raise exception 'That''s you'; end if;
  if exists (select 1 from public.app_admins where user_id = p_user) then raise exception 'Remove them as an admin first'; end if;
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'This account is gone'; end if;
  until_at := case when p_days is null then null else now() + make_interval(days => least(greatest(p_days, 1), 3650)) end;
  insert into public.suspended_users (user_id, reason, suspended_by, suspended_at, until)
  values (p_user, left(coalesce(p_reason, ''), 300), me, now(), until_at)
  on conflict (user_id) do update set reason = excluded.reason, suspended_by = me, suspended_at = now(), until = until_at;
  update public.reports set status = 'suspended', decided_by = me, decided_at = now() where status = 'open' and reported_user = p_user;
  perform public._log('suspended', 'user', p_user::text, public._name(p_user),
    case when p_days is null then 'permanently' else 'for ' || p_days || case when p_days = 1 then ' day' else ' days' end end
    || case when coalesce(p_reason, '') = '' then '' else ': ' || p_reason end);
end $$;

create or replace function public.admin_unsuspend(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public._admin();
  delete from public.suspended_users where user_id = p_user;
  perform public._log('unsuspended', 'user', p_user::text, public._name(p_user));
end $$;

-- ------------------------------------------------------------------ communities

create or replace function public.admin_communities(p_q text default '')
returns table (id uuid, name text, owner_name text, members bigint, groups bigint, is_public boolean, created_at timestamptz, open_reports bigint)
language plpgsql stable security definer set search_path = '' as $$
declare q text := lower(trim(coalesce(p_q, '')));
begin
  perform public._admin();
  return query
    select c.id, c.name, public._name(c.owner_id),
      (select count(*) from public.community_members m where m.community_id = c.id),
      (select count(*) from public.chats g where g.community_id = c.id and g.kind = 'group'),
      c.is_public, c.created_at,
      (select count(*) from public.reports r where r.status = 'open' and (
        (r.kind = 'community' and r.ref = c.id::text)
        or (r.kind = 'group' and r.ref in (select g.id::text from public.chats g where g.community_id = c.id))
        or (r.kind = 'message' and r.ref in (select m.id::text from public.messages m join public.chats g on g.id = m.chat_id where g.community_id = c.id))))
    from public.communities c
    where q = '' or lower(c.name) like '%' || q || '%'
    order by c.created_at desc limit 200;
end $$;

-- a community's groups (and Announcements) with members and message counts
create or replace function public.admin_community_groups(p_id uuid)
returns table (id uuid, kind text, name text, members bigint, messages bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._admin();
  return query
    select g.id, g.kind, g.name,
      (select count(*) from public.chat_members m where m.chat_id = g.id),
      (select count(*) from public.messages x where x.chat_id = g.id and x.kind = 'text')
    from public.chats g where g.community_id = p_id
    order by g.kind = 'announce' desc, g.is_default desc, g.created_at;
end $$;

create or replace function public.admin_delete_community(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare n text;
begin
  perform public._admin();
  select name into n from public.communities where id = p_id;
  if n is null then raise exception 'This community is gone'; end if;
  delete from public.communities where id = p_id;
  update public.reports set status = 'removed', decided_by = (select auth.uid()), decided_at = now()
    where status = 'open' and kind = 'community' and ref = p_id::text;
  perform public._log('deleted_community', 'community', p_id::text, n);
end $$;

create or replace function public.admin_delete_group(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare g public.chats; cn text;
begin
  perform public._admin();
  select * into g from public.chats where id = p_id and kind = 'group';
  if g.id is null then raise exception 'This group is gone'; end if;
  select name into cn from public.communities where id = g.community_id;
  delete from public.chats where id = p_id;
  update public.reports set status = 'removed', decided_by = (select auth.uid()), decided_at = now()
    where status = 'open' and kind = 'group' and ref = p_id::text;
  perform public._log('deleted_group', 'group', p_id::text, g.name, 'in ' || coalesce(cn, ''));
end $$;

-- ------------------------------------------------------------------ posts

-- p_kind: 'lost' (lost and found) or 'breed'
create or replace function public.admin_posts(p_kind text)
returns table (id uuid, kind text, title text, place text, user_id uuid, user_name text, username text, photo text, created_at timestamptz, reports bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._admin();
  if p_kind = 'lost' then
    return query
      select l.id, l.kind, l.name || ', ' || l.species || case when l.looks = '' then '' else ' · ' || l.looks end,
        l.area, l.user_id, coalesce(nullif(public._name(l.user_id), ''), l.poster_name), p.username, l.photo, l.created_at,
        (select count(*) from public.reports r where r.kind = 'lost' and r.ref = l.id::text and r.status = 'open')
      from public.lost_found l left join public.profiles p on p.id = l.user_id
      order by l.created_at desc limit 200;
  elsif p_kind = 'breed' then
    return query
      select b.id, 'breed'::text, b.name || ', ' || case when b.breed = '' then b.species else b.breed end,
        case when b.sex = 'm' then 'Male' else 'Female' end || case when b.note = '' then '' else ' · ' || left(b.note, 80) end,
        b.user_id, coalesce(nullif(public._name(b.user_id), ''), b.poster_name), p.username, null::text, b.created_at,
        (select count(*) from public.reports r where r.kind = 'breed' and r.ref = b.id::text and r.status = 'open')
      from public.breed_listings b left join public.profiles p on p.id = b.user_id
      order by b.created_at desc limit 200;
  else
    raise exception 'Unknown kind of post';
  end if;
end $$;

create or replace function public.admin_remove_post(p_kind text, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare t text; who uuid;
begin
  perform public._admin();
  if p_kind = 'lost' then
    delete from public.lost_found where id = p_id returning name, user_id into t, who;
  elsif p_kind = 'breed' then
    delete from public.breed_listings where id = p_id returning name, user_id into t, who;
  else
    raise exception 'Unknown kind of post';
  end if;
  if t is null then raise exception 'This post is gone'; end if;
  update public.reports set status = 'removed', decided_by = (select auth.uid()), decided_at = now()
    where status = 'open' and kind = p_kind and ref = p_id::text;
  perform public._log('removed_post', p_kind, p_id::text, t, 'by ' || public._name(who));
end $$;

-- ------------------------------------------------------------------ admins

create or replace function public.admin_list()
returns table (user_id uuid, name text, username text, email text, role text, added_by text, added_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._admin();
  return query
    select a.user_id, public._name(a.user_id), p.username, u.email::text, a.role,
      case when a.added_by is null then null else public._name(a.added_by) end, a.added_at
    from public.app_admins a join auth.users u on u.id = a.user_id
    left join public.profiles p on p.id = a.user_id
    order by a.role = 'owner' desc, a.added_at;
end $$;

-- any admin adds an admin by email (or @username); the account must exist
create or replace function public.admin_add(p_who text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._admin(); w text := lower(trim(coalesce(p_who, ''))); target uuid;
begin
  if w like '%@%.%' and w not like '@%' then
    select id into target from auth.users where lower(email) = w;
  else
    select id into target from public.profiles where username = ltrim(w, '@');
  end if;
  if target is null then raise exception 'No Petlee account with this email or username'; end if;
  if exists (select 1 from public.app_admins where user_id = target) then raise exception 'They are already an admin'; end if;
  if public._suspended(target) then raise exception 'Lift their suspension first'; end if;
  insert into public.app_admins (user_id, role, added_by) values (target, 'admin', me);
  perform public._log('added_admin', 'user', target::text, public._name(target));
end $$;

-- only the owner removes admins; the owner can't be removed
create or replace function public.admin_remove(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public._owner();
  if exists (select 1 from public.app_admins where user_id = p_user and role = 'owner') then raise exception 'The owner can''t be removed'; end if;
  delete from public.app_admins where user_id = p_user;
  if not found then raise exception 'They are not an admin'; end if;
  perform public._log('removed_admin', 'user', p_user::text, public._name(p_user));
end $$;

-- ------------------------------------------------------------------ reports: timed suspensions, logged

create or replace function public.admin_reports(p_open boolean)
returns table (
  id uuid, kind text, ref text, reason text, note text, snapshot text, created_at timestamptz,
  status text, decided_at timestamptz,
  reporter_id uuid, reporter_name text, reporter_username text,
  user_id uuid, user_name text, user_username text, user_reports bigint, user_suspended boolean
) language plpgsql stable security definer set search_path = '' as $$
begin
  perform public._admin();
  return query
    select r.id, r.kind, r.ref, r.reason, r.note, r.snapshot, r.created_at, r.status, r.decided_at,
      r.reporter_id, coalesce(rp.name, ''), rp.username,
      r.reported_user, coalesce(up.name, ''), up.username,
      (select count(*) from public.reports x where r.reported_user is not null and x.reported_user = r.reported_user),
      public._suspended(r.reported_user)
    from public.reports r
    left join public.profiles rp on rp.id = r.reporter_id
    left join public.profiles up on up.id = r.reported_user
    where (p_open and r.status = 'open') or (not p_open and r.status <> 'open')
    order by r.created_at desc
    limit 200;
end $$;

drop function public.admin_decide(uuid, text, text);
create function public.admin_decide(p_report uuid, p_action text, p_reason text default '', p_days int default null)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._admin(); r public.reports; ok_id boolean;
begin
  select * into r from public.reports where id = p_report;
  if r.id is null then raise exception 'This report is gone'; end if;
  ok_id := r.ref ~ '^[0-9a-f-]{36}$';
  if p_action = 'dismiss' then
    update public.reports set status = 'dismissed', decided_by = me, decided_at = now() where id = r.id;
    perform public._log('dismissed_report', 'user', r.reported_user::text, coalesce(public._name(r.reported_user), ''), r.reason);
  elsif p_action = 'remove' then
    if not ok_id then raise exception 'This can''t be removed from here'; end if;
    case r.kind
      when 'message' then update public.messages set deleted = true, body = '', photo = null where id = r.ref::uuid;
      when 'lost' then delete from public.lost_found where id = r.ref::uuid;
      when 'breed' then delete from public.breed_listings where id = r.ref::uuid;
      when 'group' then delete from public.chats where id = r.ref::uuid and kind = 'group';
      else raise exception 'This can''t be removed from here';
    end case;
    update public.reports set status = 'removed', decided_by = me, decided_at = now()
      where id = r.id or (status = 'open' and kind = r.kind and ref = r.ref);
    perform public._log('removed_' || r.kind, r.kind, r.ref, coalesce(public._name(r.reported_user), ''), r.reason);
  elsif p_action = 'suspend' then
    if r.reported_user is null then raise exception 'No person is linked to this report'; end if;
    perform public.admin_suspend(r.reported_user, coalesce(nullif(p_reason, ''), r.reason), p_days);
    update public.reports set status = 'suspended', decided_by = me, decided_at = now() where id = r.id;
  elsif p_action = 'unsuspend' then
    perform public.admin_unsuspend(r.reported_user);
  else
    raise exception 'Unknown decision';
  end if;
end $$;

-- ------------------------------------------------------------------ who may call what

do $$
declare f text;
begin
  foreach f in array array[
    'admin_log_list(int)', 'admin_stats()', 'admin_find_people(text, text)', 'admin_person(uuid)',
    'admin_person_messages(uuid)', 'admin_suspend(uuid, text, int)', 'admin_unsuspend(uuid)',
    'admin_communities(text)', 'admin_community_groups(uuid)', 'admin_delete_community(uuid)', 'admin_delete_group(uuid)',
    'admin_posts(text)', 'admin_remove_post(text, uuid)', 'admin_list()', 'admin_add(text)', 'admin_remove(uuid)',
    'admin_reports(boolean)', 'admin_decide(uuid, text, text, int)'
  ] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
