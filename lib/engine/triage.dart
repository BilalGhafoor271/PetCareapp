import 'symptom_engine.dart';

/// Urgency levels, least to most urgent. 'monitor' is shown to owners as "Treat at home".
const kUrgencyOrder = ['monitor', 'soon', 'today', 'emergency'];

/// Result of an offline symptom check (what the AI tab's result screen shows).
class TriageResult {
  TriageResult({
    required this.urgency,
    required this.headline,
    required this.summary,
    required this.flags,
    required this.warnings,
    required this.possibleCauses,
    required this.homeSteps,
    required this.goNowIf,
    required this.costLow,
    required this.costHigh,
    required this.costCovers,
    required this.vetQuestions,
    required this.conditions,
    required this.groups,
    required this.guideIds,
    required this.input,
  });

  final String urgency; // monitor | soon | today | emergency
  final String headline;
  final String summary;
  final List<String> flags; // emergency signs found
  final List<String> warnings; // signs to watch closely today
  final List<String> possibleCauses;
  final List<String> homeSteps;
  final List<String> goNowIf;
  final double costLow, costHigh;
  final String costCovers;
  final List<String> vetQuestions;
  final List<ScoredCondition> conditions; // max 3, most likely first
  final List<(String, double)> groups;
  final List<String> guideIds; // first-aid guides for the flags (content.json GUIDES)
  final TriageInput input;

  Map<String, dynamic> toJson() => {
        'urgency': urgency, 'headline': headline, 'summary': summary, 'flags': flags, 'warnings': warnings,
        'possibleCauses': possibleCauses, 'homeSteps': homeSteps, 'goNowIf': goNowIf,
        'costLow': costLow, 'costHigh': costHigh, 'costCovers': costCovers, 'vetQuestions': vetQuestions,
        'conditions': conditions.map((c) => {'id': c.id, 'score': c.score, 'hits': c.hits, 'gp': c.gp}).toList(),
        'groups': groups.map((g) => [g.$1, g.$2]).toList(), 'guideIds': guideIds, 'input': input.toJson(),
      };

  /// Rebuild a saved result (conditions are looked up again in the engine).
  factory TriageResult.fromJson(Map<String, dynamic> j) {
    final e = SymptomEngine.instance;
    List<String> l(String k) => ((j[k] as List?) ?? []).cast<String>();
    return TriageResult(
      urgency: j['urgency'], headline: j['headline'] ?? '', summary: j['summary'] ?? '', flags: l('flags'), warnings: l('warnings'),
      possibleCauses: l('possibleCauses'), homeSteps: l('homeSteps'), goNowIf: l('goNowIf'),
      costLow: (j['costLow'] as num?)?.toDouble() ?? 0, costHigh: (j['costHigh'] as num?)?.toDouble() ?? 0, costCovers: j['costCovers'] ?? '',
      vetQuestions: l('vetQuestions'),
      conditions: [
        for (final c in (j['conditions'] as List? ?? []))
          if (e.condition(c['id']) != null) ScoredCondition(e.condition(c['id'])!, (c['score'] as num).toDouble(), c['hits'] ?? 0, (c['gp'] as num?)?.toDouble() ?? 0)
      ],
      groups: [for (final g in (j['groups'] as List? ?? [])) (g[0] as String, (g[1] as num).toDouble())],
      guideIds: l('guideIds'),
      input: TriageInput.fromJson((j['input'] as Map? ?? {}).cast<String, dynamic>()),
    );
  }
}

class TriageInput {
  TriageInput({required this.species, required this.petName, this.ageYears, this.chips = const [], this.text = '', this.duration = 'Today'});
  final String species;
  final String petName;
  final double? ageYears;
  final List<String> chips; // tapped symptom / serious-sign buttons and body-map signs
  final String text; // what the owner typed
  final String duration; // 'Just now' | 'Today' | '1 day' | '2–3 days' | 'More than 3 days' | 'On and off for weeks'

  Map<String, dynamic> toJson() => {'species': species, 'petName': petName, 'ageYears': ageYears, 'chips': chips, 'text': text, 'duration': duration};
  factory TriageInput.fromJson(Map<String, dynamic> j) => TriageInput(
      species: j['species'] ?? 'dog', petName: j['petName'] ?? 'your pet', ageYears: (j['ageYears'] as num?)?.toDouble(),
      chips: ((j['chips'] as List?) ?? []).cast<String>(), text: j['text'] ?? '', duration: j['duration'] ?? 'Today');
}

/// Offline triage, same decision logic as the tested web app (runTriage + deviceTriage + offline rules).
TriageResult runTriage(TriageInput input, {required String region, double regionFactor = 1, double regionStep = 1}) {
  final e = SymptomEngine.instance;
  final n = input.petName;
  final allText = '${input.chips.join(' ')} ${input.text}';
  final flags = e.redFlags(allText, input.species, chips: input.chips);

  // ranked conditions; next to an emergency sign never show a mild condition as the closest match
  var ml = e.suggest([...input.chips, input.text].join('. '), input.species, n: 500, ageYears: input.ageYears);
  if (ml != null) {
    if (flags.isNotEmpty) {
      final pref = e.flagConditions(flags);
      ml.conditions = ml.conditions.where((c) => pref.contains(c.id) || (['emergency', 'today'].contains(c.condition.urgency) && (c.hits > 0 || c.gp >= 0.5))).toList();
      stableSortDesc(ml.conditions, (c) => pref.contains(c.id) ? 1.0 : 0.0);
    }
    ml.conditions = ml.conditions.take(3).toList();
    if (ml.conditions.isEmpty) ml = null;
  }

  // base offline rules (used when no condition matches)
  final low = allText.toLowerCase();
  var u = 'monitor';
  if (e.generalRedFlags(low).isNotEmpty || flags.isNotEmpty) {
    u = 'emergency';
  } else if (RegExp(r'blood|black stool|tarry|not eating|lethargic|weak|eye|yellow|jaundice|swelling|pain|crying').hasMatch(low) ||
      (RegExp(r'vomit|diarrh').hasMatch(low) && ['2–3 days', 'More than 3 days'].contains(input.duration))) {
    u = 'today';
  } else if (RegExp(r'vomit|diarrh|limp|itch|scratch|ear|cough|sneez|drinking|pee|lump|skin|teeth').hasMatch(low)) {
    u = 'soon';
  }
  const goNowBase = ['Breathing gets harder or gums look pale/blue', 'They collapse or have a seizure', 'They cannot keep water down'];
  const vetQs = ['What is most likely, and what else could it be?', 'Which tests are needed today, and which can wait?', 'What will the total cost be, and is there a lower-cost option?'];
  String headline(String u) => switch (u) {
        'emergency' => '$n may need emergency care',
        'today' => '$n needs close care today',
        'soon' => 'Keep caring for $n at home and watch closely',
        _ => '$n can most likely be treated at home',
      };
  (double, double) cost(String u) {
    final table = (e.content['DEMO_COST'] as Map)[region] as Map?;
    final r = ((table ?? (e.content['DEMO_COST'] as Map)['US']) as Map)[u] as List;
    if (table != null) return ((r[0] as num).toDouble(), (r[1] as num).toDouble());
    double conv(num x) => (x * regionFactor / regionStep).roundToDouble() * regionStep;
    return (conv(r[0] as num), conv(r[1] as num));
  }

  if (ml == null) {
    final c = cost(u);
    return TriageResult(
      urgency: u, headline: headline(u),
      summary: u == 'emergency' ? 'One or more signs you described can be life-threatening. Start first aid now and use SOS to get help.' : 'We could not match this to a specific condition. Here is general guidance.',
      flags: flags, warnings: const [],
      possibleCauses: u == 'emergency' ? const ['Signs like these can come from serious conditions that need fast treatment.'] : const ['Upset stomach, minor injury or irritation are common reasons.'],
      homeSteps: u == 'emergency' ? const ['Keep your pet calm, warm and still.', 'Bring any packaging if they ate something.', 'Use SOS to call a helpline.'] : const ['Make sure fresh water is available.', 'Log symptoms daily in Health, with photos.', 'Do not give human medicines.'],
      goNowIf: goNowBase, costLow: c.$1, costHigh: c.$2, costCovers: 'Rough range for this level of urgency, not real pricing data.',
      vetQuestions: vetQs, conditions: const [], groups: const [], guideIds: e.firstAidGuideIds(flags), input: input,
    );
  }

  // condition-driven urgency (deviceTriage)
  final top = ml.conditions.first;
  var topU = top.condition.urgency;
  if (topU == 'emergency' && flags.isEmpty && top.hits <= 0) topU = 'today'; // a guess alone is not an emergency
  final warn = e.warningSigns(e.norm('${input.chips.join(' ')} ${input.text}'));
  u = topU;
  if (warn.isNotEmpty && kUrgencyOrder.indexOf(u) < 2) u = 'today';
  if (u == 'monitor' && ['More than 3 days', 'On and off for weeks'].contains(input.duration)) u = 'soon';
  if (flags.isNotEmpty) u = 'emergency';
  final area = e.groupName(ml.groups.first.$1).split(' (').first.toLowerCase();
  final topName = top.condition.name.toLowerCase();
  final c = cost(u);
  return TriageResult(
    urgency: u,
    headline: headline(u),
    summary: flags.isEmpty && warn.isNotEmpty && kUrgencyOrder.indexOf(topU) < 2
        ? 'Usually treatable at home, but watch ${warn.join(', ').toLowerCase()} closely today. Closest match: $topName.'
        : flags.isNotEmpty
            ? 'Emergency sign: ${flags.join(', ').toLowerCase()}. Start first aid now; $topName is one possible reason.'
            : 'This sounds most like a problem with: $area. Closest match: $topName.',
    flags: flags,
    warnings: warn,
    possibleCauses: ml.conditions.map((c) => c.condition.name).toList(),
    homeSteps: [...top.condition.homeCare, 'Log symptoms daily in Health, with photos.'],
    goNowIf: [...top.condition.seeVetIf, ...goNowBase].take(6).toList(),
    costLow: c.$1,
    costHigh: c.$2,
    costCovers: 'Rough range for this level of urgency, not real pricing data.',
    vetQuestions: vetQs,
    conditions: ml.conditions,
    groups: ml.groups,
    guideIds: e.firstAidGuideIds(flags),
    input: input,
  );
}
