import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;

import '../../data/app_services.dart';
import '../../data/content.dart';
import '../../data/pets_store.dart';
import '../../data/repo.dart';
import '../../core/icons/line_icons.dart';

// ============================================================================ content helpers

/// Typed access to the health lists in content.json.
class HealthContent {
  HealthContent._();
  static Map<String, dynamic> get _raw => AppContent.instance.raw;
  static List<String> _strs(String k) => ((_raw[k] as List?) ?? const []).map((e) => '$e').toList();
  static List<(String, String)> _pairs(String k) => ((_raw[k] as List?) ?? const []).map((e) => ('${(e as List)[0]}', '${e[1]}')).toList();

  /// Index 0..3: None, Low, Normal, Hungry.
  static List<String> get appetite => _strs('APPETITE');

  /// Index 0..3: Very low, Quiet, Normal, Playful.
  static List<String> get energy => _strs('ENERGY');
  static List<(String, String)> get water => _pairs('WATER');
  static List<(String, String)> get stool => _pairs('STOOL_P');
  static List<(String, String)> get moods => _pairs('MOODS');
  static List<String> get symptoms => _strs('SYMS');
  static List<(String, String)> get bcs => _pairs('BCS');

  /// [title, everyDays]
  static List<(String, int)> get reminderPresets =>
      ((_raw['REMINDER_PRESETS'] as List?) ?? const []).map((e) => ('${(e as List)[0]}', (e[1] as num).toInt())).toList();

  static List<String> vaccinesFor(String species) {
    final m = (_raw['VAXS'] as Map?) ?? const {};
    final l = m[species] as List?;
    return l == null ? const ['Annual health check'] : l.map((e) => '$e').toList();
  }

  /// Default daily care for a species: [kind, title, time].
  static List<(String, String, String)> careDefaults(String species) {
    final m = (_raw['CARE_DEF'] as Map?) ?? const {};
    final l = (m[species] ?? m['other'] ?? const []) as List;
    return l.map((e) => ('${(e as List)[0]}', '${e[1]}', '${e[2]}')).toList();
  }

  static String moodLabel(String key) => moods.where((m) => m.$1 == key).map((m) => m.$2).firstOrNull ?? key;
  static String waterLabel(String key) => water.where((m) => m.$1 == key).map((m) => m.$2).firstOrNull ?? key;
  static String stoolLabel(String key) => stool.where((m) => m.$1 == key).map((m) => m.$2).firstOrNull ?? key;
}

/// Plain-language explanation for a reminder (REM_INFO in content.json).
class RemInfo {
  RemInfo({required this.what, required this.why, this.steps = const [], this.bring = const [], this.cost, this.act});
  final String what, why;
  final List<String> steps, bring;
  final List<num>? cost; // [low, high] in USD before the region factor
  final String? act; // 'book' | 'ask' | null

  static RemInfo forTitle(String title) {
    final list = (AppContent.instance.raw['REM_INFO'] as List?) ?? const [];
    for (final e in list) {
      final pat = (e as List)[0] as Map;
      if (RegExp('${pat['pattern']}', caseSensitive: false).hasMatch(title)) {
        final m = e[1] as Map;
        return RemInfo(
          what: '${m['what']}',
          why: '${m['why']}',
          steps: ((m['steps'] as List?) ?? const []).map((x) => '$x').toList(),
          bring: ((m['bring'] as List?) ?? const []).map((x) => '$x').toList(),
          cost: (m['cost'] as List?)?.cast<num>(),
          act: m['act'] as String?,
        );
      }
    }
    return RemInfo(what: 'A care task you set for your pet.', why: 'Regular care stops small problems from becoming big ones.', act: 'ask');
  }
}

// ============================================================================ models

/// One item on the daily care checklist. [done] is for today (filled in by [HealthStore.careTasks]).
class CareTask {
  CareTask({required this.id, required this.petId, required this.label, this.kind = 'other', this.time, this.done = false});
  final String id;
  final String petId;
  String label;
  String kind; // walk | food | water | play | litter | groom | teeth | med | other
  String? time; // 'HH:mm'
  bool done;

  String get icon => careIcon(kind);

  CareTask copy({bool? done}) => CareTask(id: id, petId: petId, label: label, kind: kind, time: time, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'id': id, 'petId': petId, 'label': label, 'kind': kind, 'time': time};
  factory CareTask.fromJson(Map<String, dynamic> j) => CareTask(id: j['id'], petId: j['petId'], label: j['label'] ?? '', kind: j['kind'] ?? 'other', time: j['time']);
}

const kCareKinds = ['walk', 'food', 'water', 'play', 'litter', 'groom', 'teeth', 'med', 'other'];

String careIcon(String kind) => switch (kind) {
      'walk' => PPLineIcons.walk,
      'food' => PPLineIcons.food,
      'water' => PPLineIcons.water,
      'play' => PPLineIcons.paw,
      'litter' => PPLineIcons.house,
      'groom' => PPLineIcons.heart,
      'teeth' => PPLineIcons.star,
      'med' => PPLineIcons.pill,
      _ => PPLineIcons.check,
    };

/// A care reminder (check-up, booster, flea treatment...). Repeats every [every] days (0 = once).
class Reminder {
  Reminder({required this.id, required this.petId, required this.title, required this.due, this.every = 0, String? kind, this.archived = false, List<DateTime>? history, this.notes = ''})
      : kind = kind ?? reminderKind(title),
        history = history ?? [];
  final String id;
  final String petId;
  String title;
  DateTime due;
  int every;
  String kind; // checkup | vaccine | flea | heartworm | worm | dental | nail | med | other
  bool archived;
  final List<DateTime> history; // newest first
  String notes;

  String get icon => switch (kind) {
        'checkup' => PPLineIcons.plan,
        'vaccine' => PPLineIcons.shot,
        'flea' => PPLineIcons.shield,
        'heartworm' => PPLineIcons.heart,
        'worm' || 'med' => PPLineIcons.pill,
        'dental' => PPLineIcons.star,
        'nail' => PPLineIcons.paw,
        _ => PPLineIcons.bell,
      };

  int get daysLeft => _daysBetween(DateTime.now(), due);
  bool get overdue => !archived && daysLeft < 0;

  Map<String, dynamic> toJson() => {
        'id': id, 'petId': petId, 'title': title, 'due': isoDate(due), 'every': every, 'kind': kind, 'archived': archived,
        'history': history.map((d) => d.toIso8601String()).toList(), 'notes': notes,
      };
  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
        id: j['id'],
        petId: j['petId'],
        title: j['title'] ?? '',
        due: parseIso(j['due'] ?? ''),
        every: (j['every'] as num?)?.toInt() ?? 0,
        kind: j['kind'],
        archived: j['archived'] ?? false,
        history: ((j['history'] as List?) ?? const []).map((e) => parseIso('$e')).toList(),
        notes: j['notes'] ?? '',
      );
}

String reminderKind(String title) {
  final t = title.toLowerCase();
  if (RegExp(r'vaccin|booster|rabies|dhpp|fvrcp|bordetella|lepto|rhdv|myxo|felv|lyme|distemper').hasMatch(t)) return 'vaccine';
  if (RegExp(r'check-?up|wellness|annual|exam').hasMatch(t)) return 'checkup';
  if (RegExp(r'flea|tick').hasMatch(t)) return 'flea';
  if (t.contains('heartworm')) return 'heartworm';
  if (t.contains('worm')) return 'worm';
  if (RegExp(r'dental|teeth|tooth').hasMatch(t)) return 'dental';
  if (t.contains('nail')) return 'nail';
  if (RegExp(r'refill|reorder|medicine|tablet').hasMatch(t)) return 'med';
  return 'other';
}

String everyLabel(int n) => switch (n) {
      0 => 'One time only',
      1 => 'Every day',
      7 => 'Every week',
      14 => 'Every 2 weeks',
      30 => 'Every month',
      90 => 'Every 3 months',
      180 => 'Every 6 months',
      365 => 'Every year',
      _ => 'Every $n days',
    };

/// A medicine course. No doses are stored or suggested: only the name and when to give it.
class Medicine {
  Medicine({required this.id, required this.petId, required this.name, this.frequency = 'daily', List<String>? times, this.withFood = false, required this.start, this.end, this.supply, this.notes = '', List<String>? given})
      : times = times ?? ['08:00'],
        given = given ?? [];
  final String id;
  final String petId;
  String name;
  String frequency; // daily | weekly | monthly | asNeeded
  List<String> times; // 'HH:mm' (daily: one per dose; weekly/monthly: the time of day)
  bool withFood;
  DateTime start;
  DateTime? end;
  int? supply; // tablets or doses left (optional)
  String notes;
  final List<String> given; // 'yyyy-mm-dd:i'

  bool get active => end == null || _daysBetween(DateTime.now(), end!) >= 0;

  /// Doses due on [day].
  int dosesOn(DateTime day) {
    final d = _dateOnly(day);
    if (d.isBefore(_dateOnly(start)) || (end != null && d.isAfter(_dateOnly(end!)))) return 0;
    return switch (frequency) {
      'daily' => times.length,
      'weekly' => d.weekday == start.weekday ? 1 : 0,
      'monthly' => d.day == math.min(start.day, _daysInMonth(d.year, d.month)) ? 1 : 0,
      _ => 0,
    };
  }

  int givenOn(DateTime day) {
    final k = isoDate(day);
    return given.where((g) => g.startsWith('$k:')).length;
  }

  /// Next due dose (date + time), or null when the course is over / as needed.
  DateTime? nextDue() {
    if (frequency == 'asNeeded' || !active) return null;
    final now = DateTime.now();
    for (var i = 0; i < 40; i++) {
      final day = _dateOnly(now).add(Duration(days: i));
      final n = dosesOn(day);
      if (n == 0) continue;
      final g = givenOn(day);
      if (g >= n) continue;
      final t = times[math.min(g, times.length - 1)].split(':');
      return DateTime(day.year, day.month, day.day, int.tryParse(t[0]) ?? 8, int.tryParse(t.length > 1 ? t[1] : '0') ?? 0);
    }
    return null;
  }

  String get scheduleLabel {
    final base = switch (frequency) {
      'daily' => times.length == 1 ? 'Once a day' : times.length == 2 ? 'Twice a day' : '${times.length} times a day',
      'weekly' => 'Every week',
      'monthly' => 'Every month',
      _ => 'When needed',
    };
    return withFood ? '$base with food' : base;
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'petId': petId, 'name': name, 'frequency': frequency, 'times': times, 'withFood': withFood,
        'start': isoDate(start), 'end': end == null ? null : isoDate(end!), 'supply': supply, 'notes': notes, 'given': given,
      };
  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
        id: j['id'],
        petId: j['petId'],
        name: j['name'] ?? '',
        frequency: j['frequency'] ?? 'daily',
        times: ((j['times'] as List?) ?? const ['08:00']).map((e) => '$e').toList(),
        withFood: j['withFood'] ?? false,
        start: parseIso(j['start'] ?? ''),
        end: j['end'] == null ? null : parseIso(j['end']),
        supply: (j['supply'] as num?)?.toInt(),
        notes: j['notes'] ?? '',
        given: ((j['given'] as List?) ?? const []).map((e) => '$e').toList(),
      );
}

int _daysInMonth(int y, int m) => DateTime(y, m + 1, 0).day;

class Vaccine {
  Vaccine({required this.id, required this.petId, required this.name, required this.given, required this.due});
  final String id;
  final String petId;
  String name;
  DateTime given;
  DateTime due;

  int get daysLeft => _daysBetween(DateTime.now(), due);

  /// 'overdue' | 'soon' (within 30 days) | 'ok'
  String get status => daysLeft < 0 ? 'overdue' : daysLeft <= 30 ? 'soon' : 'ok';

  Map<String, dynamic> toJson() => {'id': id, 'petId': petId, 'name': name, 'given': isoDate(given), 'due': isoDate(due)};
  factory Vaccine.fromJson(Map<String, dynamic> j) => Vaccine(id: j['id'], petId: j['petId'], name: j['name'] ?? '', given: parseIso(j['given'] ?? ''), due: parseIso(j['due'] ?? ''));
}

/// A health record: a photo of a paper record (stored as a local file path) or a typed note.
class HealthDoc {
  HealthDoc({required this.id, required this.petId, required this.title, required this.date, this.kind = 'note', this.path, this.note = '', this.pages = 1});
  final String id;
  final String petId;
  String title;
  DateTime date;
  String kind; // photo | note | file (demo PDFs)
  String? path;
  String note;
  int pages;

  Map<String, dynamic> toJson() => {'id': id, 'petId': petId, 'title': title, 'date': isoDate(date), 'kind': kind, 'path': path, 'note': note, 'pages': pages};
  factory HealthDoc.fromJson(Map<String, dynamic> j) => HealthDoc(
        id: j['id'],
        petId: j['petId'],
        title: j['title'] ?? '',
        date: parseIso(j['date'] ?? ''),
        kind: j['kind'] ?? 'note',
        path: j['path'],
        note: j['note'] ?? '',
        pages: (j['pages'] as num?)?.toInt() ?? 1,
      );
}

/// One daily check-in. [appetite] indexes APPETITE (0 None .. 3 Hungry), [energy] indexes ENERGY (0 Very low .. 3 Playful).
/// Something done for a pet, logged with one tap ("Fed at 8:05 by Sara").
class CareEvent {
  CareEvent({required this.id, required this.petId, required this.kind, required this.at, this.by, this.taskId});
  final String id;
  final String petId;
  final String kind; // a [kQuickLogs] key
  final DateTime at;
  final String? by;
  final String? taskId; // the daily-care task this ticked, so Undo can untick it

  Map<String, dynamic> toJson() => {'id': id, 'petId': petId, 'kind': kind, 'at': at.toIso8601String(), 'by': by, 'taskId': taskId};
  factory CareEvent.fromJson(Map<String, dynamic> j) =>
      CareEvent(id: j['id'], petId: j['petId'] ?? '', kind: j['kind'] ?? 'food', at: DateTime.tryParse(j['at'] ?? '') ?? DateTime.now(), by: j['by'], taskId: j['taskId']);
}

/// One-tap logs on the Health tab: (key, button label, past-tense label, care-task kind it ticks).
const kQuickLogs = [
  ('food', 'Fed', 'Fed', 'food'),
  ('walk', 'Walk', 'Walked', 'walk'),
  ('water', 'Water', 'Fresh water', 'water'),
  ('poop', 'Poop', 'Pooped', 'litter'),
  ('pee', 'Pee', 'Peed', ''),
  ('treat', 'Treat', 'Had a treat', ''),
  ('play', 'Play', 'Played', 'play'),
  ('groom', 'Brush', 'Brushed', 'groom'),
];

String quickLogLabel(String kind) => kQuickLogs.where((q) => q.$1 == kind).map((q) => q.$3).firstOrNull ?? kind;

class DailyLog {
  DailyLog({required this.id, required this.petId, required this.date, this.appetite, this.energy, this.mood, this.water, this.stool, this.vomit = 0, List<String>? symptoms, this.note, this.bcs, this.by, this.feel}) : symptoms = symptoms ?? [];
  final String id;
  final String petId;
  DateTime date; // the day (time ignored)
  int? appetite;
  int? energy;
  String? mood; // MOODS key
  String? water; // WATER key
  String? stool; // STOOL_P key
  int vomit;
  final List<String> symptoms;
  String? note;
  int? bcs; // 1..5
  String? by;
  String? feel; // one-tap answer: 'good' | 'meh' | 'sick'

  String? get appetiteLabel => appetite == null ? null : HealthContent.appetite.elementAtOrNull(appetite!);
  String? get energyLabel => energy == null ? null : HealthContent.energy.elementAtOrNull(energy!);
  String? get moodLabel => mood == null ? null : HealthContent.moodLabel(mood!);

  /// A detached copy to edit before saving with [HealthStore.saveLog].
  DailyLog copy() => DailyLog.fromJson(toJson());

  /// Things worth watching in this log (same rules as the old app's logFlags).
  List<String> get flags {
    final f = <String>[];
    if (feel == 'sick') f.add('Seems unwell');
    if (appetite != null && appetite! <= 1) f.add(appetite == 0 ? 'Not eating' : 'Ate little');
    if (energy != null && energy! <= 1) f.add('Low energy');
    if (stool == 'diarrhea') {
      f.add('Diarrhea');
    } else if (stool == 'soft') {
      f.add('Soft stool');
    } else if (stool == 'hard') {
      f.add('Hard stool');
    }
    if (vomit > 0) f.add('Vomited $vomit×');
    if (water == 'low') f.add('Drinking less');
    if (water == 'high') f.add('Drinking more');
    if (mood == 'anxious' || mood == 'restless') f.add('Seems $mood');
    f.addAll(symptoms);
    return f;
  }

  /// 0 good .. higher = more issues.
  double get issues =>
      (appetite != null && appetite! <= 1 ? 1 : 0) +
      (energy != null && energy! <= 1 ? 1 : 0) +
      (stool == 'diarrhea' ? 1 : stool == 'soft' ? .5 : 0) +
      math.min(2, vomit) +
      (water != null && water != 'normal' ? .5 : 0) +
      symptoms.length * .3;

  Map<String, dynamic> toJson() => {
        'id': id, 'petId': petId, 'date': isoDate(date), 'appetite': appetite, 'energy': energy, 'mood': mood, 'water': water,
        'stool': stool, 'vomit': vomit, 'symptoms': symptoms, 'note': note, 'bcs': bcs, 'by': by, 'feel': feel,
      };
  factory DailyLog.fromJson(Map<String, dynamic> j) => DailyLog(
        id: j['id'],
        petId: j['petId'],
        date: parseIso(j['date'] ?? ''),
        appetite: (j['appetite'] as num?)?.toInt(),
        energy: (j['energy'] as num?)?.toInt(),
        mood: j['mood'],
        water: j['water'],
        stool: j['stool'],
        vomit: (j['vomit'] as num?)?.toInt() ?? 0,
        symptoms: ((j['symptoms'] as List?) ?? const []).map((e) => '$e').toList(),
        note: j['note'],
        bcs: (j['bcs'] as num?)?.toInt(),
        by: j['by'],
        feel: j['feel'],
      );
}

class WeightEntry {
  WeightEntry({required this.id, required this.petId, required this.date, required this.kg});
  final String id;
  final String petId;
  DateTime date;
  double kg;
  Map<String, dynamic> toJson() => {'id': id, 'petId': petId, 'date': date.toIso8601String(), 'kg': kg};
  factory WeightEntry.fromJson(Map<String, dynamic> j) => WeightEntry(id: j['id'], petId: j['petId'], date: parseIso(j['date'] ?? ''), kg: (j['kg'] as num).toDouble());
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
int _daysBetween(DateTime a, DateTime b) => _dateOnly(b).difference(_dateOnly(a)).inDays;
bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

// ============================================================================ store

/// Health data for every pet: daily care, check-ins, weight, medicines, vaccines, documents and reminders.
class HealthStore extends Repo {
  @override
  String get storeKey => 'health';

  final Map<String, List<CareTask>> _care = {}; // petId -> checklist
  final Map<String, Map<String, List<String>>> _careDone = {}; // petId -> iso date -> task ids
  final List<DailyLog> _logs = [];
  final List<WeightEntry> _weights = [];
  final Map<String, List<double>> _targets = {}; // petId -> [minKg, maxKg]
  final List<Medicine> medicines = [];
  final List<Vaccine> vaccines = [];
  final List<HealthDoc> documents = [];
  final List<Reminder> reminders = [];

  // ---------------------------------------------------------------- pets shared with this account

  /// Pets someone else shared with this account (Family and carers). Their records are shown here
  /// but never saved into this account's own data; care done for them goes to [onSharedCare].
  final Set<String> _shared = {};

  /// A care action on a shared pet (a meal ticked, a dose given…), to send to its owner.
  void Function(String petId, String kind, Map<String, dynamic> data)? onSharedCare;

  /// Whether this account may change the pet's set-up (its own pets: yes; shared ones: care only).
  bool canEdit(String petId) => !_shared.contains(petId);

  bool isSharedPet(String petId) => _shared.contains(petId);

  /// The shared pets whose records are shown.
  Set<String> get sharedIds => Set.of(_shared);

  void _tell(String petId, String kind, Map<String, dynamic> data) {
    if (_shared.contains(petId)) onSharedCare?.call(petId, kind, data);
  }

  /// One pet's records, as its owner publishes them for its carers.
  Map<String, dynamic> petSlice(String petId) => _dump((id) => id == petId);

  /// Shows a shared pet's records (from its owner's copy), replacing what was shown before.
  void putShared(String petId, Map<String, dynamic> slice) {
    _dropPet(petId);
    _shared.add(petId);
    try {
      _load(slice, (id) => id == petId);
    } catch (e) {
      debugPrint('Could not read shared pet $petId: $e');
    }
    notifyListeners();
  }

  /// Stops showing shared pets (sharing ended, or another account signed in). Null = all of them.
  void dropShared([Iterable<String>? petIds]) {
    for (final id in (petIds ?? _shared).toList()) {
      if (!_shared.remove(id)) continue;
      _dropPet(id);
    }
    notifyListeners();
  }

  /// Applies care someone did for a shared pet (one `pet_actions` row): the owner's phone takes a
  /// carer's action into its records, and a carer's phone shows its own actions the owner has not
  /// taken in yet. Doing it twice changes nothing. Returns whether anything changed.
  bool applyAction(String petId, String kind, Map<String, dynamic> d, {String? by, PetsStore? pets}) {
    var changed = false;
    DateTime at(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal() ?? DateTime.now();
    void tick(String day, String? task, bool on) {
      if (task == null || task.isEmpty) return;
      final list = _careDone.putIfAbsent(petId, () => {}).putIfAbsent(day, () => []);
      if (on && !list.contains(task)) {
        list.add(task);
        changed = true;
      } else if (!on && list.remove(task)) {
        changed = true;
      }
    }

    void addEvent(String? id, String? kind, DateTime when, String? task) {
      if (id == null || kind == null || _events.any((e) => e.id == id)) return;
      _events.add(CareEvent(id: id, petId: petId, kind: kind, at: when, by: by, taskId: task));
      changed = true;
    }

    switch (kind) {
      case 'care':
        tick('${d['day'] ?? todayIso()}', d['task'] as String?, d['off'] != true);
        if (d['off'] != true) addEvent(d['event'] as String?, d['kind'] as String?, at(d['at']), d['task'] as String?);
      case 'event':
        final id = d['id'] as String?;
        if (d['remove'] == true) {
          final e = _events.where((x) => x.id == id).firstOrNull;
          if (e != null) {
            _events.remove(e);
            if (e.taskId != null) _careDone[e.petId]?[isoDate(e.at)]?.remove(e.taskId);
            changed = true;
          }
        } else {
          final when = at(d['at']);
          tick(isoDate(when), d['task'] as String?, true);
          addEvent(id, d['kind'] as String?, when, d['task'] as String?);
        }
      case 'dose':
        final m = medicines.where((x) => x.id == d['id'] && x.petId == petId).firstOrNull;
        final day = '${d['day'] ?? todayIso()}';
        final slot = (d['slot'] as num?)?.toInt();
        if (m != null && slot != null && slot >= 0) {
          // by slot (the 1st, 2nd… dose of the day), so taking the same action in twice changes nothing
          if (d['undo'] == true) {
            if (m.given.remove('$day:$slot')) {
              if (m.supply != null) m.supply = m.supply! + 1;
              changed = true;
            }
          } else if (!m.given.contains('$day:$slot') && slot < math.max(1, m.dosesOn(parseIso(day)))) {
            m.given.add('$day:$slot');
            if (m.supply != null && m.supply! > 0) m.supply = m.supply! - 1;
            changed = true;
          }
        }
      case 'checkin':
        final log = DailyLog.fromJson({...d, 'petId': petId});
        log.by ??= by;
        _logs.removeWhere((l) => l.id == log.id || (l.petId == petId && _sameDay(l.date, log.date)));
        _logs.add(log);
        changed = true;
      case 'weight':
        final kg = (d['kg'] as num?)?.toDouble();
        if (kg != null && kg > 0 && kg < 500) {
          final when = at(d['date']);
          final had = _weights.where((w) => w.petId == petId && _sameDay(w.date, when)).firstOrNull;
          if (had?.kg != double.parse(kg.toStringAsFixed(2))) {
            _weights.removeWhere((w) => w.petId == petId && _sameDay(w.date, when));
            _weights.add(WeightEntry(id: newId('w'), petId: petId, date: when, kg: double.parse(kg.toStringAsFixed(2))));
            final pet = pets?.byId(petId);
            if (pet != null && !pet.isShared && weights(petId).last.date == when) {
              pet.weightKg = double.parse(kg.toStringAsFixed(1));
              pets!.update(pet);
            }
            changed = true;
          }
        }
      case 'reminder':
        final r = reminders.where((x) => x.id == d['id'] && x.petId == petId && !x.archived).firstOrNull;
        // once per day: a carer's tap and the owner's copy arriving later must not move it twice
        if (r != null && !(r.history.isNotEmpty && _sameDay(r.history.first, DateTime.now()))) {
          r.history.insert(0, DateTime.now());
          if (r.history.length > 20) r.history.removeLast();
          if (r.every > 0) {
            r.due = _dateOnly(DateTime.now()).add(Duration(days: r.every));
          } else {
            r.archived = true;
          }
          changed = true;
        }
    }
    if (changed) _shared.contains(petId) ? notifyListeners() : save();
    return changed;
  }

  void _dropPet(String petId) {
    _care.remove(petId);
    _careDone.remove(petId);
    _targets.remove(petId);
    _logs.removeWhere((e) => e.petId == petId);
    _weights.removeWhere((e) => e.petId == petId);
    _events.removeWhere((e) => e.petId == petId);
    medicines.removeWhere((e) => e.petId == petId);
    vaccines.removeWhere((e) => e.petId == petId);
    documents.removeWhere((e) => e.petId == petId);
    reminders.removeWhere((e) => e.petId == petId);
  }

  // ---------------------------------------------------------------- daily care (cross-feature API)

  PetsStore? _pets;

  /// Lets the store look up a pet's species for its default checklist (also done by the Health screens and seedDemo).
  void bindPets(PetsStore pets) => _pets = pets;

  List<CareTask> _defs(String petId, {String? species}) {
    final have = _care[petId];
    if (have != null) return have;
    final sp = species ?? _pets?.byId(petId)?.species;
    final defs = HealthContent.careDefaults(sp ?? 'dog');
    final list = [for (var i = 0; i < defs.length; i++) CareTask(id: 'ct_${petId}_$i', petId: petId, kind: defs[i].$1, label: defs[i].$2, time: defs[i].$3)];
    if (sp != null) _care[petId] = list; // only remember once the species is known
    return list;
  }

  /// Make sure a pet's checklist exists (uses its species defaults).
  void ensureCare(Pet pet) => _defs(pet.id, species: pet.species);

  /// Binds the pets store and makes sure every pet has a checklist.
  void syncPets(PetsStore pets) {
    _pets = pets;
    for (final p in pets.pets) {
      ensureCare(p);
    }
  }

  /// Today's checklist in the family's order (new tasks go in by time; the list can be dragged into
  /// any order on the Daily care screen), with [CareTask.done] filled in.
  List<CareTask> careTasks(String petId) {
    final done = _careDone[petId]?[todayIso()] ?? const [];
    return _defs(petId).map((t) => t.copy(done: done.contains(t.id))).toList();
  }

  /// Move a checklist task from [from] to [to] (indexes in [careTasks]).
  void reorderCare(String petId, int from, int to) {
    if (!canEdit(petId)) return;
    final list = _care[petId] ??= _defs(petId);
    if (from < 0 || from >= list.length) return;
    final t = list.removeAt(from);
    list.insert(to.clamp(0, list.length), t);
    save();
  }

  // ---------------------------------------------------------------- one-tap daily logs
  final List<CareEvent> _events = [];

  /// Logs on [day], newest first.
  List<CareEvent> eventsOn(String petId, DateTime day) =>
      _events.where((e) => e.petId == petId && _sameDay(e.at, day)).toList()..sort((a, b) => b.at.compareTo(a.at));

  CareEvent? lastEvent(String petId, String kind) {
    CareEvent? best;
    for (final e in _events) {
      if (e.petId == petId && e.kind == kind && (best == null || e.at.isAfter(best.at))) best = e;
    }
    return best;
  }

  /// Log [kind] now. Also ticks the first undone daily-care task of the same kind (Fed → Breakfast).
  CareEvent logEvent(String petId, String kind, {String? by, DateTime? at}) {
    final careKind = kQuickLogs.where((q) => q.$1 == kind).map((q) => q.$4).firstOrNull ?? '';
    String? ticked;
    if (careKind.isNotEmpty) {
      final task = careTasks(petId).where((t) => !t.done && t.kind == careKind).firstOrNull;
      if (task != null) {
        _careDone.putIfAbsent(petId, () => {}).putIfAbsent(todayIso(), () => []).add(task.id);
        ticked = task.id;
      }
    }
    final e = CareEvent(id: newId('ev'), petId: petId, kind: kind, at: at ?? DateTime.now(), by: by, taskId: ticked);
    _events.add(e);
    save();
    _tell(petId, 'event', {'id': e.id, 'kind': kind, 'at': e.at.toIso8601String(), 'task': ticked});
    return e;
  }

  /// Remove a log (Undo). Unticks the care task it ticked.
  void removeEvent(String id) {
    final e = _events.where((x) => x.id == id).firstOrNull;
    if (e == null) return;
    _events.remove(e);
    if (e.taskId != null) _careDone[e.petId]?[isoDate(e.at)]?.remove(e.taskId);
    save();
    _tell(e.petId, 'event', {'id': e.id, 'remove': true});
  }

  /// Whether care task [taskId] is ticked off on [day] (today when null).
  bool isCareDone(String petId, String taskId, [DateTime? day]) => (_careDone[petId]?[isoDate(day ?? DateTime.now())] ?? const []).contains(taskId);

  /// Tick care task [taskId] off for today and log it like the matching quick log (Breakfast → Fed),
  /// so the history stays right. Does nothing if it is already done. Returns the log, if one was added.
  CareEvent? completeCareTask(String petId, String taskId, {String? by, DateTime? at}) {
    final task = _defs(petId).where((t) => t.id == taskId).firstOrNull;
    if (task == null || isCareDone(petId, taskId)) return null;
    _careDone.putIfAbsent(petId, () => {}).putIfAbsent(todayIso(), () => []).add(taskId);
    final kind = kQuickLogs.where((q) => q.$4 == task.kind && q.$4.isNotEmpty).map((q) => q.$1).firstOrNull;
    CareEvent? e;
    if (kind != null) {
      e = CareEvent(id: newId('ev'), petId: petId, kind: kind, at: at ?? DateTime.now(), by: by, taskId: taskId);
      _events.add(e);
    }
    save();
    _tell(petId, 'care', {'task': taskId, 'day': todayIso(), 'event': e?.id, 'kind': e?.kind, 'at': (e?.at ?? DateTime.now()).toIso8601String()});
    return e;
  }

  void toggleCare(String petId, String taskId) {
    final day = _careDone.putIfAbsent(petId, () => {}).putIfAbsent(todayIso(), () => []);
    final on = !day.contains(taskId);
    on ? day.add(taskId) : day.remove(taskId);
    save();
    _tell(petId, 'care', {'task': taskId, 'day': todayIso(), if (!on) 'off': true});
  }

  /// Fraction (0..1) of the checklist done on [day].
  double careRatio(String petId, DateTime day) {
    final defs = _defs(petId);
    if (defs.isEmpty) return 0;
    final done = _careDone[petId]?[isoDate(day)] ?? const [];
    return defs.where((t) => done.contains(t.id)).length / defs.length;
  }

  /// Days in a row with all care done (today counts once it is complete).
  int streak(String petId) {
    if (_defs(petId).isEmpty) return 0;
    var day = _dateOnly(DateTime.now());
    if (careRatio(petId, day) < 1) day = day.subtract(const Duration(days: 1));
    var n = 0;
    while (careRatio(petId, day) >= 1 && n < 365) {
      n++;
      day = day.subtract(const Duration(days: 1));
    }
    return n;
  }

  void saveCareTask(CareTask t) {
    if (!canEdit(t.petId)) return;
    final list = _care[t.petId] ??= _defs(t.petId);
    final i = list.indexWhere((x) => x.id == t.id);
    if (i >= 0) {
      list[i] = t;
    } else {
      // a new task goes in at its time of day
      final at = list.indexWhere((x) => (x.time ?? '99').compareTo(t.time ?? '99') > 0);
      at < 0 ? list.add(t) : list.insert(at, t);
    }
    save();
  }

  void deleteCareTask(String petId, String taskId) {
    if (!canEdit(petId)) return;
    (_care[petId] ??= _defs(petId)).removeWhere((t) => t.id == taskId);
    save();
  }

  void resetCare(Pet pet) {
    if (!canEdit(pet.id)) return;
    _care.remove(pet.id);
    ensureCare(pet);
    save();
  }

  // ---------------------------------------------------------------- reminders

  List<Reminder> remindersFor(String petId, {bool archived = false}) =>
      reminders.where((r) => r.petId == petId && r.archived == archived).toList()..sort((a, b) => archived ? b.due.compareTo(a.due) : a.due.compareTo(b.due));

  List<Reminder> upcoming(String petId, {int limit = 3}) => remindersFor(petId).take(limit).toList();

  Reminder? reminderById(String? id) => reminders.where((r) => r.id == id).firstOrNull;

  void saveReminder(Reminder r) {
    if (!canEdit(r.petId)) return;
    if (!reminders.contains(r)) reminders.add(r);
    r.kind = reminderKind(r.title);
    save();
  }

  void deleteReminder(String id) {
    reminders.removeWhere((r) => r.id == id && canEdit(r.petId));
    save();
  }

  /// Mark done: records history; a repeating reminder moves to its next date, a one-off is archived.
  void markReminderDone(Reminder r, {String? by}) {
    r.history.insert(0, DateTime.now());
    if (r.history.length > 20) r.history.removeLast();
    if (r.every > 0) {
      r.due = _dateOnly(DateTime.now()).add(Duration(days: r.every));
    } else {
      r.archived = true;
    }
    save();
    _tell(r.petId, 'reminder', {'id': r.id});
  }

  void snoozeReminder(Reminder r, int days) {
    if (!canEdit(r.petId)) return;
    final today = _dateOnly(DateTime.now());
    final base = r.due.isAfter(today) ? r.due : today;
    r.due = base.add(Duration(days: days));
    save();
  }

  // ---------------------------------------------------------------- check-ins

  List<DailyLog> logs(String petId) => _logs.where((l) => l.petId == petId).toList()..sort((a, b) => b.date.compareTo(a.date));

  DailyLog? logOn(String petId, DateTime day) => _logs.where((l) => l.petId == petId && _sameDay(l.date, day)).firstOrNull;

  DailyLog? todayLog(String petId) => logOn(petId, DateTime.now());

  /// Insert or replace the log for its pet and day.
  void saveLog(DailyLog log) {
    _logs.removeWhere((l) => l.id == log.id || (l.petId == log.petId && _sameDay(l.date, log.date)));
    _logs.add(log);
    save();
    _tell(log.petId, 'checkin', log.toJson());
  }

  void deleteLog(String id) {
    _logs.removeWhere((l) => l.id == id && canEdit(l.petId));
    save();
  }

  // ---------------------------------------------------------------- weight

  List<WeightEntry> weights(String petId) => _weights.where((w) => w.petId == petId).toList()..sort((a, b) => a.date.compareTo(b.date));

  double? latestWeight(String petId) => weights(petId).lastOrNull?.kg;

  /// Adds a weight (kg). Also updates the pet profile when it is the newest entry.
  void addWeight(String petId, double kg, {DateTime? date, PetsStore? pets}) {
    final d = date ?? DateTime.now();
    _weights.removeWhere((w) => w.petId == petId && _sameDay(w.date, d));
    _weights.add(WeightEntry(id: newId('w'), petId: petId, date: d, kg: double.parse(kg.toStringAsFixed(2))));
    final pet = pets?.byId(petId);
    if (pet != null && weights(petId).last.date == d) {
      pet.weightKg = double.parse(kg.toStringAsFixed(1));
      if (!pet.isShared) pets!.update(pet);
    }
    save();
    _tell(petId, 'weight', {'kg': kg, 'date': d.toIso8601String()});
  }

  void deleteWeight(String id) {
    _weights.removeWhere((w) => w.id == id && canEdit(w.petId));
    save();
  }

  /// [minKg, maxKg] target range, or null.
  (double, double)? target(String petId) {
    final t = _targets[petId];
    return t == null || t.length < 2 ? null : (t[0], t[1]);
  }

  void setTarget(String petId, double? minKg, double? maxKg) {
    if (!canEdit(petId)) return;
    if (minKg == null || maxKg == null) {
      _targets.remove(petId);
    } else {
      _targets[petId] = [math.min(minKg, maxKg), math.max(minKg, maxKg)];
    }
    save();
  }

  /// Percent change over the last [days] days (null with fewer than two entries).
  double? weightChangePct(String petId, {int days = 30}) {
    final since = DateTime.now().subtract(Duration(days: days));
    final w = weights(petId).where((e) => e.date.isAfter(since)).toList();
    if (w.length < 2) return null;
    return (w.last.kg - w.first.kg) / w.first.kg * 100;
  }

  // ---------------------------------------------------------------- medicines, vaccines, documents

  List<Medicine> medicinesFor(String petId, {bool includeEnded = false}) => medicines.where((m) => m.petId == petId && (includeEnded || m.active)).toList();
  Medicine? medicineById(String? id) => medicines.where((m) => m.id == id).firstOrNull;

  void saveMedicine(Medicine m) {
    if (!canEdit(m.petId)) return;
    if (!medicines.contains(m)) medicines.add(m);
    save();
  }

  void deleteMedicine(String id) {
    medicines.removeWhere((m) => m.id == id && canEdit(m.petId));
    save();
  }

  /// Marks the next dose of today as given (or undoes the last one when [undo]).
  void giveDose(Medicine m, {bool undo = false}) {
    final k = todayIso();
    final g = m.givenOn(DateTime.now());
    if (undo) {
      if (g > 0) m.given.remove('$k:${g - 1}');
      if (m.supply != null) m.supply = m.supply! + 1;
    } else {
      final due = math.max(1, m.dosesOn(DateTime.now()));
      if (g >= due) return;
      m.given.add('$k:$g');
      if (m.supply != null && m.supply! > 0) m.supply = m.supply! - 1;
    }
    save();
    _tell(m.petId, 'dose', {'id': m.id, 'day': k, 'slot': undo ? g - 1 : g, if (undo) 'undo': true});
  }

  List<Vaccine> vaccinesFor(String petId) => vaccines.where((v) => v.petId == petId).toList()..sort((a, b) => a.due.compareTo(b.due));
  Vaccine? vaccineById(String? id) => vaccines.where((v) => v.id == id).firstOrNull;

  void saveVaccine(Vaccine v, {bool remind = false}) {
    if (!canEdit(v.petId)) return;
    if (!vaccines.contains(v)) vaccines.add(v);
    if (remind) {
      final existing = reminders.where((r) => r.petId == v.petId && !r.archived && r.title.toLowerCase().startsWith(v.name.toLowerCase())).firstOrNull;
      if (existing != null) {
        existing.due = v.due;
      } else {
        reminders.add(Reminder(id: newId('r'), petId: v.petId, title: '${v.name} booster', due: v.due, every: 365, kind: 'vaccine'));
      }
    }
    save();
  }

  void markVaccineGiven(Vaccine v) {
    if (!canEdit(v.petId)) return;
    final gap = v.due.difference(v.given).inDays; // keep the vaccine's own interval (e.g. rabies every 3 years)
    v.given = _dateOnly(DateTime.now());
    v.due = v.given.add(Duration(days: gap >= 28 ? gap : 365));
    for (final r in reminders.where((r) => r.petId == v.petId && !r.archived && r.title.toLowerCase().startsWith(v.name.toLowerCase()))) {
      r.history.insert(0, DateTime.now());
      r.due = v.due;
    }
    save();
  }

  void deleteVaccine(String id) {
    vaccines.removeWhere((v) => v.id == id && canEdit(v.petId));
    save();
  }

  List<HealthDoc> documentsFor(String petId) => documents.where((d) => d.petId == petId).toList()..sort((a, b) => b.date.compareTo(a.date));
  HealthDoc? documentById(String? id) => documents.where((d) => d.id == id).firstOrNull;

  void saveDocument(HealthDoc d) {
    if (!canEdit(d.petId)) return;
    if (!documents.contains(d)) documents.add(d);
    save();
  }

  void deleteDocument(String id) {
    documents.removeWhere((d) => d.id == id && canEdit(d.petId));
    save();
  }

  // ---------------------------------------------------------------- wellness (cross-feature API)

  /// Wellness parts 0..100: Appetite, Energy, Weight, Routine. Not a medical score.
  Map<String, int> wellnessParts(String petId) {
    final since = _dateOnly(DateTime.now()).subtract(const Duration(days: 6));
    final wk = logs(petId).where((l) => !l.date.isBefore(since)).toList();
    double avg(Iterable<double> v, double fallback) => v.isEmpty ? fallback : v.reduce((a, b) => a + b) / v.length;
    const appScore = [20.0, 60.0, 94.0, 90.0];
    const enScore = [20.0, 64.0, 90.0, 94.0];
    final appetite = avg(wk.where((l) => l.appetite != null).map((l) => appScore[l.appetite!.clamp(0, 3)]), 80);
    final energy = avg(wk.where((l) => l.energy != null).map((l) => enScore[l.energy!.clamp(0, 3)]), 80);
    final issues = avg(wk.map((l) => l.issues), 0);

    var weight = 82.0;
    final pct = weightChangePct(petId);
    if (pct != null) weight = 96 - pct.abs() * 5;
    final latest = latestWeight(petId), tg = target(petId);
    if (latest != null && tg != null) weight -= latest < tg.$1 ? (tg.$1 - latest) / tg.$1 * 200 : latest > tg.$2 ? (latest - tg.$2) / tg.$2 * 200 : 0;
    final w = weights(petId);
    if (w.isNotEmpty && DateTime.now().difference(w.last.date).inDays > 45) weight -= 8;

    final ratios = [for (var i = 1; i <= 7; i++) careRatio(petId, DateTime.now().subtract(Duration(days: i)))];
    var routine = avg(ratios, .8) * 100 - 6;
    routine -= vaccinesFor(petId).where((v) => v.status == 'overdue').length * 15;
    routine -= remindersFor(petId).where((r) => r.overdue).length * 5;
    int c(double v) => v.clamp(5, 100).round();
    return {'Appetite': c(appetite - issues * 6), 'Energy': c(energy - issues * 4), 'Weight': c(weight), 'Routine': c(routine)};
  }

  /// 0–100 score from the latest check-ins, weight, care routine and vaccines.
  int wellness(String petId) {
    final p = wellnessParts(petId).values;
    return (p.reduce((a, b) => a + b) / p.length).round().clamp(0, 100);
  }

  // ---------------------------------------------------------------- persistence

  /// Empties the account's own records. Shared pets' records stay (see [dropShared]).
  @override
  void clear() {
    bool own(String petId) => !_shared.contains(petId);
    _care.removeWhere((k, _) => own(k));
    _careDone.removeWhere((k, _) => own(k));
    _targets.removeWhere((k, _) => own(k));
    _logs.removeWhere((e) => own(e.petId));
    _weights.removeWhere((e) => own(e.petId));
    _events.removeWhere((e) => own(e.petId));
    medicines.removeWhere((e) => own(e.petId));
    vaccines.removeWhere((e) => own(e.petId));
    documents.removeWhere((e) => own(e.petId));
    reminders.removeWhere((e) => own(e.petId));
  }

  /// The account's own records (shared pets are left out: they are saved by their owner).
  @override
  Map<String, dynamic> toJson() => _dump((id) => !_shared.contains(id));

  Map<String, dynamic> _dump(bool Function(String petId) keep) {
    // keep 90 days of care ticks
    final old = isoDate(DateTime.now().subtract(const Duration(days: 90)));
    for (final m in _careDone.values) {
      m.removeWhere((k, _) => k.compareTo(old) < 0);
    }
    final since = DateTime.now().subtract(const Duration(days: 60));
    return {
      'care': {for (final e in _care.entries) if (keep(e.key)) e.key: e.value.map((t) => t.toJson()).toList()},
      'careDone': {for (final e in _careDone.entries) if (keep(e.key)) e.key: e.value},
      'logs': [for (final e in _logs) if (keep(e.petId)) e.toJson()],
      'weights': [for (final e in _weights) if (keep(e.petId)) e.toJson()],
      'events': [for (final e in _events) if (keep(e.petId) && e.at.isAfter(since)) e.toJson()],
      'targets': {for (final e in _targets.entries) if (keep(e.key)) e.key: e.value},
      'medicines': [for (final e in medicines) if (keep(e.petId)) e.toJson()],
      'vaccines': [for (final e in vaccines) if (keep(e.petId)) e.toJson()],
      'documents': [for (final e in documents) if (keep(e.petId)) e.toJson()],
      'reminders': [for (final e in reminders) if (keep(e.petId)) e.toJson()],
    };
  }

  @override
  void fromJson(Map<String, dynamic> j) => _load(j, (id) => !_shared.contains(id));

  void _load(Map<String, dynamic> j, bool Function(String petId) keep) {
    List<Map<String, dynamic>> list(String k) => ((j[k] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
    ((j['care'] as Map?) ?? const {}).forEach((k, v) {
      if (keep('$k')) _care['$k'] = (v as List).map((e) => CareTask.fromJson((e as Map).cast<String, dynamic>())).toList();
    });
    ((j['careDone'] as Map?) ?? const {}).forEach((pet, days) {
      if (keep('$pet')) _careDone['$pet'] = (days as Map).map((d, ids) => MapEntry('$d', (ids as List).map((e) => '$e').toList()));
    });
    ((j['targets'] as Map?) ?? const {}).forEach((k, v) {
      if (keep('$k')) _targets['$k'] = (v as List).map((e) => (e as num).toDouble()).toList();
    });
    _logs.addAll(list('logs').map(DailyLog.fromJson).where((e) => keep(e.petId)));
    _weights.addAll(list('weights').map(WeightEntry.fromJson).where((e) => keep(e.petId)));
    _events.addAll(list('events').map(CareEvent.fromJson).where((e) => keep(e.petId)));
    medicines.addAll(list('medicines').map(Medicine.fromJson).where((e) => keep(e.petId)));
    vaccines.addAll(list('vaccines').map(Vaccine.fromJson).where((e) => keep(e.petId)));
    documents.addAll(list('documents').map(HealthDoc.fromJson).where((e) => keep(e.petId)));
    reminders.addAll(list('reminders').map(Reminder.fromJson).where((e) => keep(e.petId)));
  }

  // ---------------------------------------------------------------- demo

  @override
  void seedDemo(Object services) {
    final s = services as AppServices;
    final now = DateTime.now();
    final today = _dateOnly(now);
    DateTime ago(int d) => today.subtract(Duration(days: d));
    DateTime ahead(int d) => today.add(Duration(days: d));
    final rnd = math.Random(7);
    const family = ['Sara', 'Ali']; // the demo owner and a helper (Settings › Family and helpers)

    bindPets(s.pets);
    for (final pet in s.pets.pets) {
      final id = pet.id;
      final dog = pet.species == 'dog';
      ensureCare(pet);
      final tasks = _defs(id);

      // care: 6 full days in a row, a missed task 7 days ago, today partly done
      final done = _careDone.putIfAbsent(id, () => {});
      for (var d = 13; d >= 1; d--) {
        final ids = tasks.map((t) => t.id).toList();
        if (d == 7) ids.removeLast();
        if (d == 10) ids.removeAt(0);
        done[isoDate(ago(d))] = ids;
      }
      done[todayIso()] = tasks.take(2).map((t) => t.id).toList();

      // a week of check-ins (Milo drank more water the last three days)
      for (var d = 7; d >= 1; d--) {
        _logs.add(DailyLog(
          id: newId('l$d$id'),
          petId: id,
          date: ago(d),
          appetite: d == 5 ? 1 : (d % 3 == 0 ? 3 : 2),
          energy: d == 5 ? 1 : (d % 4 == 0 ? 3 : 2),
          mood: d == 5 ? 'calm' : (dog ? 'happy' : 'calm'),
          water: dog && d <= 3 ? 'high' : 'normal',
          stool: d == 5 ? 'soft' : 'normal',
          note: dog && d == 2 ? 'Long walk in the sun, drank a lot after.' : (!dog && d == 4 ? 'Slept on the sofa most of the day.' : null),
          by: family[d % 2],
        ));
      }

      // weight: 6 months of entries; Milo 13.8 → 14.2 kg over the last 30 days
      final endKg = dog ? 14.2 : 5.1;
      final startKg = dog ? 13.8 : 5.0;
      for (var d = 180; d > 0; d -= (d > 30 ? 14 : 4)) {
        double kg;
        if (d > 30) {
          kg = startKg - (d - 30) / 150 * (dog ? .5 : .15) + (rnd.nextDouble() - .5) * (dog ? .12 : .04);
        } else {
          kg = startKg + (30 - d) / 30 * (endKg - startKg) + (d == 0 ? 0 : (rnd.nextDouble() - .5) * (dog ? .1 : .03));
        }
        _weights.add(WeightEntry(id: newId('w$d$id'), petId: id, date: ago(d), kg: double.parse(kg.toStringAsFixed(2))));
      }
      _weights.add(WeightEntry(id: newId('w0$id'), petId: id, date: today, kg: endKg));
      _targets[id] = dog ? [13.5, 15.0] : [4.5, 5.5];

      if (dog) {
        vaccines.addAll([
          Vaccine(id: 'v_milo_rab', petId: id, name: 'Rabies', given: DateTime(now.year - 3, ahead(11).month, ahead(11).day), due: ahead(11)),
          Vaccine(id: 'v_milo_dhpp', petId: id, name: 'DHPP booster', given: ago(115), due: ago(115).add(const Duration(days: 365))),
          Vaccine(id: 'v_milo_bord', petId: id, name: 'Bordetella', given: ago(265), due: ago(265).add(const Duration(days: 365))),
          Vaccine(id: 'v_milo_lepto', petId: id, name: 'Leptospirosis', given: ago(115), due: ago(115).add(const Duration(days: 365))),
        ]);
        medicines.addAll([
          Medicine(id: 'm_milo_apo', petId: id, name: 'Apoquel', frequency: 'daily', times: ['08:00'], withFood: true, start: ago(12), end: ahead(18), supply: 18, notes: 'For the itchy skin flare-up.', given: [for (var d = 12; d >= 1; d--) '${isoDate(ago(d))}:0', '${todayIso()}:0']),
          Medicine(id: 'm_milo_hw', petId: id, name: 'Heartworm chew', frequency: 'monthly', times: ['20:00'], start: DateTime(now.year, now.month - 3, now.day)),
        ]);
        documents.addAll([
          HealthDoc(id: 'd_milo_vax', petId: id, title: 'Vaccination certificate', date: ago(112), kind: 'file', pages: 1, note: 'Rabies, DHPP and Leptospirosis.'),
          HealthDoc(id: 'd_milo_blood', petId: id, title: 'Blood panel results', date: ago(182), kind: 'file', pages: 3, note: 'All values in the normal range.'),
          HealthDoc(id: 'd_milo_adopt', petId: id, title: 'Adoption papers', date: DateTime(now.year - 3, 4, 14), kind: 'file', pages: 2),
          HealthDoc(id: 'd_milo_note', petId: id, title: 'Food allergy note', date: ago(40), kind: 'note', note: 'Itchy after chicken treats. Fine on lamb and fish. Avoid chicken.'),
        ]);
        reminders.addAll([
          Reminder(id: 'r_milo_flea', petId: id, title: 'Flea & tick treatment', due: ahead(3), every: 30, history: [ago(27)]),
          Reminder(id: 'r_milo_rab', petId: id, title: 'Rabies booster', due: ahead(11), every: 365),
          Reminder(id: 'r_milo_worm', petId: id, title: 'Worming', due: ahead(24), every: 90, history: [ago(66)]),
          Reminder(id: 'r_milo_check', petId: id, title: 'Annual check-up', due: ahead(40), every: 365, history: [ago(325)], notes: 'Check the itchy paws.'),
          Reminder(id: 'r_milo_nail', petId: id, title: 'Nail trim', due: ago(1), every: 30, history: [ago(31)]),
        ]);
      } else {
        vaccines.addAll([
          Vaccine(id: 'v_miso_rab', petId: id, name: 'Rabies', given: ago(200), due: ago(200).add(const Duration(days: 365 * 3))),
          Vaccine(id: 'v_miso_fvrcp', petId: id, name: 'FVRCP', given: ago(200), due: ago(200).add(const Duration(days: 365))),
        ]);
        documents.addAll([
          HealthDoc(id: 'd_miso_vax', petId: id, title: 'Vaccine card', date: ago(200), kind: 'file', pages: 1),
          HealthDoc(id: 'd_miso_dent', petId: id, title: 'Dental check notes', date: ago(95), kind: 'note', note: 'Mild tartar on back teeth. Recheck in 6 months.'),
        ]);
        reminders.addAll([
          Reminder(id: 'r_miso_flea', petId: id, title: 'Flea & worm treatment', due: ahead(5), every: 30, history: [ago(25)]),
          Reminder(id: 'r_miso_dent', petId: id, title: 'Dental check', due: ahead(85), every: 180, history: [ago(95)]),
          Reminder(id: 'r_miso_check', petId: id, title: 'Annual check-up', due: ahead(120), every: 365),
        ]);
      }
      // one-tap logs: this morning (only times already passed) and yesterday
      final plan = dog
          ? [('walk', 7, 30, 'Sara'), ('poop', 7, 40, 'Sara'), ('food', 8, 5, 'Sara'), ('water', 9, 0, 'Ali')]
          : [('food', 7, 45, 'Sara'), ('water', 8, 0, 'Sara')];
      for (final (k, hh, mm, by) in plan) {
        final t = DateTime(today.year, today.month, today.day, hh, mm);
        if (t.isBefore(now)) _events.add(CareEvent(id: 'ev_${id}_$k', petId: id, kind: k, at: t, by: by));
        _events.add(CareEvent(id: 'ev_${id}_${k}_y', petId: id, kind: k, at: t.subtract(const Duration(days: 1)), by: by));
      }
    }
    save();
  }
}
