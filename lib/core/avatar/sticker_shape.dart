import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'avatar_catalog.dart';

/// Where the pet in an avatar picture really is, read once from the image itself: for every row,
/// the leftmost visible (not see-through) point. Keeps the Home speech bubble and chip off the pet,
/// whatever avatar it is.
class StickerShape {
  StickerShape._(this._left);

  static const _n = 96; // rows and columns the picture is read at

  final List<double> _left; // per row, the leftmost visible point, 0..1 across; NaN for an empty row

  static final _done = <String, StickerShape?>{};
  static final _loading = <String, Future<StickerShape?>>{};

  // keyed by the picture's file name, so a replaced picture is read again
  static String _key(String id) => StickerLibrary.instance.byId(id)?.file ?? id;

  /// The shape of avatar [id] if it has been read already (null while loading or downloading, or
  /// if it can't be read).
  static StickerShape? of(String id) => _done[_key(id)];

  /// True once avatar [id] has been read (or failed to read).
  static bool known(String id) => _done.containsKey(_key(id));

  /// Reads avatar [id] (once; later calls return the same future), downloading it first if needed.
  static Future<StickerShape?> load(String id) {
    final key = _key(id);
    return _loading[key] ??= _read(id, key);
  }

  static Future<StickerShape?> _read(String id, String key) async {
    final file = await StickerLibrary.instance.ensure(id);
    if (file == null) {
      _loading.remove(key); // not on the phone yet: try again later
      return null;
    }
    StickerShape? shape;
    try {
      final bytes = await file.readAsBytes();
      final small = await ui.instantiateImageCodec(bytes, targetWidth: _n, targetHeight: _n);
      final img = (await small.getNextFrame()).image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      small.dispose();
      if (data != null) shape = _measure(data.buffer.asUint8List());
    } catch (e) {
      debugPrint('Sticker shape: could not read $id: $e');
    }
    _done[key] = shape;
    return shape;
  }

  static StickerShape _measure(Uint8List px) {
    const n = _n;
    final left = List.filled(n, double.nan);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (px[(y * n + x) * 4 + 3] > 40) {
          left[y] = x / n;
          break;
        }
      }
    }
    return StickerShape._(left);
  }

  /// The leftmost visible point (0..1 across) between heights [top] and [bottom] (0..1 down the
  /// image), or null when nothing of the pet is there.
  double? leftBetween(double top, double bottom) {
    final a = (top.clamp(0.0, 1.0) * _n).floor(), b = (bottom.clamp(0.0, 1.0) * _n).ceil();
    double? best;
    for (var y = a; y < b && y < _n; y++) {
      final v = _left[y];
      if (!v.isNaN && (best == null || v < best)) best = v;
    }
    return best;
  }
}
