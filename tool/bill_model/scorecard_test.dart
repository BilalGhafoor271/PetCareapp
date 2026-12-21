// Scores the bill reader on held-out practice bills (made by build_data.sh): word rules alone, the bill
// model alone, and the app's way (model, rules as backup). Not part of `flutter test`; run it by hand:
//
//   BILL_EVAL=/path/to/bills90.jsonl flutter test tool/bill_model/scorecard_test.dart
//
// "Every number readable" counts only bills where the phone's text reader got every price and the
// total right, so it measures the reading of rows, not the reader's eyesight.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/bill_explainer.dart';
import 'package:pawpilot/engine/bill_model.dart';

void main() {
  final path = Platform.environment['BILL_EVAL'];
  test('scorecard', () {
    final model = BillModel.fromJson(File('assets/models/bill_model.json').readAsStringSync());
    final bills = [for (final l in File(path!).readAsLinesSync()) if (l.trim().isNotEmpty) jsonDecode(l) as Map<String, dynamic>];
    const modes = ['rules', 'model', 'app'];
    final score = {for (final m in modes) m: [0, 0, 0, 0]};
    var readable = 0;
    int cents(num v) => (v * 100).round();
    for (final b in bills) {
      final lines = [for (final m in b['ocr'] as List) OcrLine.fromMap(m as Map)];
      final t = b['truth'] as Map<String, dynamic>;
      final want = [for (final v in t['items'] as List) cents(v as num), if ((t['discount'] as num) != 0) cents(t['discount'] as num)]..sort();
      final wantTotal = cents(t['total'] as num);
      final seen = {for (final l in lines) for (final a in BillFeatures.amounts(l.text)) cents(a.abs())};
      final canRead = [...want, wantTotal].every((v) => seen.contains(v.abs()));
      if (canRead) readable++;
      final read = model.read(lines);
      final results = {
        'rules': BillExplainer.fromLines(lines),
        'model': BillExplainer.explain(read.rows, types: read.types),
        'app': BillExplainer.fromLines(lines, model: model),
      };
      results.forEach((mode, r) {
        final got = [for (final i in r.items) cents(i.amount)]..sort();
        final itemsOk = got.length == want.length && [for (var k = 0; k < got.length; k++) (got[k] - want[k]).abs() <= 1].every((x) => x);
        final totalOk = r.total != null && (cents(r.total!) - wantTotal).abs() <= 1;
        final s = score[mode]!;
        if (itemsOk) s[0]++;
        if (totalOk) s[1]++;
        if (itemsOk && totalOk) s[2]++;
        if (itemsOk && totalOk && canRead) s[3]++;
      });
    }
    final n = bills.length;
    String pct(int v, int of) => '${(100 * v / of).toStringAsFixed(1)}%';
    for (final mode in modes) {
      final s = score[mode]!;
      // ignore: avoid_print
      print('$mode: lines right ${pct(s[0], n)}, total right ${pct(s[1], n)}, whole bill right ${pct(s[2], n)} of $n; '
          'with every number readable ${pct(s[3], readable)} of $readable');
    }
  }, skip: path == null ? 'set BILL_EVAL to a bills jsonl file' : null);
}
