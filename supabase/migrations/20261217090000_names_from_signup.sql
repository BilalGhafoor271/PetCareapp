-- Names: someone who signed up but never opened Chats has no chat profile yet, so the admin
-- portal showed "No name". Their name is in the account itself (typed at sign-up), so use that
-- when the profile has none: in the admin portal and everywhere a name is shown (_name).

create or replace function public._real_name(p_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(
    nullif(trim((select name from public.profiles where id = p_user)), ''),
    nullif(trim((select raw_user_meta_data ->> 'name' from auth.users where id = p_user)), ''),
    '');
$$;
revoke all on function public._real_name(uuid) from public, anon, authenticated;

create or replace function public._name(p_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce(nullif(public._real_name(p_user), ''), 'Someone');
$$;

create or replace function public.admin_find_people(p_q text default '', p_filter text default 'all')
returns table (id uuid, name text, username text, email text, joined timestamptz, last_seen timestamptz,
  reports bigint, suspended boolean, suspended_until timestamptz, role text)
language plpgsql stable security definer set search_path = '' as $$
declare q text := lower(trim(coalesce(p_q, '')));
begin
  perform public._admin();
  q := ltrim(q, '@');
  return query
    select u.id, public._real_name(u.id), p.username, u.email::text, u.created_at, u.last_sign_in_at,
      (select count(*) from public.reports r where r.reported_user = u.id),
      public._suspended(u.id),
      (select s.until from public.suspended_users s where s.user_id = u.id),
      (select a.role from public.app_admins a where a.user_id = u.id)
    from auth.users u left join public.profiles p on p.id = u.id
    where (q = '' or lower(public._real_name(u.id)) like '%' || q || '%' or coalesce(p.username, '') like '%' || q || '%' or lower(u.email) like '%' || q || '%')
      and (coalesce(p_filter, 'all') = 'all'
        or (p_filter = 'reported' and exists (select 1 from public.reports r where r.reported_user = u.id))
        or (p_filter = 'suspended' and public._suspended(u.id))
        or (p_filter = 'admins' and exists (select 1 from public.app_admins a where a.user_id = u.id)))
    order by u.created_at desc
    limit 100;
end $$;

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
    'id', u.id, 'name', public._real_name(u.id), 'username', p.username, 'email', u.email,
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
