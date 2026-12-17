-- Moderation: the Petlee team (app admins) see every report, with the messages around it, and
-- decide: dismiss it, remove the thing, or suspend the person. A suspended account can still
-- read, but can't send messages, start chats, make communities or post listings.
-- Also: a username is chosen once and can't be changed.

-- ------------------------------------------------------------------ usernames are permanent

create or replace function public.set_username(p_username text)
returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); u text := lower(trim(p_username)); cur text;
begin
  if me is null then raise exception 'Please log in again'; end if;
  if u !~ '^[a-z0-9_.]{3,20}$' then raise exception 'Use 3 to 20 letters, numbers, dots or underscores'; end if;
  select username into cur from public.profiles where id = me;
  if cur is not null then
    if cur = u then return u; end if;
    raise exception 'Your username is @% and can''t be changed', cur;
  end if;
  if exists (select 1 from public.profiles where username = u) then raise exception 'That username is taken. Try another one'; end if;
  insert into public.profiles (id, username) values (me, u)
    on conflict (id) do update set username = excluded.username, updated_at = now();
  return u;
end $$;
revoke all on function public.set_username(text) from public, anon;
grant execute on function public.set_username(text) to authenticated;

-- ------------------------------------------------------------------ admins and suspensions

-- Who is on the Petlee team. Added by hand (SQL editor); nobody can read or change it from the app.
create table public.app_admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  added_at timestamptz not null default now()
);
alter table public.app_admins enable row level security;

create table public.suspended_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  reason text not null default '' check (char_length(reason) <= 300),
  suspended_by uuid references auth.users (id) on delete set null,
  suspended_at timestamptz not null default now()
);
alter table public.suspended_users enable row level security;

create or replace function public.is_app_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.app_admins where user_id = (select auth.uid()));
$$;
revoke all on function public.is_app_admin() from public, anon;
grant execute on function public.is_app_admin() to authenticated;

create or replace function public.am_i_suspended()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.suspended_users where user_id = (select auth.uid()));
$$;
revoke all on function public.am_i_suspended() from public, anon;
grant execute on function public.am_i_suspended() to authenticated;

create or replace function public._admin()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  if not exists (select 1 from public.app_admins where user_id = me) then raise exception 'Only the Petlee team can do this'; end if;
  return me;
end $$;
revoke all on function public._admin() from public, anon, authenticated;

-- Suspended accounts can't add anything new (checked on every insert, whichever way it comes).
create or replace function public._not_suspended()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is not null
     and exists (select 1 from public.suspended_users where user_id = (select auth.uid()))
     and (tg_table_name <> 'messages' or to_jsonb(new) ->> 'kind' = 'text') then
    raise exception 'Your account is suspended for breaking the community rules';
  end if;
  return new;
end $$;
revoke all on function public._not_suspended() from public, anon, authenticated;

create trigger messages_not_suspended before insert on public.messages for each row execute function public._not_suspended();
create trigger chats_not_suspended before insert on public.chats for each row execute function public._not_suspended();
create trigger communities_not_suspended before insert on public.communities for each row execute function public._not_suspended();
create trigger lost_found_not_suspended before insert on public.lost_found for each row execute function public._not_suspended();
create trigger sightings_not_suspended before insert on public.lost_found_sightings for each row execute function public._not_suspended();
create trigger breed_not_suspended before insert on public.breed_listings for each row execute function public._not_suspended();

-- ------------------------------------------------------------------ reviewing reports

alter table public.reports
  add column status text not null default 'open' check (status in ('open', 'dismissed', 'removed', 'suspended')),
  add column decided_by uuid references auth.users (id) on delete set null,
  add column decided_at timestamptz;
create index reports_open on public.reports (status, created_at desc);
-- people only add open reports; the decision fields are for the team
drop policy "Own reports: add" on public.reports;
create policy "Own reports: add" on public.reports for insert to authenticated
  with check ((select auth.uid()) = reporter_id and status = 'open' and decided_by is null and decided_at is null);

-- Reports for the team: open ones (or decided ones), with who reported whom and how often.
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
      exists (select 1 from public.suspended_users s where s.user_id = r.reported_user)
    from public.reports r
    left join public.profiles rp on rp.id = r.reporter_id
    left join public.profiles up on up.id = r.reported_user
    where (p_open and r.status = 'open') or (not p_open and r.status <> 'open')
    order by r.created_at desc
    limit 200;
end $$;
revoke all on function public.admin_reports(boolean) from public, anon;
grant execute on function public.admin_reports(boolean) to authenticated;

-- What happened around a report: the messages near a reported message, the latest messages in a
-- reported group, or what a reported person said in chats they share with the reporter.
create or replace function public.admin_report_context(p_report uuid)
returns table (id uuid, user_id uuid, user_name text, body text, photo text, deleted boolean, created_at timestamptz, is_reported boolean)
language plpgsql stable security definer set search_path = '' as $$
declare r public.reports; msg public.messages;
begin
  perform public._admin();
  select * into r from public.reports where reports.id = p_report;
  if r.id is null then raise exception 'This report is gone'; end if;
  if r.kind = 'message' and r.ref ~ '^[0-9a-f-]{36}$' then
    select * into msg from public.messages where messages.id = r.ref::uuid;
    if msg.id is null then return; end if;
    return query
      select * from (
        (select m.id, m.user_id, public._name(m.user_id), m.body, m.photo, m.deleted, m.created_at, m.id = msg.id
          from public.messages m where m.chat_id = msg.chat_id and m.kind = 'text' and m.created_at <= msg.created_at
          order by m.created_at desc limit 12)
        union all
        (select m.id, m.user_id, public._name(m.user_id), m.body, m.photo, m.deleted, m.created_at, false
          from public.messages m where m.chat_id = msg.chat_id and m.kind = 'text' and m.created_at > msg.created_at
          order by m.created_at limit 6)
      ) t order by 7;
  elsif r.kind = 'group' and r.ref ~ '^[0-9a-f-]{36}$' then
    return query
      select * from (
        select m.id, m.user_id, public._name(m.user_id), m.body, m.photo, m.deleted, m.created_at, false
        from public.messages m where m.chat_id = r.ref::uuid and m.kind = 'text'
        order by m.created_at desc limit 20
      ) t order by 7;
  elsif r.reported_user is not null then
    return query
      select * from (
        select m.id, m.user_id, public._name(m.user_id), m.body, m.photo, m.deleted, m.created_at, m.user_id = r.reported_user
        from public.messages m
        where m.kind = 'text'
          and exists (select 1 from public.chat_members a where a.chat_id = m.chat_id and a.user_id = r.reported_user)
          and (r.reporter_id is null or exists (select 1 from public.chat_members b where b.chat_id = m.chat_id and b.user_id = r.reporter_id))
        order by m.created_at desc limit 25
      ) t order by 7;
  end if;
end $$;
revoke all on function public.admin_report_context(uuid) from public, anon;
grant execute on function public.admin_report_context(uuid) to authenticated;

-- The team's decision on a report:
--   dismiss    nothing wrong
--   remove     take the reported thing down (message, lost and found post, breeding listing, group)
--   suspend    suspend the reported person (closes their other open reports too)
--   unsuspend  lift a suspension
create or replace function public.admin_decide(p_report uuid, p_action text, p_reason text default '')
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._admin(); r public.reports; ok_id boolean;
begin
  select * into r from public.reports where id = p_report;
  if r.id is null then raise exception 'This report is gone'; end if;
  ok_id := r.ref ~ '^[0-9a-f-]{36}$';
  if p_action = 'dismiss' then
    update public.reports set status = 'dismissed', decided_by = me, decided_at = now() where id = r.id;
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
  elsif p_action = 'suspend' then
    if r.reported_user is null then raise exception 'No person is linked to this report'; end if;
    if r.reported_user = me then raise exception 'That''s you'; end if;
    insert into public.suspended_users (user_id, reason, suspended_by) values (r.reported_user, left(coalesce(p_reason, r.reason), 300), me)
      on conflict (user_id) do nothing;
    update public.reports set status = 'suspended', decided_by = me, decided_at = now()
      where id = r.id or (status = 'open' and reported_user = r.reported_user);
  elsif p_action = 'unsuspend' then
    delete from public.suspended_users where user_id = r.reported_user;
  else
    raise exception 'Unknown decision';
  end if;
end $$;
revoke all on function public.admin_decide(uuid, text, text) from public, anon;
grant execute on function public.admin_decide(uuid, text, text) to authenticated;
