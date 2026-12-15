import 'dart:io';

/// Path helpers for pet photos saved by earlier versions of the app (photo upload, cut-out and AI
/// cartoon were removed on 2026-12-11; pets now use the downloaded avatars in avatar_catalog.dart).
/// Old files live side by side in the pet_photos folder: `<name>.jpg`, `<name>_cut.png`, `<name>_toon.png`.

/// A see-through sticker of the pet (an old cut-out or AI cartoon), shown on the backdrop rather than filling the circle.
bool isCutout(String? path) => path != null && (path.endsWith('_cut.png') || path.endsWith('_toon.png'));

/// An old AI cartoon.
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
