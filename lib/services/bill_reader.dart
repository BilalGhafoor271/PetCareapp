import 'package:flutter/services.dart';

import '../engine/bill_explainer.dart';
import '../engine/bill_model.dart';

/// Reads the text of a bill photo or PDF using the phone's own text reader
/// (Apple Vision / PDFKit on iPhone, ML Kit on Android). No internet is used.
class BillReader {
  BillReader._();
  static const _channel = MethodChannel('petlee/bill_reader');

  static Future<BillModel?>? _model;

  /// The small on-phone bill model (assets/models/bill_model.json), loaded once.
  /// Null if it cannot be loaded; the bill is then read with the word rules alone.
  static Future<BillModel?> model() => _model ??= () async {
        try {
          return BillModel.fromJson(await rootBundle.loadString('assets/models/bill_model.json'));
        } catch (_) {
          return null;
        }
      }();

  /// Every line of text with its position. Empty when nothing could be read.
  static Future<List<OcrLine>> read(String path) async {
    try {
      final r = await _channel.invokeListMethod<Map<dynamic, dynamic>>('read', {'path': path});
      return [for (final m in r ?? const <Map<dynamic, dynamic>>[]) OcrLine.fromMap(m)];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }
}
