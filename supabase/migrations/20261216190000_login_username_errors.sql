-- Logging in with a @username now says which part was wrong: no account with that username, or
-- a wrong password (like logging in with an email already does). Usernames are public (people
-- search for each other by them), so this reveals nothing new. The email still only comes back
-- with the right password. Answers: {"email": "..."} or {"error": "no_user" | "wrong_password"}.

drop function public.login_email(text, text);

create function public.login_email(p_username text, p_password text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  u text := lower(ltrim(trim(p_username), '@'));
  a public.login_attempts;
  mail text;
  hash text;
begin
  if u !~ '^[a-z0-9_.]{3,20}$' then return jsonb_build_object('error', 'no_user'); end if;
  select * into a from public.login_attempts where username = u;
  if a.locked_until is not null and a.locked_until > now() then
    raise exception 'Too many tries. Wait 15 minutes, or log in with your email.';
  end if;
  select au.email, au.encrypted_password into mail, hash
    from public.profiles p join auth.users au on au.id = p.id
    where p.username = u;
  if mail is null then return jsonb_build_object('error', 'no_user'); end if;
  if coalesce(p_password, '') <> '' and hash is not null and hash = extensions.crypt(p_password, hash) then
    delete from public.login_attempts where username = u;
    return jsonb_build_object('email', mail);
  end if;
  -- wrong password: count it (a fresh count after 15 quiet minutes); 5 in a row lock the username
  insert into public.login_attempts as t (username, fails, first_fail) values (u, 1, now())
  on conflict (username) do update set
    fails = case when t.first_fail < now() - interval '15 minutes' then 1 else t.fails + 1 end,
    first_fail = case when t.first_fail < now() - interval '15 minutes' then now() else t.first_fail end,
    locked_until = case when t.first_fail >= now() - interval '15 minutes' and t.fails + 1 >= 5 then now() + interval '15 minutes' else null end;
  return jsonb_build_object('error', 'wrong_password');
end $$;
revoke all on function public.login_email(text, text) from public;
grant execute on function public.login_email(text, text) to anon, authenticated;
