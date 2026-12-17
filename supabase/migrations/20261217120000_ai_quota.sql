-- Ask Petlee (Claude) usage: how many messages each person sent per day, so one account can't run
-- up the bill. The Edge Function takes one message from the quota before calling Claude.
create table public.ai_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  messages int not null default 0,
  input_tokens bigint not null default 0,
  output_tokens bigint not null default 0,
  primary key (user_id, day)
);
alter table public.ai_usage enable row level security; -- no policies: only through the functions below

-- Takes one message from today's quota (UTC day). Returns how many are left after this one, or -1
-- when the limit was already reached (nothing is taken then).
create or replace function public.ai_take(p_limit int)
returns int language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); n int;
begin
  if me is null then raise exception 'Sign in to use Ask Petlee'; end if;
  insert into public.ai_usage (user_id, day, messages) values (me, (now() at time zone 'utc')::date, 1)
    on conflict (user_id, day) do update set messages = public.ai_usage.messages + 1
    where public.ai_usage.messages < greatest(p_limit, 1)
    returning messages into n;
  if n is null then return -1; end if;
  return greatest(p_limit, 1) - n;
end $$;

-- Gives one message back (Claude failed, so it shouldn't count), and records the tokens used.
create or replace function public.ai_done(p_ok boolean, p_in int, p_out int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.ai_usage set
    messages = case when p_ok then messages else greatest(messages - 1, 0) end,
    input_tokens = input_tokens + greatest(coalesce(p_in, 0), 0),
    output_tokens = output_tokens + greatest(coalesce(p_out, 0), 0)
  where user_id = auth.uid() and day = (now() at time zone 'utc')::date;
end $$;

-- Messages used today (for "12 of 30 left").
create or replace function public.ai_used_today()
returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select messages from public.ai_usage where user_id = auth.uid() and day = (now() at time zone 'utc')::date), 0);
$$;

revoke all on function public.ai_take(int), public.ai_done(boolean, int, int), public.ai_used_today() from public, anon;
grant execute on function public.ai_take(int), public.ai_done(boolean, int, int), public.ai_used_today() to authenticated;
