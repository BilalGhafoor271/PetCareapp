-- Login: tell a wrong password apart from an email with no account. Supabase answers both with
-- "invalid credentials", so after a failed login the app asks this whether the email has an
-- account and shows "Wrong password" or "No account with this email". It only answers yes or no
-- for one exact email (lower-cased), and only after a failed login in the app.
create or replace function public.email_registered(p_email text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from auth.users where lower(email) = lower(trim(p_email)));
$$;

revoke all on function public.email_registered(text) from public;
grant execute on function public.email_registered(text) to anon, authenticated;
