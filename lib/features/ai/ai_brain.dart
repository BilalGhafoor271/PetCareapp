import '../../core/routes.dart';
import '../../engine/allergy.dart';
import '../../data/repo.dart';
import '../../engine/condition.dart';
import '../../engine/symptom_engine.dart';
import '../../engine/triage.dart';
import '../../engine/no_vet.dart';
import 'ai_store.dart';

/// What the offline assistant knows about the pet it is talking about.
class AiPetInfo {
  const AiPetInfo({
    required this.name,
    required this.species,
    this.ageYears,
    this.weightKg,
    this.allergies = '',
    this.male = true,
    this.breed = '',
  });
  final String name;
  final String species;
  final double? ageYears;
  final double? weightKg;
  final String allergies;
  final bool male;
  final String breed;

  String get he => male ? 'he' : 'she';
  String get his => male ? 'his' : 'her';
  String get him => male ? 'him' : 'her';
}

/// Region info the triage needs (price ranges are not shown, but runTriage wants them).
class AiRegion {
  const AiRegion({this.code = 'US', this.factor = 1, this.step = 1});
  final String code;
  final double factor, step;
}

/// Food verdict for one species.
class FoodVerdict {
  FoodVerdict(this.name, this.aliases, this.level, this.note);
  final String name;
  final List<String> aliases;
  final String level; // 's' safe | 'c' caution | 't' toxic
  final String note;
}

/// The offline "AI": no network, no model calls. It routes each message to the bundled
/// symptom engine, the food list or the first-aid guides, and writes a short plain answer.
class AiBrain {
  AiBrain(this.engine);
  final SymptomEngine engine;

  Map<String, dynamic> get content => engine.content;

  // ---------------------------------------------------------------- food
  List<String> get foodSpecies =>
      ((content['FOOD_SP'] as List?) ?? const []).cast<String>();

  /// Level label from FOOD_LV ("Toxic", "Limit or avoid", "Safe in small amounts").
  String foodLevelLabel(String lv) =>
      (((content['FOOD_LV'] as Map?)?[lv] as List?)?.first as String?) ?? lv;

  /// All foods with the verdict for [species] ('other' gets the strictest level of any species).
  List<FoodVerdict> foods(String species) {
    final sp = foodSpecies;
    final i = sp.indexOf(species);
    return [
      for (final f in (content['FOODS'] as List).cast<List>())
        FoodVerdict(
          f[0] as String,
          (f[1] as String)
              .split(',')
              .map((s) => s.trim().toLowerCase())
              .where((s) => s.isNotEmpty)
              .toList(),
          i >= 0 ? (f[2] as String)[i] : _strictest(f[2] as String),
          f[3] as String,
        ),
    ];
  }

  static String _strictest(String levels) =>
      levels.contains('t') ? 't' : (levels.contains('c') ? 'c' : 's');

  /// Search foods by name or alias.
  List<FoodVerdict> searchFoods(String q, String species) {
    final s = q.trim().toLowerCase();
    final all = foods(species);
    if (s.isEmpty) return all;
    return all
        .where(
          (f) =>
              f.name.toLowerCase().contains(s) ||
              f.aliases.any(
                (a) => a.contains(s) || s.contains(a) && a.length >= 3,
              ),
        )
        .toList();
  }

  /// The food named in a message, if any (longest alias wins; generic words like "fruit" lose).
  FoodVerdict? foodIn(String text, String species) {
    final t = ' ${text.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), ' ')} ';
    FoodVerdict? best;
    var bestLen = 0;
    const generic = {
      'fruit',
      'vegetable',
      'nut',
      'plant',
      'flower',
      'medicine',
      'meat',
      'poison',
      'seed',
      'spice',
      'candy',
      'stone',
      'pit',
    };
    for (final f in foods(species)) {
      for (final a in [f.name.toLowerCase().split(' (').first, ...f.aliases]) {
        if (a.length < 3) continue;
        final hit = RegExp('\\b${RegExp.escape(a)}(s|es)?\\b').hasMatch(t);
        if (!hit) continue;
        final len = generic.contains(a) ? 1 : a.length;
        if (len > bestLen) {
          best = f;
          bestLen = len;
        }
      }
    }
    if (bestLen == 1 && t.trim().split(' ').length > 4) {
      return null; // only a generic word like "fruit" in a long message
    }
    return best;
  }

  // ---------------------------------------------------------------- first aid
  List<Map<String, dynamic>> get guides =>
      ((content['GUIDES'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(cleanGuide)
          .toList();
  Map<String, dynamic>? guide(String id) =>
      guides.where((g) => g['id'] == id).firstOrNull;

  static final _guideWords = <(RegExp, String)>[
    (RegExp(r'\bcpr\b|not breathing|stopped breathing|no heartbeat'), 'cpr'),
    (RegExp(r'chok|stuck in (his|her|the) throat'), 'choke'),
    (RegExp(r'heat ?stroke|overheat|too hot|hot car'), 'heat'),
    (RegExp(r'bleed|blood everywhere'), 'bleed'),
    (RegExp(r'seizure|fitting|having a fit|convuls'), 'seizure'),
    (RegExp(r'bloat'), 'bloat'),
    (RegExp(r"can'?t pee|cannot pee|not peeing|blocked"), 'block'),
    (RegExp(r'\bburn'), 'burn'),
    (RegExp(r'broken (leg|bone|paw)|fracture'), 'fracture'),
    (RegExp(r'\bsting|\bstung|\bbee\b|wasp'), 'sting'),
    (
      RegExp(
        r'breathing (trouble|hard|difficult)|struggling to breathe|can.?t breathe',
      ),
      'breath',
    ),
    (RegExp(r'collaps|can.?t stand'), 'collapse'),
    (
      RegExp(r'hit by a car|car accident|fell (from|off|down)|\bfall from'),
      'trauma',
    ),
    (RegExp(r'swallow'), 'swallow'),
    (
      RegExp(
        r'eye injur|scratched (his|her|the) eye|something in (his|her|the) eye',
      ),
      'eye',
    ),
    (RegExp(r'low blood sugar|hypoglyc'), 'sugar'),
    (RegExp(r'caught by|attacked by (a|the) (cat|dog|fox)'), 'predator'),
    (
      RegExp(r'tick paralys|remove a tick|tick removal|pull (out )?a tick'),
      'tick',
    ),
    (RegExp(r'poison|toxic'), 'poison'),
  ];

  static final _firstAidAsk = RegExp(
    r'first aid|what (do|should) i do|how (do|to) (i )?(help|treat|stop|remove)|help!|emergency',
  );

  /// First-aid guide matching a message, or null.
  String? guideIn(String text) {
    final t = text.toLowerCase();
    for (final (re, id) in _guideWords) {
      if (re.hasMatch(t)) return id;
    }
    return null;
  }

  // ---------------------------------------------------------------- symptoms
  static final _symptomWords = RegExp(
    r'vomit|throw(ing|s)? up|threw up|\bpuk|\bsick\b|diarr|\bloose\b|runny|\bpoo(p|ps|s)?\b|stool|\bitch|scratch|\blick|limp|cough|sneez|letharg|tired|\bweak|not eating|off (his|her) food|won.?t eat|\beyes?\b|\bears?\b|\blump|\bbump|\brash|\bred\b|swell|swollen|\bpain|\bhurt|bleed|blood|\bpee|urin|drool|breath|seiz|shak|smell|discharge|hair loss|\bbald|\bflea|\bticks?\b|\bworms?\b|\bmites?\b|wound|\bcut\b|\bbite|bitten|drinking|thirst|tremb|wheez|\bgag|retch|constipat|strain|hiding|crying|whin|squint|cloudy|bloat|\bfever|\bhot ears',
  );

  bool looksLikeSymptoms(String text, SuggestResult? sug) {
    if (_symptomWords.hasMatch(text.toLowerCase())) return true;
    final top = sug?.conditions.firstOrNull;
    return top != null && top.hits > 0;
  }

  /// Live suggestions while typing: top conditions (null when nothing useful).
  List<ScoredCondition> liveSuggest(
    String text,
    String species, {
    double? ageYears,
    int n = 3,
  }) {
    if (text.trim().length < 3) return const [];
    final r = engine.suggest(text, species, n: n, ageYears: ageYears);
    if (r == null) return const [];
    if (!looksLikeSymptoms(text, r)) return const [];
    return r.conditions;
  }

  TriageResult triage(
    AiPetInfo pet,
    String text, {
    List<String> chips = const [],
    String duration = 'Today',
    AiRegion region = const AiRegion(),
  }) => runTriage(
    TriageInput(
      species: pet.species,
      petName: pet.name,
      ageYears: pet.ageYears,
      chips: chips,
      text: text,
      duration: duration,
    ),
    region: region.code,
    regionFactor: region.factor,
    regionStep: region.step,
  );

  /// OTC (no prescription) medicine names, never for emergencies.
  List<String> otcFor(Condition c, String species) =>
      c.urgency == 'emergency' ? const [] : c.otc(species);

  // ---------------------------------------------------------------- general questions
  String? _general(String t, AiPetInfo p) {
    final age = p.ageYears;
    final stage = _stage(p.species, age);
    if (RegExp(r'exercise|walk|active|play').hasMatch(t)) {
      return switch (p.species) {
        'dog' => switch (stage) {
          'young' => 'Puppies need short play sessions: about 5 minutes per month of age, twice a day. Lots of naps too.',
          'senior' =>
            'Gentle walks, about 30–40 minutes a day split in two. Let ${p.name} set the pace.',
          _ =>
            'About 60–90 minutes a day for ${p.name}: two walks plus a game of fetch or sniffing. ${p.breed.toLowerCase().contains('beagle') ? 'Beagles love sniff walks.' : ''}'
                .trim(),
        },
        'cat' =>
          'Two or three play sessions of 10 minutes a day. Wand toys and climbing keep ${p.name} fit.',
        'rabbit' || 'guinea' => 'At least 3–4 hours a day out of the hutch, with space to run and hide.',
        'hamster' =>
          'A solid wheel (no gaps) and a big cage. Hamsters run at night.',
        'ferret' =>
          'At least 4 hours of supervised play out of the cage each day.',
        _ => 'Daily play and space to move keep most pets healthy.',
      };
    }
    if (RegExp(
      r'how much (food|should|to feed|does)|how (often|many times) .*(feed|eat)|feeding|portion',
    ).hasMatch(t)) {
      final meals = switch (p.species) {
        'dog' => stage == 'young' ? '3–4 small meals a day' : '2 meals a day',
        'cat' =>
          stage == 'young' ? '4 small meals a day' : '2–3 small meals a day',
        'rabbit' || 'guinea' => 'Unlimited hay, a handful of fresh greens and a small spoon of pellets daily',
        _ => 'Small fresh portions every day',
      };
      return '$meals. Use the amount on the food pack for ${p.weightKg != null ? '${p.weightKg!.toStringAsFixed(1)} kg' : "${p.his} weight"} and adjust so you can feel the ribs.';
    }
    if (RegExp(
      r'what (should|can|do) (he|she|it|they|i|\w+) (eat|feed)|eat instead|what food|diet|bland',
    ).hasMatch(t)) {
      final avoid = p.allergies.isEmpty
          ? ''
          : ' Skip ${p.allergies.toLowerCase()}.';
      return switch (p.species) {
        'dog' =>
          'Upset tummy: small bland meals, like rice with boiled turkey or white fish. Normal days: a complete dog food for ${p.his} age.$avoid',
        'cat' =>
          'Upset tummy: small meals of plain cooked fish or turkey. Normal days: a complete cat food, ideally some wet food.$avoid',
        'rabbit' || 'guinea' =>
          'Unlimited hay first, then fresh greens and a few pellets. Keep ${p.him} eating.$avoid',
        _ =>
          'A complete food made for ${p.species == 'other' ? 'your pet' : '${p.species}s'}, plus fresh water.$avoid',
      };
    }
    if (RegExp(r'bath|wash|groom|brush (his|her|the)? ?(coat|fur|hair)')
        .hasMatch(t)) {
      return switch (p.species) {
        'dog' => 'Brush once or twice a week. Bath only when dirty, about once a month, with a dog shampoo.',
        'cat' => 'Cats groom themselves. Brush weekly (daily for long hair). Baths are rarely needed.',
        _ =>
          'Small pets should not be bathed. Spot-clean and keep bedding dry.',
      };
    }
    if (RegExp(r'teeth|tooth|dental').hasMatch(t) &&
        !RegExp(r'broken|bleed|pain').hasMatch(t)) {
      return 'Brush ${p.his} teeth with pet toothpaste a few times a week. Never use human toothpaste.';
    }
    if (RegExp(r'nail|claw').hasMatch(t) &&
        !RegExp(r'broken|bleed|torn').hasMatch(t)) {
      return 'Trim nails every 3–4 weeks. Cut only the tip and avoid the pink quick.';
    }
    if (RegExp(r'vaccin|jab|shot').hasMatch(t)) {
      final v =
          ((content['VAXS'] as Map?)?[p.species] as List?)?.cast<String>() ??
          const [];
      return v.isEmpty
          ? 'Track ${p.name}\'s vaccines in Health.'
          : 'Usual vaccines for a ${p.species}: ${v.join(', ')}. Track them in Health.';
    }
    if (RegExp(r'^(hi|hello|hey|thanks|thank you)\b').hasMatch(t)) {
      return t.startsWith('thank')
          ? 'Any time. I am here if anything changes with ${p.name}.'
          : 'Hi! Tell me what is going on with ${p.name}, or ask about food or first aid.';
    }
    return null;
  }

  static String _stage(String species, double? age) {
    if (age == null) return 'adult';
    if (age < 1) return 'young';
    final senior = switch (species) {
      'dog' => 8.0,
      'cat' => 10.0,
      'rabbit' => 6.0,
      'guinea' => 5.0,
      'hamster' => 1.5,
      'ferret' => 5.0,
      _ => 8.0,
    };
    return age >= senior ? 'senior' : 'adult';
  }

  static String stageOf(String species, double? age) => _stage(species, age);

  // ---------------------------------------------------------------- memory
  /// Facts worth remembering from what the owner wrote.
  List<String> factsIn(String text) {
    final t = text.trim();
    final out = <String>[];
    final allergy = RegExp(
      r'allergic to ([a-z ]{3,30}?)(?:[.,!]|$| and )',
      caseSensitive: false,
    ).firstMatch(t);
    if (allergy != null) out.add('Allergic to ${allergy.group(1)!.trim()}');
    final med = RegExp(
      r'(?:takes|is on|on medication|on meds) ([a-z0-9 ]{3,30}?)(?:[.,!]|$)',
      caseSensitive: false,
    ).firstMatch(t);
    if (med != null &&
        !RegExp(r'^(a |the )?(walk|diet)')
            .hasMatch(med.group(1)!.toLowerCase())) {
      out.add('Takes ${med.group(1)!.trim()}');
    }
    final loves = RegExp(
      r'(?:loves|likes) ([a-z ]{3,30}?)(?:[.,!]|$)',
      caseSensitive: false,
    ).firstMatch(t);
    if (loves != null) out.add('Loves ${loves.group(1)!.trim()}');
    return out;
  }

  // ---------------------------------------------------------------- tools by name
  static final _tools = <(RegExp, String, String Function(AiPetInfo), String)>[
    (RegExp(r'^(i want to |i wanna |can you |please |how do i )?(check|look at) (his|her|its|my (dog|cat|pet|rabbit).?s|the|\w+.?s) (eyes?|ears?|paws?|mouth|teeth|skin|coat|belly|tummy|legs?|tail)\??$'), 'Open body map', (p) => 'Tap that spot on ${p.name} in the body map, then pick what you see.', Routes.bodyMap),
    (RegExp(r'body ?map|where (does|is) (it|he|she) hurt|which (body )?part|tap where'), 'Open body map', (p) => 'Tap the spot where ${p.name} has a problem, then pick what you see.', Routes.bodyMap),
    (RegExp(r'symptoms? check(er)?|check (his |her |my |the |my pet.?s |\w+.?s )?symptoms?|^check (my )?(dog|cat|pet|rabbit)$'), 'Open symptom check', (p) => 'Type or tap what you see and I will tell you how urgent it is.', Routes.symptomCheck),
    (RegExp(r'food ?check(er)?|check (a |the |some )?food|food (list|safety)|safe foods?'), 'Open food check', (p) => 'Search any food to see if ${p.name} can eat it.', Routes.food),
    (RegExp(r'^(open |show )?(the )?first ?aid( guides?| list)?$|first ?aid guides'), 'Open first aid', (p) => 'Pick a guide for step-by-step help.', Routes.firstAid),
    (RegExp(r'^(open |call )?(sos|helplines?|emergency( help| numbers?)?)$'), 'Open SOS', (p) => 'Helplines and urgent first aid are here.', Routes.sos),
    (RegExp(r'\b(explain|understand|read|check|scan|what.?s (on|in))\b.{0,20}\b(bill|invoice|receipt)s?\b|^(bill|invoice) (explainer|check)|\bbill explainer\b'), 'Explain a bill', (p) => 'Take a photo of the bill or choose a PDF. I will explain every line in plain words.', Routes.bill),
    (RegExp(r'(past|recent|old|my) checks|check history|^history$'), 'Open check history', (p) => 'Here are ${p.name}\'s past checks.', Routes.aiHistory),
  ];

  /// (reply, button label, route) when the message names a tool and nothing more specific.
  (String, String, String)? toolIn(String t, AiPetInfo pet) {
    if (t.split(RegExp(r'\s+')).length > 7) return null;
    for (final (re, label, say, route) in _tools) {
      if (re.hasMatch(t)) return (say(pet), label, route);
    }
    return null;
  }

  // ---------------------------------------------------------------- the reply
  /// Answer one message. Pure and offline (no network), so it is safe in tests.
  ChatMsg reply(
    String text,
    AiPetInfo pet, {
    AiRegion region = const AiRegion(),
    List<String> memory = const [],
    bool remember = true,
  }) {
    final t = text.toLowerCase().trim();
    final now = DateTime.now();
    ChatMsg msg(
      String body, {
      List<String> bullets = const [],
      List<ChatAction> actions = const [],
      List<String> chips = const [],
      String? urgency,
      Map<String, dynamic>? triage,
    }) => ChatMsg(
      id: newId('m'),
      fromAi: true,
      text: body,
      date: now,
      bullets: bullets,
      actions: actions,
      chips: chips,
      urgency: urgency,
      triage: triage,
    );

    if (t.isEmpty) {
      return msg(
        'Tell me what is going on with ${pet.name}.',
        chips: _starterChips(pet),
      );
    }

    // 0. The owner names one of the AI tools ("body map", "food check", "first aid"...): open that tool's own page.
    final tool = toolIn(t, pet);
    if (tool != null) return msg(tool.$1, actions: [ChatAction(tool.$2, tool.$3)]);

    final flags = engine.redFlags(t, pet.species);
    final food = foodIn(t, pet.species);
    final ate = RegExp(
      r'\b(ate|eaten|eat some|swallowed|got into|chewed|licked|had some|stole)\b',
    ).hasMatch(t);
    final asksFood = RegExp(
      r'can (he|she|it|they|my|i|\w+) (eat|have)|safe|ok(ay)? (for|to)|toxic|poisonous|give (him|her|my|\w+)|is .* bad',
    ).hasMatch(t);

    final gid = guideIn(t);
    final words = t.split(RegExp(r'\s+')).length;

    // 1. Food questions (or "ate X")
    if (food != null &&
        (asksFood ||
            ate ||
            (words <= 3 && gid == null && !_symptomWords.hasMatch(t)))) {
      final allergic =
          pet.allergies.isNotEmpty &&
          pet.allergies
              .toLowerCase()
              .split(RegExp(r'[,;/ ]+'))
              .where((a) => a.length > 2)
              .any(
                (a) =>
                    food.name.toLowerCase().contains(a) ||
                    food.aliases.contains(a),
              );
      final label = foodLevelLabel(food.level);
      if (food.level == 't' && ate) {
        return msg(
          '${food.name} can poison ${pet.name}. Act now. ${food.note}',
          bullets: const [
            'Note what and how much was eaten, and when',
            'Keep the packaging',
            "Don't try to make your pet sick",
          ],
          actions: [
            ChatAction(
              'Poisoning first aid',
              Routes.guide,
              arg: 'poison',
              kind: 'danger',
            ),
            ChatAction('Call for help (SOS)', Routes.sos, kind: 'danger'),
          ],
          urgency: 'emergency',
        );
      }
      final head = allergic && food.level != 't'
          ? 'Skip it. ${pet.name} is allergic to ${pet.allergies.toLowerCase()}.'
          : switch (food.level) {
              't' => 'No. ${food.name} can poison ${pet.name}.',
              'c' => 'Better not. ${food.name}: ${label.toLowerCase()}.',
              _ => 'Yes. ${food.name}: ${label.toLowerCase()}.',
            };
      return msg(
        allergic && food.level != 't' ? head : '$head ${food.note}',
        actions: [ChatAction('Check another food', Routes.food)],
        chips: food.level == 't'
            ? [
                '${pet.name} already ate some',
                'What can ${pet.he} eat instead?',
              ]
            : const ['What else is safe?'],
        urgency: food.level == 't'
            ? 'emergency'
            : (food.level == 'c' ? 'soon' : 'monitor'),
      );
    }
    if (asksFood &&
        food == null &&
        RegExp(r'\beat\b|food|treat|snack').hasMatch(t) &&
        flags.isEmpty &&
        !_symptomWords.hasMatch(t) &&
        _general(t, pet) == null) {
      return msg(
        "I don't have that food in my list. If unsure, skip it.",
        actions: [ChatAction('Open food checker', Routes.food)],
        chips: ['Is chocolate safe?', 'Can ${pet.name} eat carrots?'],
      );
    }

    // 2. First aid (explicit first-aid question, or an emergency sign with a matching guide)
    final g = gid == null ? null : guide(gid);
    if (g != null &&
        (_firstAidAsk.hasMatch(t) ||
            flags.isNotEmpty ||
            !_symptomWords.hasMatch(t) ||
            t.contains('first aid'))) {
      final steps = (g['steps'] as List).cast<String>();
      final justAsking = RegExp(
        r'^(first aid|how (do|to|should)|what (do|to|should))',
      ).hasMatch(t);
      final urgent = g['sev'] == 'Emergency' && flags.isNotEmpty && !justAsking;
      return msg(
        urgent
            ? '${g['t']}: do this now, then use SOS if needed.'
            : 'First aid for ${(g['t'] as String).toLowerCase()}:',
        bullets: steps.take(3).toList(),
        actions: [
          ChatAction(
            'All ${steps.length} steps',
            Routes.guide,
            arg: gid,
            kind: urgent ? 'danger' : 'ai',
          ),
          if (urgent)
            ChatAction('Call for help (SOS)', Routes.sos, kind: 'danger'),
        ],
        urgency: urgent ? 'emergency' : null,
      );
    }

    // 3. Things to remember ("he is allergic to beef") and general care questions (not symptoms)
    final facts = factsIn(text);
    if (facts.isNotEmpty && !_symptomWords.hasMatch(t) && flags.isEmpty) {
      return msg(
        remember
            ? 'Got it. I will remember: ${facts.join(', ').toLowerCase()}.'
            : 'Thanks. Turn on AI memory in Settings and I will remember this for ${pet.name}.',
        chips: _starterChips(pet).take(2).toList(),
      );
    }
    final sug = engine.suggest(t, pet.species, n: 3, ageYears: pet.ageYears);
    final symptoms = looksLikeSymptoms(t, sug) || flags.isNotEmpty;
    if (!symptoms) {
      final gen = _general(t, pet);
      if (gen != null) {
        return msg(gen, chips: _starterChips(pet).take(2).toList());
      }
    }

    // 4. Symptoms → engine + triage
    if (symptoms && sug != null) {
      final r = triage(pet, text, region: region);
      final top = r.conditions.firstOrNull;
      final otc = top == null
          ? const <String>[]
          : otcFor(top.condition, pet.species);
      final actions = <ChatAction>[
        if (r.urgency == 'emergency') ...[
          for (final id in r.guideIds)
            ChatAction(
              'First aid: ${(guide(id)?['t'] ?? id)}',
              Routes.guide,
              arg: id,
              kind: 'danger',
            ),
          ChatAction('Call for help (SOS)', Routes.sos, kind: 'danger'),
        ],
        ChatAction('See full check', Routes.triage, kind: 'triage'),
        if (top != null)
          ChatAction(
            'About ${top.condition.shortName.toLowerCase()}',
            Routes.condition,
            arg: top.id,
          ),
      ];
      if (top == null) {
        return msg(
          r.urgency == 'emergency' ? 'This can be an emergency. ${r.summary}' : 'I could not match this to one problem. Here is general advice.',
          bullets: safeLines(r.homeSteps.take(3), pet.allergies, pet.name),
          actions: actions,
          urgency: r.urgency,
          triage: r.toJson(),
          chips: ['How long has it been going on?'],
        );
      }
      final names = r.conditions.map((c) => c.condition.shortName).toList();
      final others = names.length > 1
          ? ' Could also be: ${names.skip(1).join(', ').toLowerCase()}.'
          : '';
      final String body;
      if (r.urgency == 'emergency') {
        body =
            'Emergency sign: ${r.flags.join(', ').toLowerCase()}. Start first aid now and use SOS.';
      } else if (r.urgency == 'today') {
        body =
            'Most like ${top.condition.shortName.toLowerCase()}.${r.warnings.isNotEmpty ? ' Watch ${r.warnings.join(', ').toLowerCase()} closely today.' : ' Give ${pet.name} close care today.'}$others';
      } else {
        body =
            'Sounds most like ${top.condition.shortName.toLowerCase()}. ${r.urgency == 'monitor' ? 'Usually handled at home.' : 'Start care at home and watch closely for a few days.'}$others';
      }
      final bullets = <String>[
        if (r.urgency != 'emergency') ...safeLines(top.condition.quickSteps.take(3), pet.allergies, pet.name),
        if (otc.isNotEmpty) 'You can buy: ${otc.take(3).join(', ')}',
      ];
      return msg(
        body,
        bullets: bullets,
        actions: actions,
        urgency: r.urgency,
        triage: r.toJson(),
        chips: r.urgency == 'emergency'
            ? const []
            : [
                'It got worse',
                'What should ${pet.he} eat?',
                'What are danger signs?',
              ],
      );
    }

    // 5. Follow-ups that refer to a previous answer
    if (RegExp(r'worse|again|still').hasMatch(t)) {
      return msg(
        'Thanks for the update. Tell me what changed, for example "vomited 3 times" or "now not drinking", and I will check again.',
        chips: ['Not drinking', 'Very tired now', 'Blood in it'],
      );
    }
    if (RegExp(
      r'danger sign|when (to|should i) (see a vet|worry)|need a vet|serious',
    ).hasMatch(t)) {
      return msg(
        'Get help fast if you see any of these:',
        bullets: const [
          'Trouble breathing or pale gums',
          'Collapse or a seizure',
          "Can't keep water down",
          'Blood in vomit or poop',
        ],
        actions: [ChatAction('Open SOS', Routes.sos, kind: 'danger')],
      );
    }

    // 6. Friendly fallback
    final known = memory.isEmpty
        ? ''
        : ' I remember: ${memory.take(2).join(', ').toLowerCase()}.';
    return msg(
      "I'm not sure I understood. Tell me what you see, or open a tool below.$known",
      actions: [
        ChatAction('Symptom check', Routes.symptomCheck),
        ChatAction('Body map', Routes.bodyMap),
        ChatAction('First aid', Routes.firstAid),
        ChatAction('Food check', Routes.food),
      ],
      chips: _starterChips(pet),
    );
  }

  List<String> _starterChips(AiPetInfo p) => [
    '${p.name} is vomiting',
    'Is chocolate safe?',
    'First aid for choking',
    'How much exercise?',
  ];
}
