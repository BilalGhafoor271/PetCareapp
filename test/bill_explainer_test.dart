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

  test('a sideways column read by Android does not merge the rows next to it', () {
    // Real ML Kit output for a printed bill: the narrow "Qty" column came back as one vertical
    // line ("Š----g-", turned 90°, ten rows tall) as well as the separate numbers.
    final r = BillExplainer.fromLines(const [
      OcrLine('Green Paws Animal Clinic', x: 0.0612, y: 0.0684, w: 0.3663, h: 0.0250, angle: 0.0000, aspect: 1.0526),
      OcrLine('12 Oak Street Tel 555-0142', x: 0.0612, y: 0.1026, w: 0.2537, h: 0.0158, angle: 0.0000, aspect: 1.0526),
      OcrLine('Invoice #4821 Date: 14/12/2026 Patient: Gogu (Beagle)', x: 0.0612, y: 0.1474, w: 0.5125, h: 0.0197, angle: 0.0000, aspect: 1.0526),
      OcrLine('Description', x: 0.0612, y: 0.1934, w: 0.1212, h: 0.0250, angle: 0.0104, aspect: 1.0526),
      OcrLine('Consultation fee', x: 0.0625, y: 0.2263, w: 0.1600, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('CBC (complete blood count)', x: 0.0625, y: 0.2566, w: 0.2800, h: 0.0211, angle: 0.0000, aspect: 1.0526),
      OcrLine('Maropitant 10mg/ml inj', x: 0.0625, y: 0.2868, w: 0.2250, h: 0.0224, angle: 0.0000, aspect: 1.0526),
      OcrLine('Subcutaneous fluids', x: 0.0625, y: 0.3171, w: 0.2000, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('Apoquel 16mg tablets', x: 0.0612, y: 0.3408, w: 0.2137, h: 0.0289, angle: -0.0175, aspect: 1.0526),
      OcrLine('Medical waste disposal', x: 0.0625, y: 0.3776, w: 0.2288, h: 0.0224, angle: 0.0000, aspect: 1.0526),
      OcrLine('Loyalty discount', x: 0.0625, y: 0.4026, w: 0.1575, h: 0.0276, angle: -0.0159, aspect: 1.0526),
      OcrLine('aty', x: 0.7050, y: 0.1921, w: 0.0362, h: 0.0263, angle: 0.1974, aspect: 1.0526),
      OcrLine('Š----g-', x: 0.6863, y: 0.1947, w: 0.0675, h: 0.2039, angle: 1.5643, aspect: 1.0526),
      OcrLine('1', x: 0.7225, y: 0.2263, w: 0.0050, h: 0.0145, angle: 0.0000, aspect: 1.0526),
      OcrLine('1', x: 0.7238, y: 0.2566, w: 0.0037, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('1', x: 0.7225, y: 0.2868, w: 0.0050, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('30', x: 0.7137, y: 0.3474, w: 0.0213, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('1', x: 0.7225, y: 0.3776, w: 0.0050, h: 0.0158, angle: 0.0000, aspect: 1.0526),
      OcrLine('Subtotal', x: 0.6863, y: 0.4382, w: 0.0800, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('VAT 5%', x: 0.6900, y: 0.4684, w: 0.0750, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('Total', x: 0.7163, y: 0.4987, w: 0.0488, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('Amount', x: 0.8750, y: 0.1961, w: 0.0825, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('45.00', x: 0.9025, y: 0.2263, w: 0.0525, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('62.50', x: 0.9038, y: 0.2566, w: 0.0525, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('28.00', x: 0.9025, y: 0.2868, w: 0.0537, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('35.00', x: 0.9025, y: 0.3171, w: 0.0537, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('74.90', x: 0.9025, y: 0.3474, w: 0.0525, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('4.50', x: 0.9150, y: 0.3776, w: 0.0400, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('-10.00', x: 0.8962, y: 0.4079, w: 0.0587, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('239.90', x: 0.8900, y: 0.4382, w: 0.0650, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('12.00', x: 0.9050, y: 0.4684, w: 0.0512, h: 0.0171, angle: 0.0000, aspect: 1.0526),
      OcrLine('251.90', x: 0.8900, y: 0.4947, w: 0.0650, h: 0.0211, angle: -0.0192, aspect: 1.0526),
    ]);
    expect(r.items.length, 7);
    expect(r.total, 251.90);
    expect(r.addsUp, isTrue);
  });

  group('real bill photos read by Android (ML Kit), personal details removed', () {
    BillResult read(String name) => BillExplainer.fromLines([
          for (final m in jsonDecode(File('test/fixtures/$name').readAsStringSync()) as List) OcrLine.fromMap(m as Map),
        ]);

    test('a printed receipt', () {
      final r = read('bill_android_receipt_ocr.json');
      expect(r.items.map((i) => i.amount), [8.0, 580.0]);
      expect(r.total, 588);
      expect(r.addsUp, isTrue);
    });

    test('a photo taken at an angle: prices sit higher than their names', () {
      final r = read('bill_android_angled_ocr.json');
      expect(r.items.map((i) => i.amount), [59.95, 30.28, 16.79]);
      expect(r.items.first.title, 'Check-up');
      expect(r.total, 107.02);
      expect(r.addsUp, isTrue);
    });

    test('handwritten notes between rows and a subtotal label split over two lines', () {
      final r = read('bill_android_handwriting_ocr.json');
      expect(r.items.length, 11);
      expect(r.items.firstWhere((i) => i.amount == 154.80).title, 'Blood chemistry');
      expect(r.items.firstWhere((i) => i.amount == 44.50).title, 'Body salts test');
      expect(r.items.firstWhere((i) => i.amount == 26.80).title, 'Fluids under the skin');
      expect(r.subtotal, 607.38);
      expect(r.tax, isNull);
      expect(r.total, 649.90);
      expect(r.addsUp, isTrue);
    });
  });

  test('whole amounts with a currency sign and CR credits are read', () {
    expect(BillExplainer.amountsIn('Total   Rs 1,000'), [1000]);
    expect(BillExplainer.amountsIn(r'Consultation   $65'), [65]);
    expect(BillExplainer.amountsIn('Refund   12.00 CR'), [-12]);
    final r = BillExplainer.fromText('Consultation   Rs 900\nNail clip   Rs 100\nTotal   Rs 1,000');
    expect(r.items.map((i) => i.amount), [900, 100]);
    expect(r.total, 1000);
  });

  test('bills from other places: whole rupees, "Taxes", total lines, dashes, account summaries', () {
    // whole rupees with no decimals anywhere
    var r = BillExplainer.fromText('PAWS CLINIC\n#   Service   Amount (Rs)\n1   Checkup Fee   1,500\n2   DHPPi Vaccine   3,500\nTotal   5,000\nDiscount   -500\nNet Payable   Rs. 4,500/-');
    expect(r.items.map((i) => i.amount), [1500, 3500, -500]);
    expect(r.total, 4500);
    expect(r.addsUp, isTrue);
    // a line equal to the sum above it is a total, not a charge; "Taxes" is tax
    r = BillExplainer.fromText('Boarding and Care   \$110.00\nSpay/Neuter   \$60.00\nMicrochip   \$41.00\nAdoption Total   \$211.00\nTaxes   \$14.77\nTotal Cost   \$225.77');
    expect(r.items.map((i) => i.amount), [110, 60, 41]);
    expect(r.tax, 14.77);
    expect(r.total, 225.77);
    // a dash between the name and the price is not a minus sign; a discount still is
    r = BillExplainer.fromText('Torsionsoperation: Hund -   670,01\nSenior discount -   10,00\nGesamtkosten:   660,01');
    expect(r.items.map((i) => i.amount), [670.01, -10]);
    expect(r.total, 660.01);
    // "$24-50" is \$24.50
    expect(BillExplainer.amountsIn(r'Elizabethan collar   $24-50'), [24.5]);
    // account lines are not charges
    r = BillExplainer.fromText('Consultation   65.00\nX-ray   120.00\nCurrent Charges   \$185.00\nPrevious Balance   \$495.34\nRemaining Balance   \$680.34');
    expect(r.items.map((i) => i.amount), [65, 120]);
    expect(r.total, 185);
  });

  test('a "Label: value" line is not taken as the clinic name', () {
    final r = BillExplainer.fromText('Animal: Rex (Labrador)\nConsultation   40.00\nTotal   40.00');
    expect(r.clinic, isNull);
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

  group('worst-case photos', () {
    // a small bill as the phone reads it upright: names on the left, prices on the right
    const ar = .75;
    final upright = <OcrLine>[
      for (final (i, (name, price)) in [('Consultation', '55.00'), ('Rabies vaccine', '38.50'), ('Nail clip', '12.00'), ('TOTAL', '105.50')].indexed) ...[
        OcrLine(name, x: .08, y: .30 + i * .05, w: .30, h: .022, aspect: ar),
        OcrLine(price, x: .78, y: .30 + i * .05, w: .12, h: .022, aspect: ar),
      ],
      const OcrLine('Happy Paws Animal Clinic', x: .2, y: .1, w: .6, h: .03, aspect: ar),
    ];

    // the same page turned a quarter to the left (as a forwarded picture often is), or upside down
    List<OcrLine> sideways(List<OcrLine> ls) => [
          for (final l in ls) OcrLine(l.text, x: l.y, y: 1 - (l.x + l.w), w: l.h, h: l.w, angle: -1.5708, aspect: 1 / l.aspect),
        ];
    List<OcrLine> upsideDown(List<OcrLine> ls) => [
          for (final l in ls) OcrLine(l.text, x: 1 - (l.x + l.w), y: 1 - (l.y + l.h), w: l.w, h: l.h, angle: 3.1416, aspect: l.aspect),
        ];

    for (final (name, turn) in [('sideways', sideways), ('upside down', upsideDown)]) {
      test('a bill photographed $name reads the same as upright', () {
        final r = BillExplainer.fromLines(turn(upright));
        expect([for (final i in r.items) i.amount], [55.0, 38.5, 12.0]);
        expect(r.total, 105.5);
        expect(r.addsUp, isTrue);
      });
    }

    test('one misread price on a big bill does not "add up"', () {
      // 93.00 read as 90.00: 3 off on a 900 bill used to pass as rounding
      final r = BillExplainer.fromText('Consultation 264.24\nVaccines 90.00\nSurgery 393.71\nSyringes 25.79\nX-ray 124.00\nTotal 900.74');
      expect(r.total, 900.74);
      expect(r.addsUp, isFalse);
    });

    test('a few cents of rounding still add up, a smudged total does not', () {
      expect(BillExplainer.fromText('Consultation 299.34\nVaccine 300.00\nTotal 599.33').addsUp, isTrue);
      expect(BillExplainer.fromText('Consultation 299.33\nVaccine 300.00\nTotal 599.00').addsUp, isFalse);
    });
  });
}
