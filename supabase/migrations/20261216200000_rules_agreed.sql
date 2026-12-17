-- The community rules are agreed to once per account (before the first message or post after
-- signing up), saved here so they are not asked again after logging in, or on another phone.

alter table public.profiles add column rules_agreed_at timestamptz;

create or replace function public.agree_rules()
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  insert into public.profiles (id, rules_agreed_at) values (me, now())
    on conflict (id) do update set rules_agreed_at = coalesce(public.profiles.rules_agreed_at, now());
end $$;
revoke all on function public.agree_rules() from public, anon;
grant execute on function public.agree_rules() to authenticated;
