-- Lost & found: a report can have a real photo, and remembers the pet's avatar.
--
-- photo:     the uploaded photo in the private `lost-photos` bucket, '<user id>/<report id>.jpg'
--            (always in the poster's own folder).
-- avatar_id: the avatar shown when there is no photo: the lost pet's own avatar from its home page,
--            or for a found pet one of that kind (an id from public.avatars, e.g. 'milo').

alter table public.lost_found
  add column if not exists photo text,
  add column if not exists avatar_id text;

alter table public.lost_found
  add constraint lost_found_photo_own_folder
    check (photo is null or photo ~ ('^' || user_id::text || '/[0-9a-f-]{36}\.(jpg|png)$')),
  add constraint lost_found_avatar_id_format
    check (avatar_id is null or avatar_id ~ '^[a-z0-9_]{1,40}$');

-- The photos: only signed-in users can see them; each user adds and removes only their own.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('lost-photos', 'lost-photos', false, 3145728, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

create policy "Signed in: see lost and found photos"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'lost-photos');

create policy "Own lost and found photo: add"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'lost-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "Own lost and found photo: remove"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'lost-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- replacing an own photo (a retried upload)
create policy "Own lost and found photo: replace"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'lost-photos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'lost-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
