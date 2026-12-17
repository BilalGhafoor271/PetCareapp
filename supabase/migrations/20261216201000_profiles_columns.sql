-- People may write only their name and picture to their own profile. The @username (chosen once,
-- set_username) and the rules agreement (agree_rules) change only through those functions, so
-- nobody can rename themselves by writing to the table directly.

revoke insert, update on public.profiles from authenticated;
grant insert (id, name, avatar_id, updated_at) on public.profiles to authenticated;
grant update (id, name, avatar_id, updated_at) on public.profiles to authenticated; -- upsert also sets id
