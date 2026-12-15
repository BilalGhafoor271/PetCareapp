import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/services/docx_text.dart';
import 'package:pawpilot/engine/bill_explainer.dart';
import 'package:pawpilot/engine/bill_terms.dart';

void main() {
  test('sample bill: items, total and plain names', () {
    final r = BillExplainer.fromText(BillExplainer.sampleText);
    final titles = r.items.map((i) => i.title).toList();
    expect(
      titles,
      containsAllInOrder([
        'Check-up',
        'Blood count and blood chemistry',
        'X-ray',
        'Anti-sickness medicine',
        'Pain relief (meloxicam)',
        'Fluids under the skin',
        'Hospital stay',
        'Waste fee',
        'Discount',
      ]),
    );
    expect(r.total, 445.08);
    expect(r.tax, 74.18);
    expect(r.subtotal, 370.90);
    expect(r.addsUp, isTrue);
    expect(r.clinic, 'Riverside Animal Clinic');
    expect(r.date, '14/11/2026');
    expect(
      r.items.firstWhere((i) => i.title == 'Anti-sickness medicine').extra,
      contains('injection'),
    );
    expect(r.unsure, isEmpty);
    expect(r.byKind.first.$1, BillKind.test);
  });

  test('reading mistakes still match (fuzzy)', () {
    expect(
      BillExplainer.lookup('Cerenla 16mg tabs')?.name,
      'Anti-sickness medicine',
    );
    expect(
      BillExplainer.lookup('Hospitalisaton overnight')?.name,
      'Hospital stay',
    );
    expect(
      BillExplainer.lookup('Amoxycilin/clav 250')?.name,
      'Antibiotic (amoxicillin)',
    );
    expect(BillExplainer.lookup('Total T4')?.name, 'Thyroid test');
    expect(BillExplainer.lookup('xyz widget'), isNull);
  });

  test('rows are rebuilt from OCR pieces at the same height', () {
    final rows = BillExplainer.rows(const [
      OcrLine('Dental scale & polish', x: .05, y: .30, h: .02),
      OcrLine('£180.00', x: .80, y: .302, h: .02),
      OcrLine('Extraction x3', x: .05, y: .34, h: .02),
      OcrLine('£90.00', x: .80, y: .338, h: .02),
      OcrLine('Total', x: .05, y: .40, h: .02),
      OcrLine('£270.00', x: .80, y: .40, h: .02),
    ]);
    expect(rows.length, 3);
    final r = BillExplainer.explain(rows);
    expect(r.items.map((i) => i.title), ['Teeth cleaning', 'Tooth removal']);
    expect(r.items[1].qty, 3);
    expect(r.total, 270);
    expect(r.addsUp, isTrue);
  });

  test('unknown lines are guessed, not invented; wrong sums are flagged', () {
    final r = BillExplainer.fromText(
      'Zorbex 50mg tabs   30.00\nMystery item   12.00\nTotal   99.00',
    );
    expect(r.items[0].sure, isFalse);
    expect(r.items[0].kind, BillKind.medicine);
    expect(r.items[1].kind, BillKind.other);
    expect(r.addsUp, isFalse);
  });

  test('payments, dates and phone numbers are not charges', () {
    final r = BillExplainer.fromText(
      'Tel 0161 555 1234\n12.03.2026 10:45\nVaccination booster  52.00\nCard payment  52.00\nBalance due 0.00',
    );
    expect(r.items.length, 1);
    expect(r.items.single.kind, BillKind.vaccine);
    expect(r.paid, 52);
  });

  test('dictionary text uses plain words and no removed-feature wording', () {
    final bad = RegExp(r'\bvets?\b|veterinar', caseSensitive: false);
    for (final t in kBillTerms) {
      expect(
        bad.hasMatch(t.name) || bad.hasMatch(t.plain),
        isFalse,
        reason: t.name,
      );
    }
    expect(kBillTerms.length, greaterThan(190));
  });

  test('real text-reader output from a tilted photo: rows, names and sums are right', () {
    // Apple Vision output for a phone-style photo of a bill, turned 2° and blurred.
    final raw = jsonDecode(
      File('test/fixtures/bill_photo_tilted_ocr.json').readAsStringSync(),
    ) as List;
    final r = BillExplainer.fromLines([
      for (final m in raw) OcrLine.fromMap(m as Map),
    ]);
    expect(r.charges.length, 12);
    expect(
      r.items.firstWhere((i) => i.amount == 112.40).title,
      'Blood count and blood chemistry',
    );
    expect(r.items.firstWhere((i) => i.amount == 180).title, 'Hospital stay');
    expect(r.total, 816.83);
    expect(r.addsUp, isTrue);
    expect(r.clinic, 'Oakfield Pet Hospital');
    expect(r.unsure.single.name, 'Zorbex 50mg tabs');
  });

  for (final f in ['bill_table.docx', 'bill_flat.docx']) {
    test('a Word (.docx) bill is read row by row: $f', () {
      final text = DocxText.fromBytes(
        File('test/fixtures/$f').readAsBytesSync(),
      );
      expect(text, contains('Zorbex 50mg tabs'));
      final r = BillExplainer.fromText(text);
      expect(r.clinic, 'Greenway Pet Clinic');
      expect(r.charges.map((i) => i.title), [
        'Check-up',
        'Dog core vaccine (DHPP)',
        'Medicine',
        'Flea and tick treatment',
        'Nail trim',
      ]);
      expect(r.total, 180.10);
      expect(r.addsUp, isTrue);
    });
  }
}
