// Worst-case check of the bill explainer: the same bills photographed badly (blur, low resolution,
// heavy JPEG, dark, glare, shadow, tilt, sideways, upside down, perspective, crumpled, cut off, all at once).
// Each reading is right, wrong but flagged to the user (doesn't add up / no total / no prices), or
// wrong and shown as if right (the green "adds up" tick): the case that must not happen.
// Not part of `flutter test`; run it by hand:
//
//   BILL_WORST=/path/to/cases.jsonl flutter test tool/bill_model/worst_case_test.dart
//
// Each line of cases.jsonl: {"bill", "variant", "truth": {"items": [...], "total"} or null, "ocr": [...]}.
// A bill without truth (a real photo) is checked against its own clean photo's reading.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/bill_explainer.dart';
import 'package:pawpilot/engine/bill_model.dart';

void main() {
  final path = Platform.environment['BILL_WORST'];
  test('worst case', () {
    final model = BillModel.fromJson(File('assets/models/bill_model.json').readAsStringSync());
    final cases = [for (final l in File(path!).readAsLinesSync()) if (l.trim().isNotEmpty) jsonDecode(l) as Map<String, dynamic>];
    int cents(num v) => (v * 100).round();
    BillResult run(Map<String, dynamic> c) => BillExplainer.fromLines([for (final m in c['ocr'] as List) OcrLine.fromMap(m as Map)], model: model);

    // what each bill should read as
    final want = <String, (List<int>, int?)>{};
    for (final c in cases) {
      final t = c['truth'] as Map<String, dynamic>?;
      if (t != null) {
        want[c['bill'] as String] = ([for (final v in t['items'] as List) cents(v as num)]..sort(), cents(t['total'] as num));
      } else if (c['variant'] == 'clean') {
        final r = run(c);
        want[c['bill'] as String] = ([for (final i in r.items) if (cents(i.amount) != 0) cents(i.amount)]..sort(), r.total == null ? null : cents(r.total!));
      }
    }

    final byVariant = <String, List<int>>{}; // right, total right but lines off (flagged), warned, silent wrong
    final silent = <String>[];
    for (final c in cases) {
      final bill = c['bill'] as String, variant = c['variant'] as String;
      final (items, total) = want[bill]!;
      final r = run(c);
      // a 0.00 line changes no money (a header or a free item), so it is left out on both sides
      final got = [for (final i in r.items) if (cents(i.amount) != 0) cents(i.amount)]..sort();
      final itemsOk = got.length == items.length && [for (var k = 0; k < got.length; k++) (got[k] - items[k]).abs() <= 1].every((x) => x);
      final totalOk = total != null && r.total != null && (cents(r.total!) - total).abs() <= 1;
      // what the bill screen flags: no prices, no total, no lines, or lines that don't add up
      final warned = r.isEmpty || r.total == null || r.items.isEmpty || r.addsUp == false;
      final s = byVariant.putIfAbsent(variant, () => [0, 0, 0, 0]);
      if (itemsOk && totalOk) {
        s[0]++;
      } else if (totalOk && warned) {
        s[1]++;
      } else if (warned) {
        s[2]++;
      } else {
        s[3]++;
        silent.add('$bill/$variant: total ${r.total} (want ${total == null ? '-' : total / 100}), '
            '${got.length} lines (want ${items.length}), adds up ${r.addsUp}; read ${[for (final i in r.items) '${i.name} ${i.amount}'].join(' | ')}');
      }
    }
    final all = [0, 0, 0, 0];
    final out = StringBuffer('variant          right  total ok, flagged  wrong, flagged  WRONG SHOWN AS RIGHT\n');
    for (final e in byVariant.entries) {
      for (var k = 0; k < 4; k++) {
        all[k] += e.value[k];
      }
      out.writeln('${e.key.padRight(16)} ${'${e.value[0]}'.padLeft(5)}  ${'${e.value[1]}'.padLeft(17)}  ${'${e.value[2]}'.padLeft(14)}  ${'${e.value[3]}'.padLeft(20)}');
    }
    out.writeln('ALL              ${'${all[0]}'.padLeft(5)}  ${'${all[1]}'.padLeft(17)}  ${'${all[2]}'.padLeft(14)}  ${'${all[3]}'.padLeft(20)}   of ${cases.length}');
    for (final s in silent) {
      out.writeln('  !! $s');
    }
    // ignore: avoid_print
    print(out);
  }, skip: path == null ? 'set BILL_WORST to a cases jsonl file' : null);
}
