-- A person's messages in the admin portal come in pages (newest first): 20 at a time, older ones
-- on request, so a long chat history doesn't load all at once. Only the first page is logged.
drop function public.admin_person_messages(uuid);

create function public.admin_person_messages(p_user uuid, p_before timestamptz default null, p_limit int default 20)
returns table (id uuid, chat_name text, body text, photo text, deleted boolean, created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  perform public._admin();
  if p_before is null then
    perform public._log('viewed_messages', 'user', p_user::text, public._name(p_user));
  end if;
  return query
    select m.id,
      case when c.kind = 'dm' then 'Direct chat' else coalesce(cm.name, '') || ' › ' || case when c.kind = 'announce' then 'Announcements' else c.name end end,
      m.body, m.photo, m.deleted, m.created_at
    from public.messages m join public.chats c on c.id = m.chat_id
    left join public.communities cm on cm.id = c.community_id
    where m.user_id = p_user and m.kind = 'text' and (p_before is null or m.created_at < p_before)
    order by m.created_at desc limit least(greatest(coalesce(p_limit, 20), 1), 100);
end $$;
revoke all on function public.admin_person_messages(uuid, timestamptz, int) from public, anon;
grant execute on function public.admin_person_messages(uuid, timestamptz, int) to authenticated;
