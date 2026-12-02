import 'dart:convert';

import '../../data/app_services.dart';
import '../../data/repo.dart';
import '../../engine/symptom_engine.dart';
import '../../engine/triage.dart';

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

  String get kindLabel => switch (kind) { 'food' => 'Food safety', 'photo' => 'Photo check', _ => 'Symptom check' };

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
/// Everything is computed on the device by the bundled engine; nothing is sent anywhere.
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

  /// Short "AI noticed" line for Home, or null.
  String? noticed(String petId) {
    final recent = history(petId).where((c) => c.kind == 'symptom' && DateTime.now().difference(c.date).inDays <= 7).toList();
    if (recent.isEmpty) return null;
    final c = recent.first;
    final when = _when(c.date);
    final same = recent.where((x) => _words(x.title).intersection(_words(c.title)).isNotEmpty).length;
    if (same >= 2) return '"${c.title}" came up $same times this week. Worth a closer look.';
    return switch (c.urgency) {
      'emergency' => '$when: "${c.title}". How is your pet doing now?',
      'today' => '$when: "${c.title}" needed close care. Log how things went.',
      _ => '$when: "${c.title}". If eating and playing normally, no action needed.',
    };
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
      summary: r.conditions.isEmpty ? r.headline : 'Closest match: ${r.conditions.first.condition.shortName}',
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

    void seedTriage(String petId, String species, String name, double? age, String text, String title, DateTime date) {
      try {
        SymptomEngine.instance; // throws when the engine is not loaded (e.g. some tests)
        final r = runTriage(TriageInput(species: species, petName: name, ageYears: age, text: text), region: s.account.region);
        final c = AiCheck(
          id: newId('chk'),
          date: date,
          title: title,
          urgency: r.urgency,
          summary: r.conditions.isEmpty ? r.headline : 'Closest match: ${r.conditions.first.condition.shortName}',
          petId: petId,
          key: 'seed:$petId:$title',
        );
        _checks.add(c);
        _results[c.id] = r.toJson();
      } catch (_) {
        _checks.add(AiCheck(id: newId('chk'), date: date, title: title, urgency: 'monitor', summary: 'Treat at home', petId: petId, key: 'seed:$petId:$title'));
      }
    }

    if (milo != null) {
      seedTriage(milo.id, 'dog', milo.name, milo.ageYears, 'Vomited twice after dinner, a bit tired, still drinking water', 'Vomited twice after dinner', now.subtract(const Duration(days: 1, hours: 3)));
      _checks.add(AiCheck(id: newId('chk'), date: now.subtract(const Duration(days: 6)), title: 'Is pumpkin safe for dogs?', urgency: 'monitor', summary: 'Safe in small amounts', petId: milo.id, kind: 'food', key: 'food:${milo.id}:pumpkin:seed'));
      seedTriage(milo.id, 'dog', milo.name, milo.ageYears, 'Scratching his ears and shaking his head', 'Scratching ears, head shaking', now.subtract(const Duration(days: 19)));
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
      seedTriage(miso.id, 'cat', miso.name, miso.ageYears, 'Sneezing a bit today, eating fine', 'Sneezing a bit', now.subtract(const Duration(days: 12)));
      _checks.add(AiCheck(id: newId('chk'), date: now.subtract(const Duration(days: 30)), title: 'Are lilies safe for cats?', urgency: 'emergency', summary: 'Toxic', petId: miso.id, kind: 'food', key: 'food:${miso.id}:lilies:seed'));
      _memory[miso.id] = ['Indoor cat'];
    }
    save();
  }

  static Set<String> _words(String t) => t.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.length > 4).map((w) => w.substring(0, 5)).toSet();

  static String _when(DateTime d) {
    final days = DateTime.now().difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    return '$days days ago';
  }
}
