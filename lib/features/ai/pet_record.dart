import '../../data/app_services.dart';
import '../../data/pets_store.dart';
import '../health/health_store.dart';
import 'ai_cloud.dart';

/// Everything Petlee knows about one pet, as short plain text for Ask Petlee (the AI): profile,
/// medicines (with what they were for and how they worked), vaccines, reminders, weight, check-ins,
/// earlier health problems, care, earlier checks and chats, documents and remembered facts. The past
/// lets the AI see when the same problem happened before and what helped then.
///
/// The same data always gives the same text (fixed order, dates without times where possible), so
/// the AI provider can reuse it from its cache between messages. Each list is capped so the record stays small.
String petRecord(AppServices app, Pet pet, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final h = app.health;
  final b = StringBuffer();
  String d(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';
  String days(DateTime t) {
    final n = DateTime(t.year, t.month, t.day).difference(DateTime(today.year, today.month, today.day)).inDays;
    return n == 0 ? 'today' : (n < 0 ? '${-n} days ago' : 'in $n days');
  }

  void section(String title, Iterable<String> lines) {
    final l = lines.where((x) => x.trim().isNotEmpty).toList();
    if (l.isEmpty) return;
    b.writeln('\n$title');
    for (final x in l) {
      b.writeln('- $x');
    }
  }

  b.writeln('Today: ${d(today)}');
  // profile
  final age = pet.ageYears;
  section('Profile', [
    'Name: ${pet.name}',
    'Species: ${pet.speciesLabel}${pet.breed.isEmpty ? '' : ', breed: ${pet.breed}'}',
    'Sex: ${pet.sex == 'f' ? 'female' : 'male'}, ${pet.neutered ? (pet.sex == 'f' ? 'spayed' : 'neutered') : 'not neutered'}',
    if (age != null) 'Age: ${age < 1 ? '${(age * 12).floor()} months' : '${age.toStringAsFixed(1)} years'} (born ${d(pet.birthday!)})',
    if (pet.weightKg != null) 'Weight: ${_kg(pet.weightKg!)}',
    'Allergies: ${pet.allergies.trim().isEmpty ? 'none recorded' : pet.allergies.trim()}',
    'Long-term conditions: ${pet.conditions.trim().isEmpty ? 'none recorded' : pet.conditions.trim()}',
    if (pet.gotchaDay != null) 'Adopted: ${d(pet.gotchaDay!)}',
    if (app.account.region.isNotEmpty) 'Owner\'s country code: ${app.account.region}',
  ]);

  // medicines
  final meds = h.medicinesFor(pet.id, includeEnded: true);
  section('Medicines now', [
    for (final m in meds.where((m) => m.active))
      '${m.name}: ${m.frequency == 'asNeeded' ? 'as needed' : '${m.frequency} at ${m.times.join(', ')}'}${m.withFood ? ', with food' : ''}'
          ', since ${d(m.start)}${m.end == null ? '' : ', until ${d(m.end!)}'}${m.supply == null ? '' : ', ${m.supply} doses left'}'
          '${m.notes.trim().isEmpty ? '' : ' (${m.notes.trim()})'}',
  ]);
  section('Medicines before (newest first; notes say what each was for and how it worked)', [
    for (final m in (meds.where((m) => !m.active).toList()..sort((a, b) => b.start.compareTo(a.start))).take(20))
      '${m.name}: ${d(m.start)} to ${m.end == null ? '?' : d(m.end!)}'
          '${m.notes.trim().isEmpty ? '' : ' (${_cut(m.notes.trim(), 160)})'}',
  ]);

  // vaccines and reminders
  section('Vaccines', [
    for (final v in h.vaccinesFor(pet.id).take(12)) '${v.name}: given ${d(v.given)}, due ${d(v.due)} (${v.status == 'overdue' ? 'OVERDUE' : v.status == 'soon' ? 'due soon' : 'up to date'})',
  ]);
  section('Upcoming reminders', [
    for (final r in h.remindersFor(pet.id).take(8)) '${r.title}: ${r.overdue ? 'OVERDUE since ${d(r.due)}' : 'due ${d(r.due)} (${days(r.due)})'}${r.every > 0 ? ', repeats every ${r.every} days' : ''}',
  ]);

  // weight
  final ws = h.weights(pet.id);
  final change = h.weightChangePct(pet.id);
  final target = h.target(pet.id);
  section('Weight', [
    if (ws.isNotEmpty) 'Recent: ${ws.reversed.take(6).map((w) => '${_kg(w.kg)} on ${d(w.date)}').join('; ')}',
    if (change != null) 'Change over 30 days: ${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)}%',
    if (target != null) 'Healthy range set by owner: ${_kg(target.$1)} to ${_kg(target.$2)}',
  ]);

  // daily check-ins (last two weeks)
  final since = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 14));
  section('Daily check-ins, last 14 days (newest first)', [
    for (final l in h.logs(pet.id).where((l) => !l.date.isBefore(since)).take(14))
      '${d(l.date)}: ${l.flags.isEmpty ? 'all normal' : l.flags.join(', ')}'
          '${l.bcs == null ? '' : ', body condition ${l.bcs}/5'}${(l.note ?? '').trim().isEmpty ? '' : '. Note: ${l.note!.trim()}'}',
  ]);

  // health problems before the last two weeks, up to two years back
  final longAgo = DateTime(today.year - 2, today.month, today.day);
  section('Earlier health problems from check-ins (newest first)', [
    for (final l in h.logs(pet.id).where((l) => l.date.isBefore(since) && !l.date.isBefore(longAgo)).where((l) => l.flags.isNotEmpty || (l.note ?? '').trim().isNotEmpty).take(30))
      '${d(l.date)}: ${l.flags.isEmpty ? 'note' : l.flags.join(', ')}${(l.note ?? '').trim().isEmpty ? '' : '. Note: ${_cut(l.note!.trim(), 120)}'}',
  ]);

  // care (what was done when, and the daily routine)
  final tasks = h.careTasks(pet.id);
  section('Daily care routine', [
    if (tasks.isNotEmpty) tasks.map((t) => '${t.label}${(t.time ?? '').isEmpty ? '' : ' at ${t.time}'}').join('; '),
    if (h.streak(pet.id) > 1) 'Care streak: ${h.streak(pet.id)} days',
  ]);
  section('Last logged', [
    for (final q in kQuickLogs)
      if (h.lastEvent(pet.id, q.$1) case final e?) '${q.$3}: ${d(e.at)} ${_two(e.at.hour)}:${_two(e.at.minute)}',
  ]);

  // earlier checks in the app
  section('Earlier checks in Petlee (newest first)', [
    for (final c in app.ai.history(pet.id).take(15)) '${d(c.date)} ${c.kindLabel}: ${c.title} (urgency: ${c.urgency})${c.summary.isEmpty ? '' : ' - ${_cut(c.summary, 160)}'}',
  ]);
  // what the owner asked in earlier Ask Petlee chats (the chat open now is sent separately)
  final chat = app.ai.messages(pet.id);
  final earlier = chat.sublist(0, chat.length - AiCloud.currentTopic(chat, now: now).length);
  section('Earlier Ask Petlee chats, owner\'s messages (newest first)', [
    for (final m in earlier.reversed.where((m) => !m.fromAi && !m.isTopic && m.text.trim().isNotEmpty).take(15)) '${d(m.date)}: ${_cut(m.text.trim().replaceAll('\n', ' '), 140)}',
  ]);
  section('Health documents', [
    for (final doc in (h.documents.where((x) => x.petId == pet.id).toList()..sort((a, b) => b.date.compareTo(a.date))).take(15))
      '${d(doc.date)}: ${doc.title}${doc.note.trim().isEmpty ? '' : ' - ${_cut(doc.note.trim(), 300)}'}',
  ]);

  // things the owner told Petlee before (only with AI memory on)
  if (app.account.aiMemory) section('The owner told you before', app.ai.memory(pet.id).take(20));

  final s = b.toString().trim();
  return s.length > 15000 ? s.substring(0, 15000) : s;
}

String _two(int n) => n.toString().padLeft(2, '0');
String _kg(double kg) => '${kg.toStringAsFixed(kg < 10 ? 1 : 0)} kg';
String _cut(String s, int n) => s.length > n ? '${s.substring(0, n)}…' : s;
