import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import 'no_vet.dart';
import 'condition.dart';

/// Offline symptom engine (no internet needed). A 1:1 port of the web app's on-device model
/// (ml/predict_json.py + ml/suggest.py + the JavaScript safety rules), checked by test/engine_test.dart
/// against the Python outputs so the answers stay identical.
///
///  1. [groupProbs]: TF-IDF + logistic regression → probability per body-system group (13 groups)
///  2. [suggest]: ranks conditions for a species/age (group score + keywords + symptom-list match)
///  3. safety rules: [redFlags] (emergency signs, incl. species-specific), [warningSigns] (→ "watch closely today")
///  4. [triage] in triage.dart combines everything into urgency + first aid + conditions.
class SymptomEngine {
  SymptomEngine._(
    Map<String, dynamic> model,
    Map<String, dynamic> conditions,
    this.content,
  ) {
    _groups = (model['groups'] as List).cast<String>();
    groupNames = (model['group_names'] as Map).cast<String, String>();
    _normalize = (model['normalize'] as List)
        .map((r) => (RegExp((r as List)[0] as String), r[1] as String))
        .toList();
    _word = _Part(model['word']);
    _char = _Part(model['char']);
    _intercept = (model['intercept'] as List)
        .map((e) => (e as num).toDouble())
        .toList();
    disclaimer = cleanProse(conditions['disclaimer'] ?? '');
    otcNote = cleanProse(((conditions['otc_note'] ?? '') as String).replaceAll(' or vet', ''));
    neverGiveMap = (conditions['never_give'] as Map).map(
      (k, v) => MapEntry(k as String, (v as List).cast<String>()),
    );
    all = (conditions['conditions'] as List)
        .map((c) => Condition((c as Map).cast<String, dynamic>()))
        .toList();
    _byId = {for (final c in all) c.id: c};
    for (final c in all) {
      _kw[c.id] = c.keywords.map(norm).toList();
      _sy[c.id] = stems(c.symptoms.join(' '));
    }
    RegExp re(Map r) => RegExp(
      r['pattern'] as String,
      caseSensitive: !(r['flags'] as String? ?? '').contains('i'),
    );
    _redFlags = (content['RED_FLAGS'] as List)
        .map((e) => (re((e as List)[0] as Map), e[1] as String))
        .toList();
    _warnings = (content['WARNING_SIGNS'] as List)
        .map((e) => (re((e as List)[0] as Map), e[1] as String))
        .toList();
    _flagGuides = (content['FLAG_GUIDES'] as List)
        .map((e) => (re((e as List)[0] as Map), e[1] as String))
        .toList();
    _guideConditions = (content['GUIDE_CONDITIONS'] as Map).map(
      (k, v) => MapEntry(k as String, (v as List).cast<String>()),
    );
    _speciesFlags = (content['SPECIES_FLAGS'] as List).map((e) {
      final m = (e as Map).cast<String, dynamic>();
      return _SpeciesFlag(
        m['label'],
        (m['species'] as List).cast<String>(),
        ((m['all'] as List?) ?? []).map((p) => RegExp(p as String)).toList(),
        ((m['none'] as List?) ?? []).map((p) => RegExp(p as String)).toList(),
      );
    }).toList();
    emergencySigns = (content['EMERGENCY_SIGNS'] as List).map((e) {
      final l = e as List;
      return (
        l[0] as String,
        l.length > 1 && l[1] != null ? (l[1] as List).cast<String>() : null,
      );
    }).toList();
  }

  static SymptomEngine? _instance;
  static SymptomEngine get instance => _instance!;

  /// Load from the bundled assets (call once at startup).
  static Future<SymptomEngine> load(Map<String, dynamic> content) async {
    final model = jsonDecode(
      await rootBundle.loadString('assets/data/model.json'),
    ) as Map<String, dynamic>;
    final conds = jsonDecode(
      await rootBundle.loadString('assets/data/conditions.json'),
    ) as Map<String, dynamic>;
    return _instance = SymptomEngine._(model, conds, content);
  }

  /// For tests (no Flutter asset bundle).
  static SymptomEngine fromJson(
    Map<String, dynamic> model,
    Map<String, dynamic> conditions,
    Map<String, dynamic> content,
  ) => _instance = SymptomEngine._(model, conditions, content);

  final Map<String, dynamic> content;
  late final List<String> _groups;
  late final Map<String, String> groupNames;
  late final List<(RegExp, String)> _normalize;
  late final _Part _word, _char;
  late final List<double> _intercept;
  late final String disclaimer, otcNote;
  late final Map<String, List<String>> neverGiveMap;
  late final List<Condition> all;
  late final Map<String, Condition> _byId;
  final Map<String, List<String>> _kw = {};
  final Map<String, Set<String>> _sy = {};
  late final List<(RegExp, String)> _redFlags, _warnings, _flagGuides;
  late final Map<String, List<String>> _guideConditions;
  late final List<_SpeciesFlag> _speciesFlags;

  /// Serious-sign buttons: (label, only these species or null for all).
  late final List<(String, List<String>?)> emergencySigns;

  Condition? condition(String id) => _byId[id];
  String groupName(String g) => groupNames[g] ?? g;
  List<String> neverGive(String species) =>
      cleanList([...?neverGiveMap['all'], ...?neverGiveMap[species]]);

  // ---------------------------------------------------------------- text features
  static final _wordRe = RegExp(r'[\p{L}\p{N}_]+', unicode: true);
  static final _space = RegExp(r'\s+');

  /// Lower-case + spelling/slang normalisation (puke → vomit, the runs → diarrhea...).
  String norm(String t) {
    var s = t.toLowerCase();
    for (final (re, rep) in _normalize) {
      s = s.replaceAll(re, rep);
    }
    return s;
  }

  List<String> _wordGrams(String t) {
    final w = _wordRe
        .allMatches(t)
        .map((m) => m.group(0)!)
        .where((x) => x.length >= 2)
        .toList();
    final out = [...w];
    for (var i = 0; i + 1 < w.length; i++) {
      out.add('${w[i]} ${w[i + 1]}');
    }
    return out;
  }

  List<String> _charGrams(String t, [int lo = 3, int hi = 5]) {
    final out = <String>[];
    for (final raw in t.split(_space)) {
      if (raw.isEmpty) continue;
      final w = ' $raw ';
      for (var n = lo; n <= hi; n++) {
        var off = 0;
        out.add(w.substring(0, math.min(n, w.length)));
        while (off + n < w.length) {
          off++;
          out.add(w.substring(off, off + n));
        }
        if (off == 0) break;
      }
    }
    return out;
  }

  List<(int, double)> _tfidf(List<String> grams, _Part part) {
    final tf = <int, int>{};
    for (final g in grams) {
      final j = part.idx[g];
      if (j != null) tf[j] = (tf[j] ?? 0) + 1;
    }
    final v = <(int, double)>[];
    var s2 = 0.0;
    tf.forEach((j, n) {
      final x = (1 + math.log(n)) * part.idf[j];
      v.add((j, x));
      s2 += x * x;
    });
    final s = math.sqrt(s2) == 0 ? 1.0 : math.sqrt(s2);
    return [for (final (j, x) in v) (j, x / s)];
  }

  /// Probability (0..1) per body-system group, scored independently (they don't add up to 1).
  Map<String, double> groupProbs(String text) {
    final t = norm(text);
    final vw = _tfidf(_wordGrams(t), _word), vc = _tfidf(_charGrams(t), _char);
    final p = <String, double>{};
    for (var k = 0; k < _groups.length; k++) {
      var z = _intercept[k];
      for (final (j, x) in vw) {
        z += x * _word.coef[k][j];
      }
      for (final (j, x) in vc) {
        z += x * _char.coef[k][j];
      }
      p[_groups[k]] = 1 / (1 + math.exp(-z));
    }
    return p;
  }

  // ---------------------------------------------------------------- condition ranking
  static final _stop = 'with that this have been from they when your what about just very more than into over also after some them their there then only like keeps since today yesterday days week weeks hours little really still dont doesnt cant isnt wont will would could should does doing being every night morning lately again much many keep seems seem looks look around getting'
      .split(' ')
      .toSet();
  static final _pets = 'dogs cats rabbits rabbit bunny puppy puppies kitten kittens guinea piggy hamster hamsters ferret ferrets'
      .split(' ')
      .toSet();
  static final _az = RegExp(r'[a-z]+');

  /// Word stems (first 5 letters) used to match the owner's words against a condition's symptom list.
  Set<String> stems(String t) => _az
      .allMatches(norm(t))
      .map((m) => m.group(0)!)
      .where((w) => w.length >= 4 && !_stop.contains(w) && !_pets.contains(w))
      .map((w) => w.substring(0, math.min(5, w.length)))
      .toSet();

  static bool _kwMatch(String k, List<String> ws) =>
      k.split(_space).every((kw) {
        final pre = kw.substring(
          0,
          math.min(kw.length, math.max(4, kw.length - 2)),
        );
        return ws.any((w) => w.startsWith(pre));
      });

  static double _fixed3(double x) => double.parse(x.toStringAsFixed(3));

  /// Rank conditions for [species] (and [ageYears], to skip e.g. parvo for adult dogs). Returns null for empty text.
  SuggestResult? suggest(
    String text,
    String species, {
    int n = 3,
    double? ageYears,
  }) {
    if (text.trim().isEmpty) return null;
    final p = groupProbs(text);
    final ws = _wordRe.allMatches(norm(text)).map((m) => m.group(0)!).toList();
    final q = stems(text);
    final scored = <ScoredCondition>[];
    for (final c in all) {
      if (!c.species.contains(species)) continue;
      if (ageYears != null && c.ageMax != null && ageYears > c.ageMax!) {
        continue;
      }
      var g = -1.0;
      for (var i = 0; i < c.groups.length; i++) {
        g = math.max(g, (p[c.groups[i]] ?? 0) * (i == 0 ? 1 : 0.9));
      }
      final hits = _kw[c.id]!.where((k) => _kwMatch(k, ws)).length;
      var common = 0;
      for (final x in q) {
        if (_sy[c.id]!.contains(x)) common++;
      }
      final sym = q.isEmpty ? 0.0 : common / math.max(3, q.length);
      scored.add(
        ScoredCondition(
          c,
          _fixed3(g + 0.15 * math.min(hits, 3) + 0.3 * sym),
          hits,
          _fixed3(g),
        ),
      );
    }
    if (scored.isEmpty) return null;
    stableSortDesc(scored, (s) => s.score);
    final gs = p.entries.toList();
    stableSortDesc(gs, (e) => e.value);
    return SuggestResult(
      species,
      scored.take(n).toList(),
      gs.take(3).map((e) => (e.key, e.value)).toList(),
    );
  }

  // ---------------------------------------------------------------- safety rules
  /// General emergency signs found in the text (e.g. "Possible poisoning", "Seizure").
  List<String> generalRedFlags(String text) {
    final out = <String>[];
    for (final (re, label) in _redFlags) {
      if (re.hasMatch(text) && !out.contains(label)) out.add(label);
    }
    return out;
  }

  /// Species- and sex-specific emergency signs (male cat straining, dog flea product on a cat...).
  List<String> speciesRedFlags(String text, String species) {
    final t = text.toLowerCase(), out = <String>[];
    for (final f in _speciesFlags) {
      if (f.species.contains(species) &&
          f.all.every((r) => r.hasMatch(t)) &&
          !f.none.any((r) => r.hasMatch(t))) {
        out.add(f.label);
      }
    }
    return out;
  }

  /// Serious-sign buttons available for a species.
  List<String> emergencySignsFor(String species) => [
    for (final (l, only) in emergencySigns)
      if (only == null || only.contains(species)) l,
  ];

  /// All emergency flags (tapped serious-sign buttons + text rules), de-duplicated.
  List<String> redFlags(
    String text,
    String species, {
    Iterable<String> chips = const [],
  }) {
    final labels = emergencySigns.map((e) => e.$1).toSet();
    return mergeFlags([
      chips.where(labels.contains).toList(),
      generalRedFlags(text),
      speciesRedFlags(text, species),
    ]);
  }

  static List<String> mergeFlags(List<List<String>> lists) {
    final all = <String>[];
    for (final l in lists) {
      for (final f in l) {
        if (!all.contains(f)) all.add(f);
      }
    }
    return all
        .where((f) => !all.any((g) => g != f && g.startsWith(f)))
        .toList();
  }

  /// Warning signs (on normalised text) that mean "watch closely today" even for usually-mild conditions.
  List<String> warningSigns(String normalisedText) => [
    for (final (re, l) in _warnings)
      if (re.hasMatch(normalisedText)) l,
  ];

  /// First-aid guide ids for emergency flags (max 2), e.g. ['seizure'].
  List<String> firstAidGuideIds(List<String> flags) {
    final ids = <String>[];
    for (final f in flags) {
      for (final (re, g) in _flagGuides) {
        if (re.hasMatch(f)) {
          if (!ids.contains(g)) ids.add(g);
          break;
        }
      }
    }
    return ids.take(2).toList();
  }

  /// Conditions that should lead the list when these flags fired (so "Most likely" agrees with the first aid).
  List<String> flagConditions(List<String> flags) {
    final ids = <String>[];
    for (final f in flags) {
      for (final (re, g) in _flagGuides) {
        if (re.hasMatch(f)) {
          for (final c in _guideConditions[g] ?? const <String>[]) {
            if (!ids.contains(c)) ids.add(c);
          }
          break;
        }
      }
    }
    return ids;
  }
}

class _Part {
  _Part(dynamic j) {
    final m = (j as Map).cast<String, dynamic>();
    final terms = (m['terms'] as List).cast<String>();
    idx = {for (var i = 0; i < terms.length; i++) terms[i]: i};
    idf = (m['idf'] as List).map((e) => (e as num).toDouble()).toList();
    coef = (m['coef'] as List)
        .map((r) => (r as List).map((e) => (e as num).toDouble()).toList())
        .toList();
  }
  late final Map<String, int> idx;
  late final List<double> idf;
  late final List<List<double>> coef;
}

class _SpeciesFlag {
  _SpeciesFlag(this.label, this.species, this.all, this.none);
  final String label;
  final List<String> species;
  final List<RegExp> all, none;
}

class ScoredCondition {
  ScoredCondition(this.condition, this.score, this.hits, this.gp);
  final Condition condition;
  final double score;
  final int hits; // keyword matches
  final double gp; // group probability part
  String get id => condition.id;
}

class SuggestResult {
  SuggestResult(this.species, this.conditions, this.groups);
  final String species;
  List<ScoredCondition> conditions;
  final List<(String, double)> groups; // top 3 body-system groups
}

/// Stable descending sort (Dart's List.sort is not guaranteed stable; ties must keep their original order).
void stableSortDesc<T>(List<T> list, double Function(T) key) {
  final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
  indexed.sort((a, b) {
    final c = key(b.$2).compareTo(key(a.$2));
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  for (var i = 0; i < list.length; i++) {
    list[i] = indexed[i].$2;
  }
}
