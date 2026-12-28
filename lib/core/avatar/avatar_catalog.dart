import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sticker_rig.dart';

/// The cartoon avatars a pet can have. They are not inside the app: the list is the `avatars`
/// table on our server and the pictures are in its public `avatars` storage bucket (sources in
/// app/supabase/avatars/). The app downloads the list and every picture once, keeps them in its
/// own folder, and checks for new ones each time it starts. A pet's chosen avatar is saved as its
/// photo: `sticker:<id>`.
///
/// Some avatars also have a walking companion version ([rig]): the same pet drawn side-on and cut
/// into pieces, so its legs really walk. It is downloaded together with the pictures (see
/// [companions]). The pickers only show the avatars once every file is on the phone
/// ([StickerLibrary.ready]).
class PetSticker {
  const PetSticker(this.id, this.label, this.species, {this.facing = 0, required this.file, this.rig});
  final String id, label, species;

  /// Which way the pet in the picture looks: -1 to the left, 1 to the right, 0 at you. A side-on
  /// pet is mirrored to face the way it walks.
  final int facing;

  /// The picture's name in the storage bucket (a new name for a changed picture).
  final String file;

  /// Its walking companion version: the pet side-on, cut into moving pieces (its legs really walk).
  /// Null when it has none.
  final PetRig? rig;

  /// Value for `Pet.photoPath`.
  String get path => 'sticker:$id';

  /// Every file this avatar uses on the phone: its picture and its companion's pieces.
  List<String> get files => [file, if (rig != null) rig!.atlas];

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'species': species, 'facing': facing, 'file': file, if (rig != null) 'rig': rig!.toJson()};

  static PetSticker? fromJson(Map<String, dynamic> j) {
    final id = j['id'], file = j['file'];
    if (id is! String || file is! String || !RegExp(r'^[a-z0-9_]{1,40}$').hasMatch(id) || !RegExp(r'^[a-z0-9_.\-]{1,80}$').hasMatch(file)) return null;
    return PetSticker(id, (j['label'] ?? id).toString(), (j['species'] ?? 'dog').toString(),
        facing: (j['facing'] as num?)?.toInt().clamp(-1, 1) ?? 0, file: file, rig: PetRig.fromJson(j['rig']));
  }
}

/// Where an avatar's picture is: on the phone, downloading now, waiting its turn, or the last try failed.
enum StickerState { ready, downloading, waiting, failed }

/// Downloads the avatar list and pictures (from the online project) and keeps them on the phone.
class StickerLibrary extends ChangeNotifier {
  StickerLibrary._();
  static final instance = StickerLibrary._();

  static const _listKey = 'pp:avatars', _dirKey = 'pp:avatars-dir';
  List<PetSticker> _all = const [];
  Directory? _dir;
  Future<void> _folderFound = Future.value();
  SharedPreferences? _prefs;
  final _have = <String>{}; // pictures known to be on the phone (file names)
  final _getting = <String, Future<File?>>{};
  final _failed = <String, DateTime>{}; // last failed download per file: not retried for a while
  Future<List<Map<String, dynamic>>> Function()? _list;
  Future<Uint8List> Function(String file)? _download;
  Future<void>? _refreshing;

  /// True while the list or pictures are being downloaded.
  bool busy = false;

  /// Why the last download failed (shown in Pet Studio), or null.
  String? problem;

  List<PetSticker> get all => _all;

  /// Every file the avatars need (pictures and companion pieces).
  List<String> get _files => [for (final s in _all) ...s.files];

  /// How many of those files are on the phone.
  int get downloaded => _files.where((f) => _onPhone(f) != null).length;

  /// How many files there are in all.
  int get total => _files.length;

  /// True once the list and every avatar picture and companion are on the phone: only then are
  /// the avatars shown to pick from.
  bool get ready => _all.isNotEmpty && _files.every((f) => _onPhone(f) != null);

  /// Loads the list saved on this phone and finds the folder for the pictures. [folder] and
  /// [list] are for tests (pictures read from app/supabase/avatars).
  ///
  /// Doesn't wait for the phone to say where the app's folder is: the folder found last time is
  /// used straight away (when it is still there), and the answer is checked in the background
  /// (iOS moves the app's folder on every update). The pictures show once it is known.
  Future<void> init(SharedPreferences prefs, {Directory? folder, List<PetSticker>? list}) async {
    _prefs = prefs;
    if (list != null) {
      _all = list;
    } else {
      try {
        _all = [for (final e in jsonDecode(prefs.getString(_listKey) ?? '[]') as List) ?PetSticker.fromJson((e as Map).cast<String, dynamic>())];
      } catch (_) {
        _all = const [];
      }
    }
    _have.clear();
    if (folder != null) {
      _dir = folder;
      _folderFound = Future.value();
    } else {
      final last = prefs.getString(_dirKey);
      _dir = last != null && Directory(last).existsSync() ? Directory(last) : null;
      _folderFound = _findFolder(prefs);
    }
    notifyListeners();
  }

  Future<void> _findFolder(SharedPreferences prefs) async {
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/avatars');
      await dir.create(recursive: true);
      if (dir.path != _dir?.path) {
        _dir = dir;
        _have.clear();
        await prefs.setString(_dirKey, dir.path);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Avatars: no folder ($e)'); // tests
    }
  }

  /// Where to get the list and the pictures from (the online project).
  void connect({required Future<List<Map<String, dynamic>>> Function() list, required Future<Uint8List> Function(String file) download}) {
    _list = list;
    _download = download;
  }

  /// Gets the newest list, then every avatar picture and companion not on the phone yet. Safe to
  /// call often.
  /// [first]: a species whose avatars come before the others (the picker that is open).
  Future<void> refresh({String? first}) => _refreshing ??= _refresh(first).whenComplete(() => _refreshing = null);

  Future<void> _refresh(String? first) async {
    final get = _list;
    if (get == null) return;
    busy = true;
    _failed.clear(); // a refresh tries everything again
    notifyListeners();
    try {
      await _folderFound;
      final rows = await get();
      final list = [for (final r in rows) ?PetSticker.fromJson(r)];
      if (list.isNotEmpty) {
        _all = list;
        await _prefs?.setString(_listKey, jsonEncode([for (final s in list) s.toJson()]));
      }
      problem = null;
      notifyListeners();
      // a few at a time
      // pictures first (the avatar picker needs them), then the companions; a few at a time, and
      // each missing file gets a second try
      final order = [..._all.where((s) => s.species == first), ..._all.where((s) => s.species != first)];
      final files = [for (final s in order) s.file, for (final s in order) if (s.rig != null) s.rig!.atlas];
      for (var round = 0; round < 2; round++) {
        final missing = [for (final f in files) if (_onPhone(f) == null) f];
        if (missing.isEmpty) break;
        _failed.clear();
        for (var i = 0; i < missing.length; i += 4) {
          await Future.wait([for (final f in missing.skip(i).take(4)) _get(f)]);
        }
      }
      _tidy();
      if (!ready) problem = 'Some avatars could not be downloaded. Check your internet connection.';
    } catch (e) {
      problem = 'Could not download the avatars. Check your internet connection.';
      debugPrint('Avatars: $e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  PetSticker? byId(String id) => _all.where((s) => s.id == id).firstOrNull;

  /// The picture on this phone, or null when it hasn't been downloaded (yet).
  File? fileFor(String id) {
    final s = byId(id);
    return s == null ? null : _onPhone(s.file);
  }

  /// The moving pieces of a rigged avatar ([PetSticker.rig]) on this phone, or null.
  File? rigFileFor(String id) {
    final atlas = byId(id)?.rig?.atlas;
    return atlas == null ? null : _onPhone(atlas);
  }

  /// Where one avatar's picture is (for a tile in a picker): on the phone, downloading, or not yet.
  StickerState stateOf(String id, {bool withRig = false}) {
    final s = byId(id);
    if (s == null) return StickerState.waiting;
    final files = [s.file, if (withRig && s.rig != null) s.rig!.atlas];
    if (files.every((f) => _onPhone(f) != null)) return StickerState.ready;
    if (files.any(_getting.containsKey)) return StickerState.downloading;
    if (files.any(_failed.containsKey)) return StickerState.failed;
    return StickerState.waiting;
  }

  /// Downloads one avatar now, ahead of the rest (tapped in a picker): its picture and its moving pieces.
  Future<File?> fetch(String id) async {
    final s = byId(id);
    if (s == null) return null;
    for (final f in s.files) {
      _failed.remove(f); // tapped: try again straight away
    }
    final got = await Future.wait([for (final f in s.files) _get(f)]);
    return got.first;
  }

  /// The picture, downloading it first if needed (null when that isn't possible now).
  Future<File?> ensure(String id) {
    final s = byId(id);
    return s == null ? Future.value(null) : _get(s.file);
  }

  /// The moving pieces of a rigged avatar, downloading them first if needed.
  Future<File?> ensureRig(String id) {
    final atlas = byId(id)?.rig?.atlas;
    return atlas == null ? Future.value(null) : _get(atlas);
  }

  File? _onPhone(String name) {
    final dir = _dir;
    if (dir == null) return null;
    final f = File('${dir.path}/$name');
    if (_have.contains(name)) return f;
    if (!f.existsSync()) return null;
    _have.add(name);
    return f;
  }

  Future<File?> _get(String name) {
    final have = _onPhone(name);
    if (have != null) return Future.value(have);
    final dir = _dir, get = _download;
    if (dir == null || get == null) return Future.value(null);
    final failed = _failed[name];
    if (failed != null && DateTime.now().difference(failed) < const Duration(seconds: 30)) return Future.value(null);
    if (!_getting.containsKey(name)) scheduleMicrotask(notifyListeners); // its tile shows it downloading
    return _getting[name] ??= () async {
      try {
        final bytes = await get(name);
        if (bytes.length < 100) throw const FormatException('empty picture');
        final f = File('${dir.path}/$name');
        final tmp = File('${f.path}.part');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(f.path);
        _have.add(name);
        notifyListeners();
        return f;
      } catch (e) {
        _failed[name] = DateTime.now();
        debugPrint('Avatars: could not download $name: $e');
        return null;
      } finally {
        _getting.remove(name);
        notifyListeners();
      }
    }();
  }

  /// Removes pictures that are no longer in the list (a replaced or removed avatar).
  void _tidy() {
    final dir = _dir;
    if (dir == null) return;
    final keep = {for (final s in _all) ...s.files};
    try {
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (!keep.contains(name)) f.deleteSync();
      }
    } catch (_) {}
  }
}

/// The avatar id in a pet photo value ('sticker:golden'; also the older
/// 'asset:assets/avatars/golden.webp'), or null.
String? stickerIdOf(String? photoPath) {
  if (photoPath == null) return null;
  if (photoPath.startsWith('sticker:')) return photoPath.substring(8);
  const old = 'asset:assets/avatars/';
  if (photoPath.startsWith(old)) return photoPath.substring(old.length).split('.').first;
  return null;
}

/// Avatars that were removed, and the one their pets get instead: the Black Lab (Golden Retriever),
/// and the Walking Beagle, which became the Beagle pup's walking companion.
const _replaced = {'bella': 'golden', 'walker': 'milo'};

/// Brings an older photo value up to date: bundled avatars became downloaded ones, and removed
/// avatars become their replacement.
String? upgradeStickerPath(String? photoPath) {
  final id = stickerIdOf(photoPath);
  if (id == null) return photoPath;
  return 'sticker:${_replaced[id] ?? id}';
}

/// True when [photoPath] is one of the avatars.
bool isSticker(String? photoPath) => stickerIdOf(photoPath) != null;

/// True for a picture that comes with the app or its avatars ('asset:…' sample photos and
/// 'sticker:…' avatars), not a photo file of the owner's.
bool isAppPicture(String? photoPath) => photoPath != null && (photoPath.startsWith('asset:') || photoPath.startsWith('sticker:'));

/// The avatar with this id, or null.
PetSticker? stickerById(String id) => StickerLibrary.instance.byId(id);

/// All avatars, the pet's own species first.
List<PetSticker> stickersFor(String species) {
  final all = StickerLibrary.instance.all;
  return [...all.where((s) => s.species == species), ...all.where((s) => s.species != species)];
}

/// The avatars that have a walking companion, [species] first.
List<PetSticker> companions([String? species]) {
  final all = StickerLibrary.instance.all.where((s) => s.rig != null).toList();
  return species == null ? all : [...all.where((s) => s.species == species), ...all.where((s) => s.species != species)];
}

/// The walking companion to show: the chosen one ([chosenId], an avatar id) if it still exists,
/// else the pet's own avatar's companion, else the first one of the pet's species, else any.
/// Null before the list has been downloaded, or when no avatar has one.
PetSticker? companionFor(String chosenId, {String? photoPath, String species = 'dog'}) {
  final all = companions(species);
  if (all.isEmpty) return null;
  final own = stickerIdOf(upgradeStickerPath(photoPath));
  return all.where((s) => s.id == chosenId).firstOrNull ?? all.where((s) => s.id == own).firstOrNull ?? all.first;
}

/// The avatar a new pet starts with: one whose name matches the breed, else the first of its
/// species. Null for species without avatars, or before the list has been downloaded.
PetSticker? defaultSticker(String species, String breed) {
  final b = breed.toLowerCase();
  final same = StickerLibrary.instance.all.where((s) => s.species == species).toList();
  if (same.isEmpty) return null;
  for (final s in same) {
    final words = s.label.toLowerCase().split(RegExp(r'[\s-]+')).where((w) => w.length > 3 && w != 'bunny');
    if (b.isNotEmpty && words.any(b.contains)) return s;
  }
  return same.first;
}

/// Shows a picture that comes with the app: a bundled sample photo ('asset:…') or a downloaded
/// avatar ('sticker:…'). An avatar that is still downloading shows a soft paw.
Widget appPicture(String photo, {BoxFit fit = BoxFit.contain, Alignment alignment = Alignment.center, double? width, double? height, int? cacheWidth, int? cacheHeight}) {
  if (photo.startsWith('asset:')) {
    return Image.asset(photo.substring(6), fit: fit, alignment: alignment, width: width, height: height, cacheWidth: cacheWidth, cacheHeight: cacheHeight, gaplessPlayback: true);
  }
  return StickerImage(stickerIdOf(photo) ?? '', fit: fit, alignment: alignment, width: width, height: height, cacheWidth: cacheWidth, cacheHeight: cacheHeight);
}

/// A downloaded avatar picture; downloads it when it isn't on the phone yet.
class StickerImage extends StatelessWidget {
  const StickerImage(this.id,
      {super.key, this.fit = BoxFit.contain, this.alignment = Alignment.center, this.width, this.height, this.cacheWidth, this.cacheHeight, this.progress = false});
  final String id;
  final BoxFit fit;
  final Alignment alignment;
  final double? width, height;
  final int? cacheWidth, cacheHeight;

  /// A tile in a picker: until the picture is here, show whether it is downloading (a turning ring)
  /// or not yet (a small download arrow; tapping the tile gets it). It waits its turn instead of
  /// starting its own download.
  final bool progress;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: StickerLibrary.instance,
        builder: (context, _) {
          final lib = StickerLibrary.instance;
          final f = lib.fileFor(id);
          if (f != null) {
            return Image.file(f, fit: fit, alignment: alignment, width: width, height: height, cacheWidth: cacheWidth, cacheHeight: cacheHeight, gaplessPlayback: true);
          }
          if (!progress) lib.ensure(id);
          final state = progress ? lib.stateOf(id) : StickerState.waiting;
          return SizedBox(
            width: width,
            height: height,
            child: LayoutBuilder(
              builder: (context, box) {
                final side = box.biggest.shortestSide.isFinite ? box.biggest.shortestSide : 48.0;
                final paw = Center(child: Icon(Icons.pets_rounded, size: side * .36, color: const Color(0x33000000)));
                if (!progress) return paw;
                final badge = side * .34;
                return Stack(alignment: Alignment.center, children: [
                  paw,
                  if (state == StickerState.downloading)
                    SizedBox(
                      width: side * .56,
                      height: side * .56,
                      child: const CircularProgressIndicator(strokeWidth: 2.5, color: Color(0x99000000)),
                    )
                  else
                    Container(
                      width: badge,
                      height: badge,
                      decoration: const BoxDecoration(color: Color(0xCCFFFFFF), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 4)]),
                      child: Icon(state == StickerState.failed ? Icons.refresh_rounded : Icons.arrow_downward_rounded, size: badge * .62, color: const Color(0xCC000000)),
                    ),
                ]);
              },
            ),
          );
        },
      );
}

/// "Downloading avatars… 12 of 34" while the pickers wait for every avatar.
String avatarsDownloading(StickerLibrary lib) {
  final total = lib.total;
  return total == 0 ? 'Downloading avatars…' : 'Downloading avatars… ${lib.downloaded} of $total';
}
