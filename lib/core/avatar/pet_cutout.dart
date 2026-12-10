import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../engine/photo_avatar.dart';
import 'avatar_spec.dart';

/// "Make it look like my pet", all on the phone (no internet, no account):
///  1. Apple Vision (iPhone, iOS 17+) or ML Kit (Android) lifts the pet out of the photo into a
///     see-through PNG, so it sits on the backdrop like the design's sample pets.
///  2. [PhotoAvatar] reads the cut-out's real fur colour and markings, and the cartoon avatar is
///     redrawn to match (ears from the species and breed).
///
/// Files live side by side in the app's pet_photos folder: `<name>.jpg` (the photo as taken) and
/// `<name>_cut.png` (the cut-out).
class PetCutout {
  PetCutout._();

  static const _ch = MethodChannel('petlee/pet_cutout');

  /// True after [make] failed only because the phone is still fetching the cut-out tool
  /// (Android: Google Play services downloads it once).
  static bool notReady = false;

  /// Cuts the pet out of [photo]. Returns null when no pet was found, on older phones, or in tests;
  /// the plain photo is used then.
  static Future<PetCutoutResult?> make(String photo, {required AvatarSpec current, required String species, String breed = ''}) async {
    try {
      final dest = cutoutPathFor(photo);
      notReady = false;
      final r = await _ch.invokeMapMethod<String, dynamic>('cutout', {'path': photo, 'dest': dest});
      notReady = r?['why'] == 'model';
      if (r == null || r['ok'] != true || !File(dest).existsSync()) return null;
      PaintingBinding.instance.imageCache.clear(); // a cut-out made again at the same path
      PaintingBinding.instance.imageCache.clearLiveImages();
      final labels = <(String, double)>[
        for (final l in (r['labels'] as List? ?? const []))
          if (l is List && l.length == 2) (l[0].toString(), (l[1] as num).toDouble()),
      ];
      final spec = await matchAvatar(dest, current: current, species: species, breed: breed, labels: labels);
      return PetCutoutResult(dest, spec);
    } catch (_) {
      return null;
    }
  }

  /// When no cut-out could be made: the cartoon matched to the whole photo (the pet is assumed to be
  /// in the middle, so this is less exact than from a cut-out).
  static Future<AvatarSpec> matchFromPhoto(String photo, {required AvatarSpec current, required String species, String breed = ''}) async {
    try {
      final codec = await ui.instantiateImageCodec(await File(photo).readAsBytes(), targetWidth: 360);
      final img = (await codec.getNextFrame()).image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      if (data == null) return current;
      final r = PhotoAvatar.analyze(data.buffer.asUint8List(), img.width, img.height);
      img.dispose();
      return _apply(r, current, species, breed);
    } catch (_) {
      return current;
    }
  }

  static AvatarSpec _apply(PhotoAvatarResult r, AvatarSpec current, String species, String breed) {
    final kind = species == 'other' ? r.appSpecies : species;
    final shape = AvatarSpec.forSpecies(kind);
    final ears = kind == 'ferret' ? shape.ears : PhotoAvatar.earsFor(kind, breed.trim().isNotEmpty ? breed.trim().toLowerCase() : r.breed).$1;
    return current.copyWith(species: shape.species, fur: r.spec.fur, pattern: r.spec.pattern, ears: ears);
  }

  /// The cartoon redrawn from a cut-out: real fur colour and markings, ears from species and breed.
  /// Mood and accessory stay as the owner chose them.
  static Future<AvatarSpec> matchAvatar(String cutout, {required AvatarSpec current, required String species, String breed = '', List<(String, double)> labels = const []}) async {
    try {
      final codec = await ui.instantiateImageCodec(await File(cutout).readAsBytes(), targetWidth: 360);
      final img = (await codec.getNextFrame()).image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      if (data == null) return current;
      final r = PhotoAvatar.analyze(data.buffer.asUint8List(), img.width, img.height, cutout: true, detection: PetDetection(labels: labels));
      img.dispose();
      return _apply(r, current, species, breed);
    } catch (_) {
      return current;
    }
  }
}

class PetCutoutResult {
  const PetCutoutResult(this.path, this.spec);

  /// The see-through PNG of the pet.
  final String path;

  /// The cartoon avatar matched to the photo.
  final AvatarSpec spec;
}

/// A see-through sticker of the pet: the cut-out made by [PetCutout] or the AI cartoon made by
/// [PetToon] (shown on the backdrop rather than filling the circle).
bool isCutout(String? path) => path != null && (path.endsWith('_cut.png') || path.endsWith('_toon.png'));

/// The AI cartoon made by [PetToon].
bool isToon(String? path) => path != null && path.endsWith('_toon.png');

String _base(String p) {
  final dot = p.lastIndexOf('.');
  return dot <= p.lastIndexOf('/') ? p : p.substring(0, dot);
}

/// The photo's name without the sticker suffix ('/x/milo_17' for '/x/milo_17_toon.png').
String _photoBase(String path) {
  for (final s in const ['_cut.png', '_toon.png']) {
    if (path.endsWith(s)) return path.substring(0, path.length - s.length);
  }
  return _base(path);
}

/// Where the cut-out of [photo] is written.
String cutoutPathFor(String photo) => '${_photoBase(photo)}_cut.png';

/// Where the AI cartoon of [photo] is written.
String toonPathFor(String photo) => '${_photoBase(photo)}_toon.png';

/// The photo as taken, next to a cut-out or AI cartoon (null when it's gone).
String? originalOf(String path) {
  if (!isCutout(path)) return File(path).existsSync() ? path : null;
  final base = _photoBase(path);
  for (final ext in const ['jpg', 'png', 'jpeg']) {
    if (File('$base.$ext').existsSync()) return '$base.$ext';
  }
  return null;
}

/// The cut-out next to a photo (or its AI cartoon), if one was made.
String? cutoutOf(String path) {
  final c = cutoutPathFor(path);
  return File(c).existsSync() ? c : null;
}

/// The AI cartoon next to a photo (or its cut-out), if one was made.
String? toonOf(String path) {
  final t = toonPathFor(path);
  return File(t).existsSync() ? t : null;
}
