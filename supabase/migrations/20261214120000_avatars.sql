-- Pet avatars: the cartoon pictures a pet can have. They are not bundled in the app: it downloads
-- this list and the pictures (public storage bucket `avatars`) after install, keeps them on the
-- phone, and checks for new ones each time it starts. Everyone can read them, also before
-- signing in; nobody can change them from the app (they are uploaded with the project's own
-- access, see app/supabase/avatars/README.md).

create table public.avatars (
  id text primary key check (id ~ '^[a-z0-9_]{1,40}$'),
  label text not null check (char_length(label) between 1 and 40),
  species text not null check (species in ('dog', 'cat', 'rabbit')),
  -- which way the pet in the picture looks: -1 left, 1 right, 0 at you (side-on pets are mirrored to face the way they walk)
  facing smallint not null default 0 check (facing between -1 and 1),
  -- the picture in the bucket; a changed picture gets a new name so phones download it again
  file text not null check (file ~ '^[a-z0-9_.-]{1,80}$'),
  sort integer not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.avatars enable row level security;

revoke all on public.avatars from anon, authenticated;
grant select on public.avatars to anon, authenticated;

create policy "Everyone can read the avatars that are in use"
  on public.avatars for select
  to anon, authenticated
  using (active);

-- the pictures: public, small images only
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 1048576, array['image/webp', 'image/png'])
on conflict (id) do update
  set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- the app downloads through the storage API, which needs read access to the bucket's files
create policy "Everyone can read the avatar pictures"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'avatars');

insert into public.avatars (id, label, species, facing, file, sort) values
  ('milo', 'Beagle pup', 'dog', 0, 'milo.webp', 0),
  ('biscuit', 'Beagle', 'dog', 0, 'biscuit.webp', 10),
  ('golden', 'Golden Retriever', 'dog', -1, 'golden.webp', 20),
  ('max', 'Yellow Lab', 'dog', 0, 'max.webp', 30),
  ('bruno', 'Chocolate Lab', 'dog', 0, 'bruno.webp', 40),
  ('shep', 'German Shepherd', 'dog', 0, 'shep.webp', 50),
  ('pumpkin', 'Terrier', 'dog', 0, 'pumpkin.webp', 60),
  ('dachshund', 'Dachshund', 'dog', -1, 'dachshund.webp', 70),
  ('husky', 'Husky', 'dog', 0, 'husky.webp', 80),
  ('corgi', 'Corgi', 'dog', 0, 'corgi.webp', 90),
  ('pug', 'Pug', 'dog', 0, 'pug.webp', 100),
  ('poodle', 'Poodle', 'dog', 0, 'poodle.webp', 110),
  ('shiba', 'Shiba Inu', 'dog', 0, 'shiba.webp', 120),
  ('dalmatian', 'Dalmatian', 'dog', 0, 'dalmatian.webp', 130),
  ('frenchie', 'French Bulldog', 'dog', 0, 'frenchie.webp', 140),
  ('pomeranian', 'Pomeranian', 'dog', 0, 'pomeranian.webp', 150),
  ('collie', 'Border Collie', 'dog', 0, 'collie.webp', 160),
  ('chihuahua', 'Chihuahua', 'dog', 0, 'chihuahua.webp', 170),
  ('miso', 'British Shorthair', 'cat', 0, 'miso.webp', 180),
  ('luna', 'Orange Tabby', 'cat', 0, 'luna.webp', 190),
  ('smokey', 'Black Cat', 'cat', 0, 'smokey.webp', 200),
  ('siamese', 'Siamese', 'cat', 0, 'siamese.webp', 210),
  ('persian', 'Persian', 'cat', 0, 'persian.webp', 220),
  ('mainecoon', 'Maine Coon', 'cat', 0, 'mainecoon.webp', 230),
  ('ragdoll', 'Ragdoll', 'cat', 0, 'ragdoll.webp', 240),
  ('bengal', 'Bengal', 'cat', 0, 'bengal.webp', 250),
  ('calico', 'Calico', 'cat', 0, 'calico.webp', 260),
  ('tuxedo', 'Tuxedo', 'cat', 0, 'tuxedo.webp', 270),
  ('scottishfold', 'Scottish Fold', 'cat', 0, 'scottishfold.webp', 280),
  ('russianblue', 'Russian Blue', 'cat', 0, 'russianblue.webp', 290),
  ('silvertabby', 'Silver Tabby', 'cat', 0, 'silvertabby.webp', 300),
  ('tortie', 'Tortoiseshell', 'cat', 0, 'tortie.webp', 310),
  ('abyssinian', 'Abyssinian', 'cat', 1, 'abyssinian.webp', 320),
  ('thumper', 'White Bunny', 'rabbit', 0, 'thumper.webp', 330),
  ('clover', 'Brown Bunny', 'rabbit', 0, 'clover.webp', 340),
  ('lop', 'Lop Bunny', 'rabbit', 0, 'lop.webp', 350),
  ('dutch', 'Snow Bunny', 'rabbit', 0, 'dutch.webp', 360),
  ('lionhead', 'Lionhead', 'rabbit', 0, 'lionhead.webp', 370);
