# Avatars

The cartoon avatars a pet can have. They are **not bundled in the app**: the app downloads the
list (table `public.avatars`) and the pictures (public storage bucket `avatars`) after it is
installed, keeps them on the phone, and checks for new ones each time it starts
(`lib/core/avatar/avatar_catalog.dart`, `StickerLibrary`).

- `manifest.json`: the list, in display order. `facing` is the way a side-on pet looks
  (-1 left, 1 right, 0 at you), so it can be mirrored to face the way it walks.
- `*.webp`: the pictures, 512 x 512, transparent, the pet standing on y = 502
  (made with `extras/avatar_generator`, `mac_scripts/new_avatars.sh`).
- `*_rig*.webp`: walking companions. An avatar with a `rig` in the list also has a walking
  version: the pet drawn side-on and cut into pieces (body, head, collar, tail, each leg in two)
  that the app moves in a real walk and trot, and that lowers its head and neck to eat
  (`lib/core/avatar/sticker_rig.dart`). People turn the companion
  on in Settings > Walking companion and pick which one; its pieces are downloaded only when it is
  shown. Now: `milo` (Beagle pup), `biscuit` (Beagle), `golden` (Golden Retriever), `husky`
  (Husky), `miso` (British Shorthair) and `luna` (Orange Tabby). Made with
  `extras/avatar_generator/mac_scripts/prep_companion.py` and `make_rig.py`.

To add or change an avatar:
1. Put the picture here. A changed picture gets a new file name (for example `husky-2.webp`), so
   phones download it again.
2. Add it to `manifest.json` and to a new migration (`insert into public.avatars …`).
3. On our server (`app/server/`): `docker compose run --rm migrate`, then upload the picture:
   `sh scripts/add_avatars.sh ../supabase/avatars/<file>`.
   (Until the move from Supabase is finished: `supabase db push --remote` and
   `supabase storage cp --remote supabase/avatars/<file> ss:///avatars/<file>`.)

To add a walking companion to an avatar: make a side-on sticker of it, `prep_companion.py`, add its
joints to `RIGS` in `make_rig.py` and run it, then put `<id>_rig<v>.webp` here, add the `rig` to its
entry in `manifest.json`, write a migration (`update public.avatars set rig = '…' where id = …`)
and upload the atlas as above.

`test/home_bubble_test.dart` reads this folder to check every avatar on the Home card;
`test/sticker_rig_test.dart` checks every companion's paws stay planted while it walks, and that
its mouth reaches the bowl (legs untouched) when it eats.
