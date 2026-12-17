import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Photos from a private storage bucket (Lost & found, chats), downloaded once and kept on the
/// phone in their own folder. Listeners hear when one arrives.
class CloudPhotoCache extends ChangeNotifier {
  CloudPhotoCache(this.folder);

  /// The folder's name in the app's support folder.
  final String folder;

  Future<Uint8List> Function(String key)? _download;
  Directory? _dir;
  Future<Directory?>? _finding;
  final _have = <String, File>{};
  final _getting = <String>{};
  final _failed = <String, DateTime>{};

  /// Where to download from (the online project); null when signed out.
  set download(Future<Uint8List> Function(String key)? get) {
    _download = get;
    if (get != null) unawaited(_folder());
  }

  static String _name(String key) => key.replaceAll('/', '_');

  Future<Directory?> _folder() => _finding ??= () async {
        try {
          final d = Directory('${(await getApplicationSupportDirectory()).path}/$folder');
          await d.create(recursive: true);
          return _dir = d;
        } catch (_) {
          return null; // tests
        }
      }();

  /// The photo on this phone, or null (then it is downloaded, and listeners hear when it's here).
  File? fileFor(String key) {
    final have = _have[key];
    if (have != null) return have;
    final dir = _dir;
    if (dir != null) {
      final f = File('${dir.path}/${_name(key)}');
      if (f.existsSync()) return _have[key] = f;
    }
    unawaited(_get(key));
    return null;
  }

  Future<void> _get(String key) async {
    final get = _download;
    if (get == null || _getting.contains(key)) return;
    final failed = _failed[key];
    if (failed != null && DateTime.now().difference(failed) < const Duration(minutes: 1)) return;
    _getting.add(key);
    try {
      final dir = await _folder();
      if (dir == null) return;
      final f = File('${dir.path}/${_name(key)}');
      if (!f.existsSync()) {
        final bytes = await get(key);
        final tmp = File('${f.path}.part');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(f.path);
      }
      _have[key] = f;
      notifyListeners();
    } catch (e) {
      _failed[key] = DateTime.now();
      debugPrint('Photos ($folder): could not download: $e');
    } finally {
      _getting.remove(key);
    }
  }

  /// Removes photos that are no longer used.
  Future<void> keepOnly(Set<String> keys) async {
    final dir = await _folder();
    if (dir == null) return;
    final keep = {for (final k in keys) _name(k)};
    try {
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (!keep.contains(name)) f.deleteSync();
      }
      _have.removeWhere((k, _) => !keys.contains(k));
    } catch (_) {}
  }
}
