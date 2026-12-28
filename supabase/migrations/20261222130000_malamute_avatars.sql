-- Three Alaskan Malamute avatars (grey, pup, red), after the Husky in the picker. Pictures in the
-- public `avatars` bucket (app/supabase/avatars/), made with extras/avatar_generator.
insert into public.avatars (id, label, species, facing, file, sort) values
  ('malamute', 'Alaskan Malamute', 'dog', 0, 'malamute.webp', 81),
  ('malamutepup', 'Malamute pup', 'dog', 0, 'malamutepup.webp', 82),
  ('malamutered', 'Red Malamute', 'dog', 0, 'malamutered.webp', 83)
on conflict (id) do nothing;
