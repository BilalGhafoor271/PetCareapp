import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/data/content.dart';
import 'package:pawpilot/engine/no_vet.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/engine/triage.dart';
import 'package:pawpilot/features/ai/ai_brain.dart';

Map<String, dynamic> _json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

/// The AI screens show first aid and home care only: no vet referrals anywhere they display text.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SymptomEngine e;
  setUpAll(() async {
    await AppContent.load();
    e = SymptomEngine.fromJson(_json('assets/data/model.json'), _json('assets/data/conditions.json'), AppContent.instance.raw);
  });

  test('cleanLine keeps the advice, drops pure referrals', () {
    expect(cleanLine('Get to a vet straight away'), isNull);
    expect(cleanLine('Dog or cat flea products unless your vet says so'), 'Dog or cat flea products');
    expect(cleanLine('Use tick prevention advised by your vet'), 'Use tick prevention');
    expect(cleanLine('Give small sips of water'), 'Give small sips of water');
  });

  test('no condition text shown on screen mentions a vet', () {
    var emptied = 0;
    for (final c in e.all) {
      for (final sp in [...c.species, 'dog']) {
        final shown = [c.short, c.explain, ...c.homeCare, ...c.prevention, ...c.never, ...c.quickSteps, ...c.quickPrevent, ...c.otc(sp)];
        for (final s in shown) {
          expect(mentionsVet(s), isFalse, reason: '${c.id}: $s');
        }
      }
      if (c.urgency != 'emergency' && c.quickSteps.isEmpty) emptied++;
    }
    expect(emptied, 0, reason: 'a non-emergency condition lost all its home steps');
  });

  test('guides, never-give and urgency text have no vet wording', () {
    for (final g in AppContent.instance.guides) {
      for (final s in [...(g['steps'] as List), ...((g['dont'] as List?) ?? const [])]) {
        expect(mentionsVet('$s'), isFalse, reason: '${g['id']}: $s');
      }
      expect((g['steps'] as List).isNotEmpty, isTrue, reason: '${g['id']} has no steps left');
    }
    for (final sp in ['dog', 'cat', 'rabbit', 'guinea', 'hamster', 'ferret', 'bird']) {
      for (final s in e.neverGive(sp)) {
        expect(mentionsVet(s), isFalse, reason: s);
      }
    }
    for (final u in (AppContent.instance.raw['URGENCY'] as Map).values) {
      expect(mentionsVet('${u['label']} ${u['action']}'), isFalse);
    }
  });

  test('triage results and chat replies have no vet wording', () {
    const inputs = ['my dog is vomiting', 'fleas itching', 'not breathing collapsed', 'limping on back leg', 'ate chocolate', 'red eye discharge', 'bloated belly retching', 'diarrhea for 4 days', 'when should I see a vet', 'first aid for choking', 'how much exercise', 'vaccines'];
    final brain = AiBrain(e);
    const pet = AiPetInfo(name: 'Milo', species: 'dog', ageYears: 2, weightKg: 14, allergies: '');
    for (final t in inputs) {
      final r = runTriage(TriageInput(species: 'dog', petName: 'Milo', ageYears: 2, text: t), region: 'US', regionFactor: 1, regionStep: 5);
      for (final s in [r.headline, r.summary, ...r.homeSteps, ...r.possibleCauses]) {
        expect(mentionsVet(s), isFalse, reason: '$t → $s');
      }
      final m = brain.reply(t, pet);
      for (final s in [m.text, ...m.bullets, ...m.chips]) {
        expect(mentionsVet(s), isFalse, reason: 'chat "$t" → $s');
      }
    }
  });
}
