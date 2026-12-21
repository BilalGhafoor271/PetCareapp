import 'dart:convert';

import '../../data/app_services.dart';
import '../../data/repo.dart';
import 'check_result.dart';

/// One saved AI check (symptom check, food check, photo check) shown in history and on Home.
class AiCheck {
  AiCheck({required this.id, required this.date, required this.title, required this.urgency, required this.summary, this.petId = '', this.kind = 'symptom', this.key = ''});

  final String id;
  final DateTime date;
  final String title;

  /// One of kUrgencyOrder: 'monitor' | 'soon' | 'today' | 'emergency'.
  final String urgency;
  final String summary;
  final String petId;

  /// 'symptom' | 'food' | 'photo'
  final String kind;

  /// De-duplication key (same check saved twice on the same day is stored once).
  final String key;

  String get kindLabel => switch (kind) { 'food' => 'Food check', 'photo' => 'Photo check', _ => 'Symptom check' };

  Map<String, dynamic> toJson() => {'id': id, 'date': date.toIso8601String(), 'title': title, 'urgency': urgency, 'summary': summary, 'petId': petId, 'kind': kind, 'key': key};

  factory AiCheck.fromJson(Map<String, dynamic> j) => AiCheck(
        id: j['id'],
        date: parseIso(j['date'] ?? ''),
        title: j['title'] ?? '',
        urgency: j['urgency'] ?? 'monitor',
        summary: j['summary'] ?? '',
        petId: j['petId'] ?? '',
        kind: j['kind'] ?? 'symptom',
        key: j['key'] ?? '',
      );
}

/// A button under an AI chat reply that opens a screen by route name.
class ChatAction {
  ChatAction(this.label, this.route, {this.arg, this.kind = 'ai'});
  final String label;
  final String route;
  final String? arg; // String argument (condition id, guide id...)
  final String kind; // 'ai' | 'danger' | 'triage'

  Map<String, dynamic> toJson() => {'label': label, 'route': route, 'arg': arg, 'kind': kind};
  factory ChatAction.fromJson(Map<String, dynamic> j) => ChatAction(j['label'] ?? '', j['route'] ?? '', arg: j['arg'], kind: j['kind'] ?? 'ai');
}

/// One chat bubble.
class ChatMsg {
  ChatMsg({required this.id, required this.fromAi, required this.text, required this.date, this.chips = const [], this.actions = const [], this.bullets = const [], this.urgency, this.triage});

  final String id;
  final bool fromAi;
  final String text;
  final DateTime date;
  final List<String> chips; // follow-up suggestions
  final List<ChatAction> actions;
  final List<String> bullets; // short list under the text (steps, medicines...)
  final String? urgency; // when the reply came from a symptom check
  final Map<String, dynamic>? triage; // TriageResult.toJson() for "See full check"

  /// A "new conversation" divider: the AI only sees the messages after the last one.
  bool get isTopic => id.startsWith('topic');
  static ChatMsg topic() => ChatMsg(id: newId('topic'), fromAi: false, text: '', date: DateTime.now());

  Map<String, dynamic> toJson() => {
        'id': id, 'fromAi': fromAi, 'text': text, 'date': date.toIso8601String(), 'chips': chips,
        'actions': actions.map((a) => a.toJson()).toList(), 'bullets': bullets, 'urgency': urgency, 'triage': triage,
      };

  factory ChatMsg.fromJson(Map<String, dynamic> j) => ChatMsg(
        id: j['id'] ?? newId('m'),
        fromAi: j['fromAi'] ?? false,
        text: j['text'] ?? '',
        date: parseIso(j['date'] ?? ''),
        chips: ((j['chips'] as List?) ?? []).cast<String>(),
        actions: ((j['actions'] as List?) ?? []).map((e) => ChatAction.fromJson((e as Map).cast<String, dynamic>())).toList(),
        bullets: ((j['bullets'] as List?) ?? []).cast<String>(),
        urgency: j['urgency'],
        triage: (j['triage'] as Map?)?.cast<String, dynamic>(),
      );
}

/// AI data: saved checks + triage results, chat conversations and remembered facts, all per pet.
/// Kept on the device (checks and answers come from Ask Petlee: the AI via the ask-petlee Edge Function).
class AiStore extends Repo {
  @override
  String get storeKey => 'ai';

  final List<AiCheck> _checks = [];
  final Map<String, Map<String, dynamic>> _results = {}; // checkId -> TriageResult json
  final Map<String, List<ChatMsg>> _chats = {}; // petId -> messages
  final Map<String, List<String>> _memory = {}; // petId -> remembered facts

  // ---------------------------------------------------------------- cross-feature API
  /// Saved checks for a pet, newest first.
  List<AiCheck> history(String petId) => _checks.where((c) => c.petId == petId || c.petId.isEmpty).toList()..sort((a, b) => b.date.compareTo(a.date));

  void addCheck(AiCheck c) {
    if (c.key.isNotEmpty && _checks.any((x) => x.key == c.key)) return;
    _checks.add(c);
    save();
  }

  // ---------------------------------------------------------------- saved triage results
  TriageResult? savedResult(String checkId) {
    final j = _results[checkId];
    if (j == null) return null;
    try {
      return TriageResult.fromJson(j);
    } catch (_) {
      return null;
    }
  }

  AiCheck? check(String id) => _checks.where((c) => c.id == id).firstOrNull;

  /// Save a triage result once (same input on the same day is not saved twice). Returns the check.
  AiCheck saveTriage(String petId, TriageResult r, {String? title}) {
    final key = 'tri:$petId:${todayIso()}:${jsonEncode(r.input.toJson())}';
    final existing = _checks.where((c) => c.key == key).firstOrNull;
    if (existing != null) return existing;
    final c = AiCheck(
      id: newId('chk'),
      date: DateTime.now(),
      title: title ?? triageTitle(r),
      urgency: r.urgency,
      summary: r.causes.isEmpty ? r.headline : 'Most likely: ${r.causes.first.name}',
      petId: petId,
      kind: 'symptom',
      key: key,
    );
    _checks.add(c);
    _results[c.id] = r.toJson();
    save();
    return c;
  }

  void removeCheck(String id) {
    _checks.removeWhere((c) => c.id == id);
    _results.remove(id);
    save();
  }

  /// Title for a check: what the owner typed (short), else the tapped signs.
  static String triageTitle(TriageResult r) {
    var t = r.input.text.trim();
    if (t.isEmpty) t = r.input.chips.where((c) => !c.startsWith('dur:')).take(3).join(', ');
    if (t.isEmpty) t = 'Symptom check';
    t = t[0].toUpperCase() + t.substring(1);
    return t.length > 48 ? '${t.substring(0, 46).trimRight()}…' : t;
  }

  // ---------------------------------------------------------------- chat
  List<ChatMsg> messages(String petId) => List.unmodifiable(_chats[petId] ?? const <ChatMsg>[]);

  void addMessage(String petId, ChatMsg m) {
    (_chats[petId] ??= []).add(m);
    final l = _chats[petId]!;
    if (l.length > 200) l.removeRange(0, l.length - 200);
    save();
  }

  /// Starts a new conversation (a divider), unless the chat is empty or already starts fresh.
  void newTopic(String petId) {
    final l = _chats[petId];
    if (l == null || l.isEmpty || l.last.isTopic) return;
    addMessage(petId, ChatMsg.topic());
  }

  void clearChat(String petId) {
    _chats.remove(petId);
    save();
  }

  // ---------------------------------------------------------------- memory
  List<String> memory(String petId) => List.unmodifiable(_memory[petId] ?? const <String>[]);

  void remember(String petId, String fact) {
    final l = _memory[petId] ??= [];
    if (l.any((f) => f.toLowerCase() == fact.toLowerCase())) return;
    l.add(fact);
    if (l.length > 20) l.removeAt(0);
    save();
  }

  void forget(String petId, String fact) {
    _memory[petId]?.remove(fact);
    save();
  }

  // ---------------------------------------------------------------- persistence
  @override
  void clear() {
    _checks.clear();
    _results.clear();
    _chats.clear();
    _memory.clear();
  }

  @override
  Map<String, dynamic> toJson() => {
        'checks': _checks.map((c) => c.toJson()).toList(),
        'results': _results,
        'chats': _chats.map((k, v) => MapEntry(k, v.map((m) => m.toJson()).toList())),
        'memory': _memory,
      };

  @override
  void fromJson(Map<String, dynamic> j) {
    _checks.addAll(((j['checks'] as List?) ?? []).map((e) => AiCheck.fromJson((e as Map).cast<String, dynamic>())));
    ((j['results'] as Map?) ?? {}).forEach((k, v) => _results[k as String] = (v as Map).cast<String, dynamic>());
    ((j['chats'] as Map?) ?? {}).forEach((k, v) => _chats[k as String] = (v as List).map((e) => ChatMsg.fromJson((e as Map).cast<String, dynamic>())).toList());
    ((j['memory'] as Map?) ?? {}).forEach((k, v) => _memory[k as String] = (v as List).cast<String>());
  }

  @override
  void seedDemo(Object services) {
    final s = services as AppServices;
    final now = DateTime.now();
    final milo = s.pets.pets.where((p) => p.species == 'dog').firstOrNull;
    final miso = s.pets.pets.where((p) => p.species == 'cat').firstOrNull;

    // sample past checks, written like Ask Petlee's results
    void seedTriage(String petId, String species, String name, double? age, String text, String title, DateTime date,
        {required String urgency, required String headline, required String cause, required String why, List<String> now = const [], List<String> homeCare = const [], List<String> goNowIf = const []}) {
      final r = TriageResult(
        urgency: urgency,
        headline: headline,
        summary: why,
        now: now,
        homeCare: homeCare,
        goNowIf: goNowIf,
        causes: [TriageCause(cause, why: why, urgency: urgency)],
        input: TriageInput(species: species, petName: name, ageYears: age, text: text),
      );
      final c = AiCheck(id: newId('chk'), date: date, title: title, urgency: urgency, summary: 'Most likely: $cause', petId: petId, key: 'seed:$petId:$title');
      _checks.add(c);
      _results[c.id] = r.toJson();
    }

    if (milo != null) {
      seedTriage(milo.id, 'dog', milo.name, milo.ageYears, 'Vomited twice after dinner, a bit tired, still drinking water', 'Vomited twice after dinner', now.subtract(const Duration(days: 1, hours: 3)),
          urgency: 'monitor',
          headline: '${milo.name} can most likely be cared for at home',
          cause: 'Upset stomach',
          why: 'Two bouts of vomiting, still drinking and a little tired fits a mild upset stomach.',
          now: const ['Take food away for 6–8 hours', 'Offer small sips of water often'],
          homeCare: const ['Bland food in small meals: rice with boiled turkey', 'Back to normal food over 2–3 days'],
          goNowIf: const ['Vomits again more than twice', 'Blood in vomit or poo', "Won't drink or seems very weak"]);
      _checks.add(AiCheck(id: newId('chk'), date: now.subtract(const Duration(days: 6)), title: 'Is pumpkin safe for dogs?', urgency: 'monitor', summary: 'Safe in small amounts', petId: milo.id, kind: 'food', key: 'food:${milo.id}:pumpkin:seed'));
      seedTriage(milo.id, 'dog', milo.name, milo.ageYears, 'Scratching his ears and shaking his head', 'Scratching ears, head shaking', now.subtract(const Duration(days: 19)),
          urgency: 'soon',
          headline: '${milo.name} should have his ears looked at soon',
          cause: 'Ear infection',
          why: 'Scratching and head shaking are common signs of an itchy, inflamed ear.',
          now: const ['Look inside the ear for redness, smell or discharge', "Stop him scratching so it doesn't get worse"],
          homeCare: const ["Don't put cotton buds deep in the ear", 'Keep the ears dry after baths'],
          goNowIf: const ['Head tilt or loss of balance', 'Ear is very swollen or painful']);
      final t0 = now.subtract(const Duration(days: 1, hours: 3));
      _chats[milo.id] = [
        ChatMsg(id: newId('m'), fromAi: false, text: 'Milo threw up twice since dinner and seems a bit tired. He is still drinking water.', date: t0),
        ChatMsg(
          id: newId('m'),
          fromAi: true,
          text: 'This sounds most like an upset stomach. It is usually handled at home.',
          bullets: const ['Small sips of water often', 'Bland food after a few hours: rice with boiled turkey (skip chicken, Milo is allergic)', 'Back to normal food over 2–3 days'],
          urgency: 'monitor',
          chips: const ['He vomited again', 'What should he eat?'],
          date: t0.add(const Duration(seconds: 4)),
        ),
      ];
      _memory[milo.id] = ['Allergic to chicken', 'Loves fetch at the park'];
    }
    if (miso != null) {
      seedTriage(miso.id, 'cat', miso.name, miso.ageYears, 'Sneezing a bit today, eating fine', 'Sneezing a bit', now.subtract(const Duration(days: 12)),
          urgency: 'monitor',
          headline: '${miso.name} can be watched at home',
          cause: 'Mild cold',
          why: 'Light sneezing while eating normally is usually a mild cold or dust.',
          now: const ['Keep her warm and let her rest', 'Wipe her nose gently with a damp cloth'],
          homeCare: const ['Warm food a little to help her smell it', 'Steam in the bathroom for 10 minutes can ease a blocked nose'],
          goNowIf: const ['Stops eating for a day', 'Breathing with an open mouth', 'Thick yellow or green discharge']);
      _checks.add(AiCheck(id: newId('chk'), date: now.subtract(const Duration(days: 30)), title: 'Are lilies safe for cats?', urgency: 'emergency', summary: 'Toxic', petId: miso.id, kind: 'food', key: 'food:${miso.id}:lilies:seed'));
      _memory[miso.id] = ['Indoor cat'];
    }
    save();
  }
}
