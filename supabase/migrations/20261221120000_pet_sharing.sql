-- Sharing pets with carers (Settings → Family and carers).
--   * an owner invites someone by email to help care for all their pets (now and future) or chosen pets
--   * the invite shows in the app of whoever signs in with that email; they accept or decline
--   * the owner's phone publishes a copy of each shared pet (shared_pets); only that pet's carers can read it
--   * carers never change the owner's data: they add care actions (pet_actions: a meal ticked, a dose
--     given, a check-in), which the owner's phone applies to its records and publishes again
--   * either side can end a share at any time; access stops at once

-- ------------------------------------------------------------------ invites and shares

create table public.pet_invites (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  email text not null check (email = lower(email) and email ~ '^[^@\s]{1,64}@[^@\s]{1,190}\.[^@\s]{1,24}$'),
  carer_id uuid references auth.users (id) on delete cascade, -- set when accepted
  pet_ids text[] check (pet_ids is null or cardinality(pet_ids) between 1 and 50), -- null: all pets
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'removed')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  mailed_at timestamptz
);
-- one open invite or share per owner and email
create unique index pet_invites_open on public.pet_invites (owner_id, email) where status in ('pending', 'accepted');
create index pet_invites_email on public.pet_invites (email) where status = 'pending';
create index pet_invites_carer on public.pet_invites (carer_id) where status = 'accepted';

alter table public.pet_invites enable row level security;
-- reads only; every change goes through the functions below
create policy "Own invites: read" on public.pet_invites for select to authenticated using (
  owner_id = (select auth.uid())
  or carer_id = (select auth.uid())
  or (status = 'pending' and email = lower(coalesce((select auth.email()), '')))
);
revoke all on public.pet_invites from anon;
grant select on public.pet_invites to authenticated;

-- May the signed-in person care for this owner's pet?
create or replace function public._can_care(p_owner uuid, p_pet text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.pet_invites i
    where i.owner_id = p_owner and i.carer_id = (select auth.uid()) and i.status = 'accepted'
      and (i.pet_ids is null or p_pet = any (i.pet_ids))
  );
$$;
revoke all on function public._can_care(uuid, text) from public, anon;
grant execute on function public._can_care(uuid, text) to authenticated;

-- the same for a photo path ({owner id}/{pet id}.jpg), compared as text so no other path can fail a cast
create or replace function public._can_care_path(p_owner text, p_pet text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.pet_invites i
    where i.owner_id::text = p_owner and i.carer_id = (select auth.uid()) and i.status = 'accepted'
      and (i.pet_ids is null or p_pet = any (i.pet_ids))
  );
$$;
revoke all on function public._can_care_path(text, text) from public, anon;
grant execute on function public._can_care_path(text, text) to authenticated;

-- ------------------------------------------------------------------ the shared pets (the owner's copy)

create table public.shared_pets (
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  pet_id text not null check (char_length(pet_id) between 1 and 80),
  data jsonb not null check (octet_length(data::text) < 600000),
  updated_at timestamptz not null default now(),
  primary key (owner_id, pet_id)
);
alter table public.shared_pets enable row level security;
create policy "Shared pets: owner and carers read" on public.shared_pets for select to authenticated
  using (owner_id = (select auth.uid()) or public._can_care(owner_id, pet_id));
create policy "Shared pets: owner adds" on public.shared_pets for insert to authenticated with check (owner_id = (select auth.uid()));
create policy "Shared pets: owner changes" on public.shared_pets for update to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy "Shared pets: owner removes" on public.shared_pets for delete to authenticated using (owner_id = (select auth.uid()));
revoke all on public.shared_pets from anon;
grant select, insert, update, delete on public.shared_pets to authenticated;

-- ------------------------------------------------------------------ care done by carers

create table public.pet_actions (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  pet_id text not null check (char_length(pet_id) between 1 and 80),
  by_user uuid not null default auth.uid() references auth.users (id) on delete cascade,
  by_name text not null default '',
  kind text not null check (kind in ('care', 'dose', 'checkin', 'event', 'weight', 'note', 'reminder')),
  data jsonb not null default '{}' check (octet_length(data::text) < 20000),
  at timestamptz not null default now(),
  applied boolean not null default false
);
create index pet_actions_owner on public.pet_actions (owner_id, applied, at);
create index pet_actions_pet on public.pet_actions (owner_id, pet_id, at);

alter table public.pet_actions enable row level security;
create policy "Care actions: owner and carers read" on public.pet_actions for select to authenticated
  using (owner_id = (select auth.uid()) or public._can_care(owner_id, pet_id));
create policy "Care actions: carers add" on public.pet_actions for insert to authenticated
  with check (by_user = (select auth.uid()) and applied = false and public._can_care(owner_id, pet_id));
revoke all on public.pet_actions from anon;
grant select, insert on public.pet_actions to authenticated;

-- the name comes from the person's profile (not from the phone), and a carer can't flood the owner
create or replace function public._pet_action_stamp()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.by_user := (select auth.uid());
  new.by_name := public._name(new.by_user);
  new.applied := false;
  if new.at > now() + interval '10 minutes' then new.at := now(); end if;
  if (select count(*) from public.pet_actions a where a.by_user = new.by_user and a.at > now() - interval '1 hour') >= 300 then
    raise exception 'Too many care updates. Try again later.';
  end if;
  return new;
end $$;
revoke all on function public._pet_action_stamp() from public, anon, authenticated;
create trigger pet_actions_stamp before insert on public.pet_actions for each row execute function public._pet_action_stamp();

-- The owner's phone has applied these: mark them, and forget applied ones older than 30 days.
create or replace function public.mark_actions_applied(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  update public.pet_actions set applied = true where owner_id = me and id = any (p_ids);
  delete from public.pet_actions where owner_id = me and applied and at < now() - interval '30 days';
end $$;
revoke all on function public.mark_actions_applied(uuid[]) from public, anon;
grant execute on function public.mark_actions_applied(uuid[]) to authenticated;

-- ------------------------------------------------------------------ invite, answer, change, end

create or replace function public._invite_json(i public.pet_invites)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', i.id, 'owner_id', i.owner_id, 'owner_name', public._name(i.owner_id), 'email', i.email,
    'carer_id', i.carer_id, 'carer_name', case when i.carer_id is null then null else public._name(i.carer_id) end,
    'pet_ids', i.pet_ids, 'status', i.status, 'created_at', i.created_at, 'answered_at', i.answered_at);
$$;
revoke all on function public._invite_json(public.pet_invites) from public, anon, authenticated;

-- Invite (or change the pets of an open invite to) this email. Says nothing about whether it has an account.
create or replace function public.invite_carer(p_email text, p_pet_ids text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public._me();
  e text := lower(trim(coalesce(p_email, '')));
  pets text[] := case when p_pet_ids is null or cardinality(p_pet_ids) = 0 then null else p_pet_ids end;
  row public.pet_invites;
begin
  if e !~ '^[^@\s]{1,64}@[^@\s]{1,190}\.[^@\s]{1,24}$' then raise exception 'That email doesn''t look right'; end if;
  if e = lower(coalesce((select auth.email()), '')) then raise exception 'That''s your own email'; end if;
  select * into row from public.pet_invites where owner_id = me and email = e and status in ('pending', 'accepted');
  if found then
    update public.pet_invites set pet_ids = pets where id = row.id returning * into row;
    return public._invite_json(row);
  end if;
  if (select count(*) from public.pet_invites where owner_id = me and status in ('pending', 'accepted')) >= 10 then
    raise exception 'You can share with up to 10 people. Remove someone first.';
  end if;
  if (select count(*) from public.pet_invites where owner_id = me and created_at > now() - interval '1 day') >= 30 then
    raise exception 'Too many invites today. Try again tomorrow.';
  end if;
  insert into public.pet_invites (owner_id, email, pet_ids) values (me, e, pets) returning * into row;
  return public._invite_json(row);
end $$;
revoke all on function public.invite_carer(text, text[]) from public, anon;
grant execute on function public.invite_carer(text, text[]) to authenticated;

-- Accept or decline an invite sent to my email.
create or replace function public.answer_invite(p_id uuid, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public._me();
  row public.pet_invites;
begin
  select * into row from public.pet_invites
  where id = p_id and status = 'pending' and email = lower(coalesce((select auth.email()), '')) and owner_id <> me;
  if not found then raise exception 'This invite is no longer open'; end if;
  update public.pet_invites
  set status = case when p_accept then 'accepted' else 'declined' end,
      carer_id = case when p_accept then me else null end,
      answered_at = now()
  where id = p_id returning * into row;
  return public._invite_json(row);
end $$;
revoke all on function public.answer_invite(uuid, boolean) from public, anon;
grant execute on function public.answer_invite(uuid, boolean) to authenticated;

-- The owner takes back an invite or a share, or the carer stops caring.
create or replace function public.remove_share(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public._me();
begin
  update public.pet_invites set status = 'removed', answered_at = now()
  where id = p_id and status in ('pending', 'accepted') and (owner_id = me or carer_id = me);
  if not found then raise exception 'This share is no longer open'; end if;
end $$;
revoke all on function public.remove_share(uuid) from public, anon;
grant execute on function public.remove_share(uuid) to authenticated;

-- The owner changes which pets a share covers (null or empty: all pets).
create or replace function public.change_share_pets(p_id uuid, p_pet_ids text[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public._me();
  row public.pet_invites;
begin
  update public.pet_invites
  set pet_ids = case when p_pet_ids is null or cardinality(p_pet_ids) = 0 then null else p_pet_ids end
  where id = p_id and owner_id = me and status in ('pending', 'accepted') returning * into row;
  if not found then raise exception 'This share is no longer open'; end if;
  return public._invite_json(row);
end $$;
revoke all on function public.change_share_pets(uuid, text[]) from public, anon;
grant execute on function public.change_share_pets(uuid, text[]) to authenticated;

-- Everything for the Family and carers screen: what I share ('given') and what is shared with me ('received').
create or replace function public.my_shares()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'given', coalesce((select jsonb_agg(public._invite_json(i) order by i.created_at)
                       from public.pet_invites i where i.owner_id = (select auth.uid()) and i.status in ('pending', 'accepted')), '[]'),
    'received', coalesce((select jsonb_agg(public._invite_json(i) order by i.created_at)
                          from public.pet_invites i
                          where i.owner_id <> (select auth.uid())
                            and ((i.status = 'accepted' and i.carer_id = (select auth.uid()))
                              or (i.status = 'pending' and i.email = lower(coalesce((select auth.email()), ''))))), '[]'));
$$;
revoke all on function public.my_shares() from public, anon;
grant execute on function public.my_shares() to authenticated;

-- What the invite email needs (the invite-carer function, as the owner): only for the owner's own
-- pending invite, at most once every 10 minutes. Pet names come from the owner's own saved pets.
create or replace function public.invite_mail(p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public._me();
  row public.pet_invites;
  names text[];
begin
  select * into row from public.pet_invites where id = p_id and owner_id = me and status = 'pending';
  if not found then raise exception 'No such invite'; end if;
  if row.mailed_at > now() - interval '10 minutes' then raise exception 'Already sent. Try again in a few minutes.'; end if;
  update public.pet_invites set mailed_at = now() where id = row.id;
  select array_agg(p->>'name') into names
    from public.user_stores s, jsonb_array_elements(coalesce(s.data->'pets', '[]'::jsonb)) p
    where s.user_id = me and s.store_key = 'pets' and (row.pet_ids is null or p->>'id' = any(row.pet_ids));
  return jsonb_build_object('email', row.email, 'owner_name', public._name(me), 'pets', coalesce(to_jsonb(names), '[]'::jsonb));
end $$;
revoke all on function public.invite_mail(uuid) from public, anon;
grant execute on function public.invite_mail(uuid) to authenticated;

-- ------------------------------------------------------------------ photos of shared pets

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pet-photos', 'pet-photos', false, 3145728, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

-- {owner id}/{pet id}.jpg: the owner, and that pet's carers
create policy "Pet photos: owner and carers see" on storage.objects for select to authenticated using (
  bucket_id = 'pet-photos' and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or public._can_care_path((storage.foldername(name))[1], split_part(storage.filename(name), '.', 1))
  )
);
create policy "Pet photos: owner adds" on storage.objects for insert to authenticated
  with check (bucket_id = 'pet-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Pet photos: owner replaces" on storage.objects for update to authenticated
  using (bucket_id = 'pet-photos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'pet-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Pet photos: owner removes" on storage.objects for delete to authenticated
  using (bucket_id = 'pet-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
