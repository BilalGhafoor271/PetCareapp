import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/avatar/avatar_catalog.dart';
import '../../data/app_services.dart';
import '../../data/photo_cache.dart';
import 'community_store.dart';
import 'widgets/common.dart';

/// The photos of lost and found reports (the user's own photos are already on the phone).
abstract final class LostPhotoCache {
  static final instance = CloudPhotoCache('lost_photos');
}

/// The picture of a lost or found pet, the same everywhere (map pin, list, post): the photo that
/// was added to the report; else the avatar saved with it (a lost pet's own avatar from its home
/// page, or one of its kind for a found pet); else the user's own pet's avatar; else an avatar of
/// its kind. Null only when there is no avatar of its kind (then a drawing is shown).
String? lostPicture(LostPet l, {String? ownPhoto}) {
  final local = l.photo;
  if (local != null && File(local).existsSync()) return local;
  final key = l.photoKey;
  if (key != null) {
    final f = LostPhotoCache.instance.fileFor(key);
    if (f != null) return f.path;
  }
  final id = l.avatarId;
  if (id != null && stickerById(id) != null) return 'sticker:$id';
  if (ownPhoto != null && (isSticker(ownPhoto) || File(ownPhoto).existsSync())) return upgradeStickerPath(ownPhoto);
  return defaultSticker(l.species, l.looks)?.path;
}

/// Rebuilds when a lost and found photo or an avatar arrives.
final lostPictures = Listenable.merge([LostPhotoCache.instance, StickerLibrary.instance]);

/// A lost or found pet's picture ([lostPicture]) in the community's shapes ([PetShot]).
class LostPic extends StatelessWidget {
  const LostPic(this.l, {super.key, this.size, this.radius, this.tint = true});
  final LostPet l;
  final double? size;
  final double? radius;
  final bool tint;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: lostPictures,
        builder: (context, _) {
          final own = l.petId == null ? null : context.app.pets.byId(l.petId);
          return PetShot(
            name: l.name,
            species: l.species,
            spec: l.avatar,
            photo: lostPicture(l, ownPhoto: own?.photoPath),
            size: size,
            radius: radius,
            tint: tint,
            tintColor: own?.photoBg,
          );
        },
      );
}
