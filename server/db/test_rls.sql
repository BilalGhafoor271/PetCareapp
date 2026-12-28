-- Security check for the plain-Postgres setup. Connect as petlee_api (the API's login) and run:
--   psql -v ON_ERROR_STOP=1 -U petlee_api -d petlee -f server/db/test_rls.sql
-- It switches between three made-up users exactly as the API does, checks what each can see and do,
-- and rolls everything back (nothing is left in the database). Any failed check stops with an error.
\set QUIET on
begin;

-- three users: A owns pets, B is invited for Milo only, C is a stranger
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-4000-8000-00000000000a', 'a@rls.test'),
  ('bbbbbbbb-0000-4000-8000-00000000000b', 'b@rls.test'),
  ('cccccccc-0000-4000-8000-00000000000c', 'c@rls.test');

\set A 'set local role authenticated; select set_config(''request.jwt.claims'', ''{"sub":"aaaaaaaa-0000-4000-8000-00000000000a","email":"a@rls.test","role":"authenticated"}'', true) \\g /dev/null'
\set B 'set local role authenticated; select set_config(''request.jwt.claims'', ''{"sub":"bbbbbbbb-0000-4000-8000-00000000000b","email":"b@rls.test","role":"authenticated"}'', true) \\g /dev/null'
\set C 'set local role authenticated; select set_config(''request.jwt.claims'', ''{"sub":"cccccccc-0000-4000-8000-00000000000c","email":"c@rls.test","role":"authenticated"}'', true) \\g /dev/null'
\set ANON 'set local role anon; select set_config(''request.jwt.claims'', '''', true) \\g /dev/null'

-- 1. own data: A saves, B and anon see nothing, B cannot write into A's data
:A
insert into public.user_stores (store_key, data) values ('pets', '{"pets":[]}');
do $$ begin if (select count(*) from public.user_stores) <> 1 then raise exception 'A should see own store'; end if; end $$;
:B
do $$ begin if (select count(*) from public.user_stores) <> 0 then raise exception 'B must not see A''s store'; end if; end $$;
do $$ begin
  insert into public.user_stores (user_id, store_key, data) values ('aaaaaaaa-0000-4000-8000-00000000000a', 'money', '{}');
  raise exception 'B wrote into A''s data';
exception when insufficient_privilege then null; end $$;
:ANON
do $$ begin
  if (select count(*) from public.user_stores) <> 0 then raise exception 'anon must see nothing'; end if;
exception when insufficient_privilege then null; end $$;

-- 2. pet sharing: A invites B for Milo, B accepts
:A
select (public.invite_carer('b@rls.test', array['p_milo']) ->> 'id') as invite_id \gset
insert into public.shared_pets (pet_id, data) values ('p_milo', '{"name":"Milo"}'), ('p_luna', '{"name":"Luna"}');
:B
select public.answer_invite(:'invite_id', true) \g /dev/null
do $$ begin
  if (select array_agg(pet_id) from public.shared_pets) is distinct from array['p_milo'] then raise exception 'B should see Milo only'; end if;
end $$;
insert into public.pet_actions (owner_id, pet_id, kind, data) values ('aaaaaaaa-0000-4000-8000-00000000000a', 'p_milo', 'care', '{"task":"walk"}');
do $$ begin
  insert into public.pet_actions (owner_id, pet_id, kind) values ('aaaaaaaa-0000-4000-8000-00000000000a', 'p_luna', 'care');
  raise exception 'B logged care for Luna';
exception when insufficient_privilege then null; end $$;
do $$ declare n int; begin
  update public.pet_actions set applied = true; get diagnostics n = row_count;
  if n <> 0 then raise exception 'B marked an action applied'; end if;
exception when insufficient_privilege then null; end $$;
:C
do $$ begin
  if (select count(*) from public.shared_pets) <> 0 then raise exception 'C must see no shared pets'; end if;
  if (select count(*) from public.pet_actions) <> 0 then raise exception 'C must see no actions'; end if;
end $$;

-- 3. storage rules: A adds a lost-pet photo in A's folder; B cannot add into A's folder
:A
insert into storage.objects (bucket_id, name, owner) values ('lost-photos', 'aaaaaaaa-0000-4000-8000-00000000000a/1.jpg', 'aaaaaaaa-0000-4000-8000-00000000000a');
:B
do $$ begin
  insert into storage.objects (bucket_id, name, owner) values ('lost-photos', 'aaaaaaaa-0000-4000-8000-00000000000a/2.jpg', 'bbbbbbbb-0000-4000-8000-00000000000b');
  raise exception 'B added a photo in A''s folder';
exception when insufficient_privilege then null; end $$;
do $$ begin if (select count(*) from storage.objects where bucket_id = 'lost-photos') <> 1 then raise exception 'signed-in users should see lost-pet photos'; end if; end $$;
:ANON
do $$ begin if (select count(*) from storage.objects where bucket_id = 'lost-photos') <> 0 then raise exception 'anon must not see lost-pet photos'; end if; end $$;

-- 4. the API login itself (no role switched) cannot read app data
reset role;
do $$ begin
  perform 1 from public.user_stores;
  raise exception 'petlee_api read user_stores without a user';
exception when insufficient_privilege then null; end $$;

rollback;
\echo 'RLS checks passed'
