import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/allergy.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/features/ai/ai_brain.dart';

Map<String, dynamic> _j(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

/// Advice never suggests a food the pet is allergic to.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('allergen options are removed, or clearly flagged', () {
    const line = "After a few hours' rest, offer small bland meals (plain cooked chicken or white fish with rice for dogs; plain cooked chicken for cats).";
    final out = safeLine(line, 'Chicken', 'Milo');
    expect(out, contains('white fish with rice'));
    expect(out, isNot(contains('chicken or white fish')));
    expect(out, contains('skip chicken: Milo is allergic'));
    expect(safeLine('Rice with white fish', 'Chicken', 'Milo'), 'Rice with white fish');
    expect(safeLines(['Boiled chicken'], '', 'Milo'), ['Boiled chicken']);
    expect(allergensIn('Beef, dairy and chicken'), containsAll(['beef', 'dairy', 'chicken']));
  });

  test('chat answers for a chicken-allergic dog never just say "chicken"', () async {
    await AppContent.load();
    final e = SymptomEngine.fromJson(_j('assets/data/model.json'), _j('assets/data/conditions.json'), AppContent.instance.raw);
    const milo = AiPetInfo(name: 'Milo', species: 'dog', ageYears: 2, weightKg: 14.2, allergies: 'Chicken');
    final r = AiBrain(e).reply('threw up twice since dinner', milo);
    for (final b in r.bullets.where((b) => b.toLowerCase().contains('chicken'))) {
      expect(b, contains('Milo is allergic'), reason: b);
    }
  });
}
