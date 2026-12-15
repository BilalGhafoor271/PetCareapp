-- Avatars whose legs really walk: the picture is cut into pieces (body, tail, each leg in two
-- pieces) kept in one more picture in the bucket, the atlas. `rig` says where each piece is and
-- where the joints are; the app moves them in a dog's walk and trot (lib/core/avatar/sticker_rig.dart).
-- Made with extras/avatar_generator/mac_scripts/make_rig.py.

alter table public.avatars
  add column rig jsonb check (rig is null or jsonb_typeof(rig) = 'object');

-- the first one: a beagle drawn side-on (first among the dogs)
insert into public.avatars (id, label, species, facing, file, sort, rig) values
  ('walker', 'Walking Beagle', 'dog', 1, 'walker.webp', -10, '{"v":1,"atlas":"walker_rig.webp","size":512,"parts":{"hind_far_upper":{"src":[60,348,67,116],"at":[147,291]},"hind_far_lower":{"src":[201,348,63,103],"at":[147,374]},"front_far_upper":{"src":[436,0,47,153],"at":[313,305]},"front_far_lower":{"src":[402,348,65,74],"at":[313,423]},"hind_near_upper":{"src":[129,348,70,114],"at":[72,282]},"hind_near_lower":{"src":[0,348,58,128],"at":[72,361]},"front_near_upper":{"src":[377,0,57,161],"at":[236,298]},"front_near_lower":{"src":[335,348,65,82],"at":[246,422]},"tail":{"src":[266,348,67,92],"at":[57,119]},"body":{"src":[0,0,375,346],"at":[80,9]}},"legs":[{"id":"hind_far","end":"hind","side":"far","hip":[183,318],"knee":[164,390],"paw":[188,470]},{"id":"front_far","end":"front","side":"far","hip":[336,326],"knee":[334,440],"paw":[354,494]},{"id":"hind_near","end":"hind","side":"near","hip":[111,310],"knee":[88,378],"paw":[107,486]},{"id":"front_near","end":"front","side":"near","hip":[265,326],"knee":[267,440],"paw":[285,502]}],"tail":{"pivot":[106,196]}}'::jsonb);
