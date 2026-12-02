import 'no_vet.dart';

/// One disease/condition from assets/data/conditions.json (86 conditions).
/// Short `q*` fields are what screens show; full lists stay behind "More information".
class Condition {
  Condition(this.m);
  final Map<String, dynamic> m;

  List<String> _l(String k) => ((m[k] as List?) ?? const []).cast<String>();

  String get id => m['id'];
  String get name => m['name'];

  /// Name without the bracketed medical term: "Upset stomach (mild gastroenteritis)" → "Upset stomach".
  String get shortName => name.replaceAll(RegExp(r'\s*\(.*?\)'), '');
  String get type => m['type'] ?? '';
  List<String> get groups => _l('groups');
  List<String> get species => _l('species');

  /// 'monitor' (treat at home) | 'soon' | 'today' | 'emergency'
  String get urgency => m['urgency'];
  List<String> get keywords => _l('keywords');
  String get about => m['about'] ?? '';
  String get explain => cleanProse(m['explain'] ?? '');
  String get short => cleanProse((m['short'] as String?)?.isNotEmpty == true ? m['short'] : about);
  List<String> get symptoms => _l('symptoms');
  List<String> get homeCare => cleanList(_l('home_care'));
  List<String> get prevention => cleanList(_l('prevention'));
  List<String> get seeVetIf => _l('see_vet_if');
  List<String> get never => cleanList(_l('never'));
  int? get ageMaxYears => (m['age_max'] as num?)?.toInt();
  double? get ageMax => (m['age_max'] as num?)?.toDouble();

  // short versions (3 / 3 / 3 / 2 items)
  List<String> get quickSymptoms => _l('q_symptoms').isNotEmpty ? _l('q_symptoms') : symptoms.take(3).toList();
  List<String> get quickSteps => cleanList(_l('q_steps')).isNotEmpty ? cleanList(_l('q_steps')) : homeCare.take(3).toList();
  List<String> get quickPrevent => cleanList(_l('q_prevent')).isNotEmpty ? cleanList(_l('q_prevent')) : prevention.take(3).toList();
  List<String> get quickVet => _l('q_vet').isNotEmpty ? _l('q_vet') : seeVetIf.take(2).toList();

  /// Over-the-counter (no prescription) medicines for a species. Never shown for emergencies.
  List<String> otc(String species) {
    final o = (m['otc'] as Map?)?.cast<String, dynamic>() ?? const {};
    return cleanList(((o[species] ?? o['default'] ?? const []) as List).cast<String>());
  }

  /// Prescription medicines (not shown in the app).
  List<String> vetMayUse(String species) {
    final o = (m['vet_may_use'] as Map?)?.cast<String, dynamic>() ?? const {};
    return ((o[species] ?? o['default'] ?? const []) as List).cast<String>();
  }

  bool appliesTo(String species) => this.species.contains(species);
}
