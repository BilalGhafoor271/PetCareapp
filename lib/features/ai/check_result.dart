/// Urgency levels, least to most urgent.
const kUrgencyOrder = ['monitor', 'soon', 'today', 'emergency'];

/// What the owner described in a symptom check (Symptom check or Body map).
class TriageInput {
  TriageInput({required this.species, required this.petName, this.ageYears, this.chips = const [], this.text = '', this.duration = 'Today'});
  final String species;
  final String petName;
  final double? ageYears;
  final List<String> chips; // tapped signs and body-map signs
  final String text; // what the owner typed
  final String duration; // 'Today' | '2–3 days' | 'More than 3 days' ...

  Map<String, dynamic> toJson() => {'species': species, 'petName': petName, 'ageYears': ageYears, 'chips': chips, 'text': text, 'duration': duration};
  factory TriageInput.fromJson(Map<String, dynamic> j) => TriageInput(
      species: j['species'] ?? 'dog', petName: j['petName'] ?? 'your pet', ageYears: (j['ageYears'] as num?)?.toDouble(),
      chips: _strings(j['chips']), text: j['text'] ?? '', duration: j['duration'] ?? 'Today');
}

/// One possible cause from a check, most likely first.
class TriageCause {
  const TriageCause(this.name, {this.why = '', this.urgency = 'monitor'});
  final String name;
  final String why;
  final String urgency;
  Map<String, dynamic> toJson() => {'name': name, 'why': why, 'urgency': urgency};
}

/// The result of a symptom check, written by the AI (Ask Petlee's check mode) and saved to
/// Recent checks. Older checks saved by the earlier on-device engine still open (their causes
/// come back from `possibleCauses`).
class TriageResult {
  TriageResult({
    required this.urgency,
    required this.headline,
    required this.summary,
    this.flags = const [],
    this.now = const [],
    this.homeCare = const [],
    this.medicines = const [],
    this.medicineNote = '',
    this.goNowIf = const [],
    this.causes = const [],
    this.guideIds = const [],
    required this.input,
  });

  final String urgency; // monitor | soon | today | emergency
  final String headline;
  final String summary;
  final List<String> flags; // emergency signs found
  final List<String> now; // do this now
  final List<String> homeCare; // the next days
  final List<String> medicines; // over-the-counter, pet-safe products
  final String medicineNote; // how to use them safely for this pet
  final List<String> goNowIf; // get help immediately if
  final List<TriageCause> causes; // max 3, most likely first
  final List<String> guideIds; // first-aid guides (content.json GUIDES)
  final TriageInput input;

  List<String> get possibleCauses => [for (final c in causes) c.name];

  Map<String, dynamic> toJson() => {
        'urgency': urgency, 'headline': headline, 'summary': summary, 'flags': flags, 'now': now, 'homeCare': homeCare,
        'medicines': medicines, 'medicineNote': medicineNote, 'goNowIf': goNowIf, 'causes': [for (final c in causes) c.toJson()], 'possibleCauses': possibleCauses,
        'guideIds': guideIds, 'input': input.toJson(),
      };

  factory TriageResult.fromJson(Map<String, dynamic> j) {
    final causes = [
      for (final c in (j['causes'] as List?) ?? const [])
        if (c is Map && c['name'] is String) TriageCause(c['name'], why: c['why'] as String? ?? '', urgency: _urgency(c['urgency'])),
    ];
    return TriageResult(
      urgency: _urgency(j['urgency']),
      headline: j['headline'] as String? ?? '',
      summary: j['summary'] as String? ?? '',
      flags: _strings(j['flags']),
      // older saves kept the first steps in 'homeSteps'
      now: j.containsKey('now') ? _strings(j['now']) : _strings(j['homeSteps']).take(3).toList(),
      homeCare: j.containsKey('homeCare') ? _strings(j['homeCare']) : _strings(j['homeSteps']).skip(3).toList(),
      medicines: _strings(j['medicines']),
      medicineNote: j['medicineNote'] as String? ?? '',
      goNowIf: _strings(j['goNowIf']),
      causes: causes.isNotEmpty ? causes : [for (final n in _strings(j['possibleCauses'])) TriageCause(n)],
      guideIds: _strings(j['guideIds']),
      input: TriageInput.fromJson(((j['input'] as Map?) ?? const {}).cast<String, dynamic>()),
    );
  }
}

String _urgency(Object? v) => kUrgencyOrder.contains(v) ? v as String : 'monitor';
List<String> _strings(Object? v) => [for (final x in (v is List ? v : const [])) if (x is String && x.trim().isNotEmpty) x.trim()];
