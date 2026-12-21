import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/bill_explainer.dart';
import 'package:pawpilot/engine/bill_model.dart';
import 'package:pawpilot/services/bill_reader.dart';

/// The Dart bill model must give the same numbers as the Python code it was trained with
/// (tool/bill_model/features.py). bill_model_parity.json is written by tool/bill_model/parity.py.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the app finds the bill model in its assets', () async {
    final m = await BillReader.model();
    expect(m, isNotNull);
    expect(m!.roles, contains('total'));
  });

  final model = BillModel.fromJson(File('assets/models/bill_model.json').readAsStringSync());
  final parity = jsonDecode(File('test/fixtures/bill_model_parity.json').readAsStringSync()) as List;

  // Real bill photos (personal details removed), read the way the app reads them: the bill model, with
  // the word rules as a backup. Both the model alone and the app's choice must be right.
  final real = {
    'bill_photo_tilted_ocr.json': (816.83, 12),
    'bill_android_receipt_ocr.json': (588.0, 2),
    'bill_android_angled_ocr.json': (107.02, 3),
    'bill_android_handwriting_ocr.json': (649.90, 11),
  };
  real.forEach((name, want) {
    test('the bill model reads a real bill: $name', () {
      final raw = jsonDecode(File('test/fixtures/$name').readAsStringSync()) as List;
      final lines = [for (final m in raw) OcrLine.fromMap(m as Map)];
      final read = model.read(lines);
      final byModel = BillExplainer.explain(read.rows, types: read.types);
      expect(byModel.total, closeTo(want.$1, .001));
      expect(byModel.addsUp, isTrue);
      expect(byModel.charges.length, want.$2);
      final inApp = BillExplainer.fromLines(lines, model: model);
      expect(inApp.total, closeTo(want.$1, .001));
      expect(inApp.addsUp, isTrue);
    });
  });

  // 12 bills from other places and currencies (US hospital and sample invoices, UK, Australia, New Zealand,
  // Canada, India, Pakistan, UAE, Singapore, a German insurance case), each read by the iPhone reader
  // (Apple Vision) and the Android reader (ML Kit). Names and addresses removed.
  final world = jsonDecode(File('test/fixtures/bills_world_ocr.json').readAsStringSync()) as Map<String, dynamic>;
  for (final e in world.entries) {
    for (final reader in ['iphone', 'android']) {
      test('reads a ${e.value['currency']} bill (${e.key}, $reader reader)', () {
        final b = e.value as Map<String, dynamic>;
        final lines = [for (final m in b[reader] as List) OcrLine.fromMap(m as Map)];
        final r = BillExplainer.fromLines(lines, model: model);
        int c(num v) => (v * 100).round();
        expect(c(r.total!), c(b['total'] as num));
        final got = [for (final i in r.items) if (i.amount != 0) c(i.amount)]..sort();
        if (e.key.startsWith('03_')) {
          // a receipt with no list of charges, only "Payment ($100.00)": no made-up charge or discount
          expect(got, isEmpty);
          expect(r.paid, 100);
          return;
        }
        expect(got, [for (final v in b['items'] as List) c(v as num)]..sort());
      });
    }
  }

  test('a charge whose name cannot be read still counts, and says so', () {
    final r = BillExplainer.explain(['Consultation   65.00', 'L1601   33.09', 'Total   98.09'], types: ['item', 'item', 'total']);
    expect(r.items.map((i) => i.amount), [65.00, 33.09]);
    expect(r.items.last.title, 'Charge (name not readable)');
    expect(r.items.last.sure, isFalse);
    expect(r.addsUp, isTrue);
    // without the model, a nameless price is only listed as unreadable
    expect(BillExplainer.explain(['Consultation   65.00', 'L1601   33.09', 'Total   98.09']).unreadable, ['L1601   33.09']);
  });

  for (final entry in parity.cast<Map<String, dynamic>>()) {
    test('same features and results as the training code: ${entry['fixture']}', () {
      final raw = jsonDecode(File('test/fixtures/${entry['fixture']}').readAsStringSync()) as List;
      final lines = [for (final m in raw) OcrLine.fromMap(m as Map)];
      final page = BillFeatures.prepare(lines).first;
      expect(page.mh, closeTo(entry['mh'] as num, 1e-12));
      expect(page.skew, closeTo(entry['skew'] as num, 1e-12));

      final byIndex = {for (final p in page.pieces) p.i: p};
      final pairs = (entry['pairs'] as List).cast<Map<String, dynamic>>();
      final cands = BillFeatures.pairCandidates(page.pieces, page.mh);
      expect(cands.length, pairs.length);
      final probs = <(int, int), double>{};
      for (var n = 0; n < pairs.length; n++) {
        final want = pairs[n];
        expect((cands[n].$1.i, cands[n].$2.i), (want['a'], want['b']));
        final f = BillFeatures.pairFeatures(byIndex[want['a']]!, byIndex[want['b']]!, page);
        final wf = (want['f'] as List).cast<num>();
        for (var i = 0; i < f.length; i++) {
          expect(f[i], closeTo(wf[i], 1e-9), reason: 'pair $n feature $i');
        }
        final p = model.pairProb(f);
        expect(p, closeTo(want['p'] as num, 1e-4), reason: 'pair $n');
        probs[(want['a'] as int, want['b'] as int)] = p;
      }

      final rows = BillFeatures.groupRows(page, (a, b) => probs[(a.i, b.i)] ?? 0);
      expect(rows.map(BillFeatures.rowText).toList(), (entry['rows'] as List).cast<String>());

      final ams = [for (final r in rows) BillFeatures.rowAmounts(r)];
      for (final want in (entry['roles'] as List).cast<Map<String, dynamic>>()) {
        final k = want['k'] as int;
        final feat = BillFeatures.roleFeatures(rows, k, page.mh, ams);
        final wf = (want['feat'] as Map).map((key, v) => MapEntry(int.parse(key as String), (v as num).toDouble()));
        expect(feat.keys.toSet(), wf.keys.toSet(), reason: 'row $k feature keys');
        for (final key in wf.keys) {
          expect(feat[key], closeTo(wf[key]!, 1e-9), reason: 'row $k feature $key');
        }
        final pr = model.roleProbs(feat);
        final wp = (want['probs'] as List).cast<num>();
        for (var c = 0; c < pr.length; c++) {
          expect(pr[c], closeTo(wp[c], 1e-4), reason: 'row $k type $c');
        }
      }
    });
  }
}