import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/engine/symptom_engine.dart';
import 'package:pawpilot/engine/triage.dart';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  late SymptomEngine e;
  setUpAll(() {
    e = SymptomEngine.fromJson(_json('assets/data/model.json'), _json('assets/data/conditions.json'), _json('assets/data/content.json'));
  });

  test('group probabilities match the Python model exactly', () {
    final exp = (_json('test/engine_expected.json')['probs'] as Map).cast<String, dynamic>();
    var sameTop = 0;
    var maxDiff = 0.0;
    exp.forEach((text, probs) {
      final py = (probs as Map).cast<String, num>();
      final dart = e.groupProbs(text);
      String top(Map<String, num> m) => (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
      if (top(py) == top(dart)) sameTop++;
      py.forEach((g, p) {
        final d = (p - dart[g]!).abs();
        if (d > maxDiff) maxDiff = d;
      });
    });
    // ignore: avoid_print
    print('parity: $sameTop/${exp.length} same top group, max difference $maxDiff');
    expect(sameTop, exp.length);
    expect(maxDiff, lessThan(1e-9));
  });

  test('condition ranking matches the Python/app ranking', () {
    final exp = (_json('test/engine_expected.json')['suggest'] as Map).cast<String, dynamic>();
    var same = 0;
    final diffs = <String>[];
    exp.forEach((key, ids) {
      final i = key.indexOf('|');
      final r = e.suggest(key.substring(i + 1), key.substring(0, i));
      final got = r?.conditions.map((c) => c.id).toList() ?? [];
      if (got.join(',') == (ids as List).join(',')) {
        same++;
      } else {
        diffs.add('$key: python=$ids dart=$got');
      }
    });
    // ignore: avoid_print
    print('suggest: $same/${exp.length} identical top-3 lists${diffs.isEmpty ? '' : '\n${diffs.join('\n')}'}');
    expect(same, exp.length);
  });

  TriageResult t(String species, String text, {double age = 3}) =>
      runTriage(TriageInput(species: species, petName: 'Test', ageYears: age, text: text), region: 'US');

  test('real emergencies are always emergencies', () {
    const cases = [
      ['dog', 'ate a whole bar of dark chocolate'], ['dog', 'ate some grapes an hour ago'], ['cat', 'chewed a lily leaf'],
      ['cat', 'keeps going to the litter box and nothing comes out'], ['dog', 'swollen hard belly and retching but nothing comes up'],
      ['dog', 'having a seizure right now'], ['dog', 'was hit by a car'], ['rabbit', 'has not eaten or pooped since yesterday'],
      ['rabbit', 'maggots around his bottom'], ['hamster', 'wet tail and very smelly diarrhoea'], ['dog', 'struggling to breathe and gums look blue'],
      ['ferret', 'swallowed a piece of rubber and keeps vomiting'], ['guinea', 'was grabbed by the dog'], ['dog', 'collapsed in the garden'],
      ['guinea', 'stopped eating and no poos today'], ['cat', 'swallowed a hair tie'], ['rabbit', 'the cat caught him and he has a small scratch'],
    ];
    final missed = [for (final c in cases) if (t(c[0], c[1]).urgency != 'emergency') '${c[0]}: ${c[1]} -> ${t(c[0], c[1]).urgency}'];
    expect(missed, isEmpty, reason: missed.join('\n'));
  });

  test('mild problems are not called emergencies', () {
    const cases = [
      ['dog', 'threw up once after eating grass'], ['cat', 'sneezing a bit today'], ['dog', 'limping after playing fetch'],
      ['rabbit', 'has a small bald patch'], ['dog', 'was bitten by another dog at the park'], ['cat', 'has a bit of tartar on her teeth'], ['guinea', 'scratching a lot'],
    ];
    final wrong = [for (final c in cases) if (t(c[0], c[1]).urgency == 'emergency') '${c[0]}: ${c[1]}'];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('fleas are treated at home with no-prescription medicines', () {
    final r = t('dog', 'found fleas on him, he keeps scratching');
    expect(r.urgency, 'monitor');
    expect(r.conditions.first.id, 'fleas');
    expect(r.conditions.first.condition.otc('dog'), isNotEmpty);
  });

  test('serious-sign button forces emergency and picks the matching first-aid guide', () {
    final r = runTriage(TriageInput(species: 'rabbit', petName: 'Test', chips: ['Not eating or pooping'], text: 'seems a bit quiet'), region: 'US');
    expect(r.urgency, 'emergency');
    expect(r.guideIds, contains('stasis'));
  });
}
