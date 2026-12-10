import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../../engine/pet_portrait.dart';
import 'pet_cutout.dart';

/// "AI cartoon": redraws the pet from its cut-out with an image model that runs on the phone
/// (AnimeGANv2 Face Paint v2, ONNX, in assets/models; AnimeGAN Face Portrait when Face Paint can't run).
/// No internet, nothing is uploaded.
///
///  1. The cut-out ([PetCutout]) is cropped to the pet and placed on a plain light backdrop (512×512).
///  2. The model redraws it in a painted cartoon style.
///  3. The cut-out's mask is put back and a white sticker border is added ([PetPortrait], style 'photo').
///
/// The result is saved next to the photo as `<name>_toon.png`, a see-through sticker like the cut-out.
///
/// NOTE: check the licence of the model weights before a store release (see assets/models/README.md).
class PetToon {
  PetToon._();

  /// Models, tried in order: Face Paint v2 first, Face Portrait as the fallback when it fails to load or run.
  static const _models = [
    _ToonModel('assets/models/face_paint_v2.onnx', channelsLast: false),
    _ToonModel('assets/models/face_portrait.onnx', channelsLast: false),
  ];
  static const _size = 512;
  static const _backdrop = Color(0xFFEEECE8);

  static final _sessions = <String, Future<OrtSession>>{};

  /// Each model is loaded once and kept for the next photo.
  static Future<OrtSession> _open(_ToonModel m) => _sessions[m.asset] ??= OnnxRuntime().createSessionFromAsset(m.asset).catchError((Object e) {
        _sessions.remove(m.asset);
        throw e;
      });

  /// Runs one model on [onBackdrop] (512×512 RGBA). Returns RGB values 0..255 per pixel (n×3), or null.
  static Future<Uint8List?> _run(_ToonModel m, Uint8List onBackdrop) async {
    const n = _size * _size;
    final input = Float32List(3 * n);
    for (var i = 0; i < n; i++) {
      for (var ch = 0; ch < 3; ch++) {
        input[m.channelsLast ? i * 3 + ch : ch * n + i] = onBackdrop[i * 4 + ch] / 127.5 - 1;
      }
    }
    final session = await _open(m);
    final tensor = await OrtValue.fromList(input, m.channelsLast ? [1, _size, _size, 3] : [1, 3, _size, _size]);
    final outputs = await session.run({session.inputNames.first: tensor});
    await tensor.dispose();
    final out = await outputs[session.outputNames.first]?.asFlattenedList();
    for (final o in outputs.values) {
      await o.dispose();
    }
    if (out == null || out.length != 3 * n) return null;
    final rgb = Uint8List(3 * n);
    for (var ch = 0; ch < 3; ch++) {
      for (var i = 0; i < n; i++) {
        rgb[i * 3 + ch] = (((out[m.channelsLast ? i * 3 + ch : ch * n + i] as num) + 1) * 127.5).round().clamp(0, 255);
      }
    }
    return rgb;
  }

  /// Which model drew the last cartoon (for tests and logs).
  static String? lastModel;

  /// Tests only: skip this many models from the start of the list (1 = use the fallback).
  static int skipModels = 0;

  /// Makes the AI cartoon from a cut-out PNG ([PetCutout.make]), or from a plain photo (then the whole
  /// photo, cropped square, becomes the sticker). Returns its path, or null when it
  /// could not be made (no pet in the cut-out, or the model is not available, as in tests).
  static Future<String?> make(String cutout) async {
    try {
      final codec = await ui.instantiateImageCodec(await File(cutout).readAsBytes());
      final img = (await codec.getNextFrame()).image;
      final crop = await _petBox(img);
      if (crop == null) return null;

      // pet on the backdrop (model input) and the pet alone (its mask), both 512×512
      final onBackdrop = await _draw(img, crop, _backdrop);
      final alone = await _draw(img, crop, null);
      img.dispose();

      const n = _size * _size;
      Uint8List? rgb;
      for (final m in _models.skip(skipModels)) {
        try {
          rgb = await _run(m, onBackdrop);
        } catch (_) {
          rgb = null; // this model can't load or run on this phone: try the next one
        }
        if (rgb != null) {
          lastModel = m.asset;
          break;
        }
      }
      if (rgb == null) return null;

      // model output → RGBA, with the cut-out's mask as alpha
      final rgba = Uint8List(n * 4);
      final alpha = Uint8List(n);
      for (var i = 0; i < n; i++) {
        rgba[i * 4] = rgb[i * 3];
        rgba[i * 4 + 1] = rgb[i * 3 + 1];
        rgba[i * 4 + 2] = rgb[i * 3 + 2];
      }
      for (var i = 0; i < n; i++) {
        alpha[i] = alone[i * 4 + 3];
        rgba[i * 4 + 3] = 255;
      }

      // sticker: clean edge and white border, same as the app's portraits
      final sticker = PetPortrait.render(rgba, _size, _size, alpha, style: 'photo', size: _size);
      if (sticker == null) return null;
      final png = await _png(sticker, _size, _size);
      final dest = toonPathFor(originalOf(cutout) ?? cutout);
      await File(dest).writeAsBytes(png);
      PaintingBinding.instance.imageCache.clear(); // a cartoon made again at the same path
      PaintingBinding.instance.imageCache.clearLiveImages();
      return dest;
    } catch (_) {
      return null;
    }
  }

  /// Square around the opaque pixels, with a small margin. Null when the cut-out is empty.
  static Future<Rect?> _petBox(ui.Image img) async {
    final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) return null;
    final px = data.buffer.asUint8List();
    final w = img.width, h = img.height;
    var x0 = w, y0 = h, x1 = -1, y1 = -1;
    for (var y = 0; y < h; y += 2) {
      for (var x = 0; x < w; x += 2) {
        if (px[(y * w + x) * 4 + 3] < 128) continue;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    if (x1 < 0) return null;
    final side = (x1 - x0 > y1 - y0 ? x1 - x0 : y1 - y0) * 1.12;
    final c = Offset((x0 + x1) / 2, (y0 + y1) / 2);
    return Rect.fromCenter(center: c, width: side, height: side);
  }

  /// [crop] of [img] drawn into 512×512 RGBA, over [bg] (null = see-through).
  static Future<Uint8List> _draw(ui.Image img, Rect crop, Color? bg) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const dst = Rect.fromLTWH(0, 0, 512, 512);
    if (bg != null) canvas.drawRect(dst, Paint()..color = bg);
    canvas.drawImageRect(img, crop, dst, Paint()..filterQuality = FilterQuality.high);
    final out = await rec.endRecording().toImage(_size, _size);
    final data = await out.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    out.dispose();
    return data!.buffer.asUint8List();
  }

  static Future<Uint8List> _png(Uint8List rgba, int w, int h) async {
    final buf = await ui.ImmutableBuffer.fromUint8List(rgba);
    final desc = ui.ImageDescriptor.raw(buf, width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888);
    final img = (await (await desc.instantiateCodec()).getNextFrame()).image;
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }
}

class _ToonModel {
  const _ToonModel(this.asset, {required this.channelsLast});
  final String asset;

  /// Input and output are N×H×W×C (true) or N×C×H×W (false).
  final bool channelsLast;
}
