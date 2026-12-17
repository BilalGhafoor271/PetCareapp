-- Log in with a @username as well as with the email. Supabase signs in by email, so the app first
-- asks for the email behind a username. It only gets it back with the right password, so a
-- username never reveals anyone's email. Five wrong passwords in 15 minutes lock that username
-- for 15 minutes (logging in with the email still works, with Supabase's own limits).

create table public.login_attempts (
  username text primary key,
  fails int not null default 0,
  first_fail timestamptz not null default now(),
  locked_until timestamptz
);
alter table public.login_attempts enable row level security; -- no policies: only the function below

create or replace function public.login_email(p_username text, p_password text)
returns text language plpgsql volatile security definer set search_path = '' as $$
declare
  u text := lower(ltrim(trim(p_username), '@'));
  a public.login_attempts;
  mail text;
  hash text;
begin
  if u !~ '^[a-z0-9_.]{3,20}$' or coalesce(p_password, '') = '' then return null; end if;
  select * into a from public.login_attempts where username = u;
  if a.locked_until is not null and a.locked_until > now() then
    raise exception 'Too many tries. Wait 15 minutes, or log in with your email.';
  end if;
  select au.email, au.encrypted_password into mail, hash
    from public.profiles p join auth.users au on au.id = p.id
    where p.username = u;
  if hash is not null and hash = extensions.crypt(p_password, hash) then
    delete from public.login_attempts where username = u;
    return mail;
  end if;
  -- wrong: count it (a fresh count after 15 quiet minutes)
  insert into public.login_attempts as t (username, fails, first_fail) values (u, 1, now())
  on conflict (username) do update set
    fails = case when t.first_fail < now() - interval '15 minutes' then 1 else t.fails + 1 end,
    first_fail = case when t.first_fail < now() - interval '15 minutes' then now() else t.first_fail end,
    locked_until = case when t.first_fail >= now() - interval '15 minutes' and t.fails + 1 >= 5 then now() + interval '15 minutes' else null end;
  return null;
end $$;
revoke all on function public.login_email(text, text) from public;
grant execute on function public.login_email(text, text) to anon, authenticated;
