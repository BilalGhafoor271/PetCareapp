import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/bill_explainer.dart';

/// Lines whose names are not in the dictionary: anything that looks like a medicine must be
/// called "Medicine" (never shown under its raw name only), and other lines must not be.
void main() {
  BillItem one(String line) {
    final r = BillExplainer.fromText('$line   19.60');
    expect(r.items, hasLength(1), reason: line);
    return r.items.single;
  }

  const medicines = [
    'Zorbex 50mg tabs', // strength + form
    'Zorbex 50 mg', // strength only
    'Felidox 2.5mg/ml', // concentration
    'Canitrol 400 IU', // units
    'Vetrazol 0.5 ml', // small volume
    'Purimax tablets', // form only
    'Purimax tab', 'Purimax tbl', 'Hepasol caps', 'Hepasol capsules',
    'Lorvex oral susp 30ml', 'Lorvex suspension', 'Glycodin syrup', 'Optiflor eye drops',
    'Dermasol ointment', 'Kalocin cream 15g', 'Itchaway spray', 'Renacor oral solution',
    'Flexamin inj', 'Flexamin injection 1ml', 'Calmora vial', 'Parasol spot-on', 'Wormex pipette',
    'Gastrovet powder sachets', 'Joint chewables x30', 'Rx Novacort', 'POM-V Equilor',
    'Prescription item Belvex', 'Dispensed: Cortavil', 'Tribalin bid 7 days',
    // names with typical medicine endings, no strength or form
    'Zenocillin', 'Ferromycin', 'Dorafloxacin', 'Ketrazole', 'Lunapril', 'Velaprofen', 'Omnicoxib', 'Duramectin', 'Clorazepam',
  ];

  test('every medicine-looking unknown line is called "Medicine"', () {
    final wrong = <String>[];
    for (final m in medicines) {
      final i = one(m);
      // A medicine form we can explain better ("eye drops", "spot-on") may use that entry instead.
      final betterForm = const {'Optiflor eye drops': 'Eye drops or ointment', 'Dermasol ointment': 'Cream, gel or spray for the skin', 'Kalocin cream 15g': 'Cream, gel or spray for the skin', 'Itchaway spray': 'Cream, gel or spray for the skin', 'Parasol spot-on': 'Flea and tick treatment', 'Wormex pipette': 'Flea and tick treatment'}[m];
      final ok = i.kind == BillKind.medicine && (betterForm != null ? i.title == betterForm : (i.title == 'Medicine' && !i.sure));
      if (!ok) wrong.add('$m -> ${i.kind.name} "${i.title}"');
    }
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('the explanation keeps the bill name and the strength, and says the name is unknown', () {
    final i = one('Zorbex 50mg tabs');
    expect(i.title, 'Medicine');
    expect(i.name, 'Zorbex 50mg tabs');
    expect(i.plain, contains('50 mg'));
    expect(i.plain, contains('not in our list'));
    expect(i.moneyCategoryForTest, 'meds');
  });

  test('an unknown injection is a medicine given as an injection', () {
    final i = one('Flexamin injection 1ml');
    expect(i.title, 'Medicine');
    expect(i.extra, contains('injection'));
  });

  test('known medicines keep their real explanation', () {
    expect(one('Cerenia 16mg tabs').title, 'Anti-sickness medicine');
    expect(one('Metacam oral susp 32ml').title, 'Pain relief (meloxicam)');
    expect(one('Synulox 250mg').title, 'Antibiotic (amoxicillin)');
    expect(one('Apoquel 16mg').title, 'Itch and allergy medicine');
    expect(one('Bravecto 500mg chew').title, 'Flea and tick treatment');
  });

  test('food, tests, fees and odd items are not called medicine', () {
    final notMeds = {
      'Kibblex adult 12kg': BillKind.food,
      'Purrfect pouches 12 x 85g': BillKind.food,
      'Salmon & rice 2kg bag': BillKind.food,
      'Novatest panel': BillKind.test,
      'Lab culture send': BillKind.test,
      'Parking surcharge': BillKind.fee,
      'Mystery item': BillKind.other,
      'Blue bandana': BillKind.other,
    };
    final wrong = <String>[];
    notMeds.forEach((line, kind) {
      final i = one(line);
      if (i.kind == BillKind.medicine || i.kind != kind) wrong.add('$line -> ${i.kind.name} "${i.title}" (wanted ${kind.name})');
    });
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('a truly unknown line keeps its own name and says "ask the clinic"', () {
    final i = one('Mystery item');
    expect(i.title, 'Mystery item');
    expect(i.sure, isFalse);
    expect(i.plain, contains('Ask the clinic'));
  });
}

extension on BillItem {
  String get moneyCategoryForTest => kind.moneyCategory;
}
