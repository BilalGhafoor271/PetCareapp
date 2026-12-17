-- Mute a chat, like WhatsApp: for 8 hours, a week or always. Kept in its own table (not in
-- chat_members, which other members can read) so nobody can see who muted them.
create table public.chat_mutes (
  user_id uuid not null references auth.users (id) on delete cascade,
  chat_id uuid not null references public.chats (id) on delete cascade,
  until timestamptz, -- null: muted until turned back on
  primary key (user_id, chat_id)
);
alter table public.chat_mutes enable row level security;
-- no policies: only the functions below read and write it

-- p_hours: null unmutes, 0 or less mutes until turned back on, otherwise mutes for that many hours
create or replace function public.mute_chat(p_chat uuid, p_hours int)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  if not exists (select 1 from public.chat_members where chat_id = p_chat and user_id = me) then
    raise exception 'Chat not found';
  end if;
  if p_hours is null then
    delete from public.chat_mutes where user_id = me and chat_id = p_chat;
  else
    insert into public.chat_mutes (user_id, chat_id, until)
    values (me, p_chat, case when p_hours <= 0 then null else now() + make_interval(hours => least(p_hours, 24 * 366)) end)
    on conflict (user_id, chat_id) do update set until = excluded.until;
  end if;
end $$;

-- the caller's muted chats that are still muted (until null: always)
create or replace function public.my_mutes()
returns table (chat_id uuid, until timestamptz) language sql stable security definer set search_path = '' as $$
  select m.chat_id, m.until from public.chat_mutes m
  where m.user_id = public._me() and (m.until is null or m.until > now());
$$;

revoke all on function public.mute_chat(uuid, int) from public, anon;
revoke all on function public.my_mutes() from public, anon;
grant execute on function public.mute_chat(uuid, int) to authenticated;
grant execute on function public.my_mutes() to authenticated;
