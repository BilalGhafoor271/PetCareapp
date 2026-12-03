import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/avatar/pet_avatar.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../../data/pets_store.dart';
import 'health_store.dart';
import 'widgets/check_in_sheet.dart';
import 'widgets/health_widgets.dart';

/// Health tab. Today: how is your pet (one tap), quick log (Fed, Walk, Poop...), daily routine, medicines, coming up.
/// Records: weight, vaccines, documents and check-in history.
class HealthTab extends StatefulWidget {
  const HealthTab({super.key});
  @override
  State<HealthTab> createState() => _HealthTabState();
}

class _HealthTabState extends State<HealthTab> {
  String _seg = 'today';

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pet = app.pets.active;
    if (pet == null) return const PPTabPage(title: 'Health', children: [PPCard(child: PPEmpty('Add a pet to start tracking health.'))]);
    final h = app.health;
    h.syncPets(app.pets);
    final today = _seg == 'today';
    var i = 0;
    Widget e(Widget w) => PPEnter(index: i++, child: w);
    return PPTabPage(
      title: 'Health',
      actions: [PPIconButton(PPIcons.share, label: 'Share health summary', onTap: () => _share(context, pet))],
      children: [
        if (app.pets.pets.length > 1) const HealthPetSwitcher(),
        PPSegmented<String>(options: const [('today', 'Today'), ('rec', 'Records')], value: _seg, onChanged: (v) => setState(() => _seg = v)),
        // Today: what to do now. Records: history and papers.
        if (today) ...[
          e(_FeelCard(pet: pet)),
          e(_QuickLogCard(pet: pet)),
          e(_CareCard(pet: pet)),
          e(_MedicinesCard(pet: pet)),
          e(_RemindersCard(pet: pet)),
        ] else ...[
          e(_WeightCard(pet: pet)),
          e(_VaccinesCard(pet: pet)),
          e(_DocumentsCard(pet: pet)),
          e(_LogLink(pet: pet)),
        ],
      ],
    );
  }

  void _share(BuildContext context, Pet pet) {
    final app = context.appRead;
    final h = app.health;
    final unit = app.account.weightUnit;
    final kg = h.latestWeight(pet.id);
    final b = StringBuffer('${pet.name}: health summary (${Fmt.date(DateTime.now(), withYear: true)})\n');
    b.writeln('${pet.speciesLabel}${pet.breed.isEmpty ? '' : ', ${pet.breed}'}${pet.ageLabel.isEmpty ? '' : ', ${pet.ageLabel}'}');
    if (kg != null) b.writeln('Weight: ${Fmt.weight(kg, unit)}');
    if (pet.allergies.isNotEmpty) b.writeln('Allergies: ${pet.allergies}');
    final meds = h.medicinesFor(pet.id);
    if (meds.isNotEmpty) b.writeln('Medicines: ${meds.map((m) => '${m.name} (${m.scheduleLabel.toLowerCase()})').join(', ')}');
    final vx = h.vaccinesFor(pet.id);
    if (vx.isNotEmpty) b.writeln('Vaccines: ${vx.map((v) => '${v.name}, next ${Fmt.date(v.due, withYear: true)}').join('; ')}');
    final logs = h.logs(pet.id).take(7).toList();
    if (logs.isNotEmpty) {
      b.writeln('Last ${logs.length} check-ins:');
      for (final l in logs) {
        final f = l.flags;
        b.writeln('- ${Fmt.date(l.date)}: ${f.isEmpty ? 'normal' : f.join(', ')}${l.note == null ? '' : ' (${l.note})'}');
      }
    }
    SharePlus.instance.share(ShareParams(text: b.toString(), subject: '${pet.name} health summary'));
  }
}

// ----------------------------------------------------------------------------- how is your pet (one tap)

/// "How is Milo today?" in one tap: Good / Not great / Unwell. If something is off,
/// tap what you notice; every tap is saved straight away.
class _FeelCard extends StatelessWidget {
  const _FeelCard({required this.pet});
  final Pet pet;

  static const _notice = ['Not eating', 'Eating less', 'Low energy', 'Vomited', 'Diarrhea', 'Drinking more', 'Itching', 'Limping', 'Coughing', 'Sneezing'];

  static bool _isOn(DailyLog d, String k) => switch (k) {
        'Not eating' => d.appetite == 0,
        'Eating less' => d.appetite == 1,
        'Low energy' => d.energy != null && d.energy! <= 1,
        'Vomited' => d.vomit > 0,
        'Diarrhea' => d.stool == 'diarrhea',
        'Drinking more' => d.water == 'high',
        _ => d.symptoms.contains(k),
      };

  static void _toggle(DailyLog d, String k) {
    final on = _isOn(d, k);
    switch (k) {
      case 'Not eating':
        d.appetite = on ? null : 0;
      case 'Eating less':
        d.appetite = on ? null : 1;
      case 'Low energy':
        d.energy = on ? null : 0;
      case 'Vomited':
        d.vomit = on ? 0 : 1;
      case 'Diarrhea':
        d.stool = on ? null : 'diarrhea';
      case 'Drinking more':
        d.water = on ? null : 'high';
      default:
        on ? d.symptoms.remove(k) : d.symptoms.add(k);
    }
  }

  void _save(BuildContext context, void Function(DailyLog d) change) {
    final app = context.appRead;
    final d = draftLog(app.health, pet.id, DateTime.now());
    change(d);
    d.by = app.account.logger;
    app.health.saveLog(d);
  }

  void _setFeel(BuildContext context, String f) {
    _save(context, (d) {
      d.feel = f;
      if (f == 'good') {
        // all fine: clear the problems picked earlier today
        d
          ..appetite = 2
          ..energy = 2
          ..mood = d.mood == 'anxious' || d.mood == 'restless' ? 'happy' : (d.mood ?? 'happy')
          ..vomit = 0
          ..stool = d.stool == 'diarrhea' ? null : d.stool
          ..water = null;
        d.symptoms.clear();
      }
    });
    if (f == 'good') toastPP(context, 'Great! Saved for today.');
  }

  void _checkSymptoms(BuildContext context, DailyLog d) {
    const map = {'Not eating': 'Not eating', 'Vomited': 'Vomiting', 'Diarrhea': 'Diarrhea', 'Low energy': 'Lethargic / weak', 'Drinking more': 'Drinking a lot more', 'Itching': 'Itching / scratching', 'Limping': 'Limping', 'Coughing': 'Coughing', 'Sneezing': 'Sneezing'};
    final chips = [for (final k in _notice) if (_isOn(d, k) && map[k] != null) map[k]!];
    Navigator.pushNamed(context, Routes.symptomCheck, arguments: chips.isEmpty ? null : chips);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final saved = h.todayLog(pet.id);
    final feel = saved?.feel ?? (saved == null ? null : (saved.flags.isEmpty ? 'good' : 'meh'));
    final d = saved ?? draftLog(h, pet.id, DateTime.now());
    final he = pet.sex == 'f' ? 'she' : 'he';
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PetAvatar(spec: pet.avatar, photo: pet.photoPath, size: 48, background: '#EEF2E6', mood: feel == 'sick' ? 'sleepy' : 'calm', animate: false, label: pet.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('How is ${pet.name} today?', style: PPText.section.copyWith(color: c.ink)),
              Text(saved == null ? 'One tap is enough.' : 'Saved${saved.by == null ? '' : ' by ${saved.by}'} · tap to change', style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
        ]),
        if (context.app.account.helpers.isNotEmpty) ...[
          const SizedBox(height: 12),
          _WhoRow(),
        ],
        const SizedBox(height: 14),
        Row(children: [
          for (final (k, emoji, label, bg, fg) in [
            ('good', '😊', 'Good', c.leafSoft, c.leaf),
            ('meh', '😐', 'Not great', c.amberSoft, c.amberText),
            ('sick', '🤒', 'Unwell', c.redSoft, c.redText),
          ]) ...[
            if (k != 'good') const SizedBox(width: 8),
            Expanded(
              child: PPTap(
                onTap: () => _setFeel(context, k),
                selected: feel == k,
                semanticLabel: label,
                child: AnimatedContainer(
                  duration: PPMotion.select,
                  height: 84,
                  decoration: BoxDecoration(
                    color: feel == k ? bg : c.soft,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: feel == k ? fg : Colors.transparent, width: 2),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(emoji, style: const TextStyle(fontSize: 28)),
                    const SizedBox(height: 4),
                    Text(label, style: PPText.text(14, weight: 800, color: feel == k ? fg : c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ),
            ),
          ],
        ]),
        if (feel == 'meh' || feel == 'sick') ...[
          const SizedBox(height: 16),
          Text('What do you notice?', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in _notice)
              PPChip(k, expand: false, height: 38, showCheck: true, selected: _isOn(d, k), onTap: () => _save(context, (x) => _toggle(x, k))),
          ]),
          const SizedBox(height: 14),
          PPButton('Check what it could be', icon: PPIcons.pulse, height: 48, kind: PPButtonKind.ai, onTap: () => _checkSymptoms(context, d)),
          if (feel == 'sick') ...[
            const SizedBox(height: 8),
            Text('If $he is struggling to breathe, collapsed or bleeding a lot, use SOS now.', style: PPText.caption.copyWith(color: c.redText)),
          ],
        ],
        const SizedBox(height: 6),
        Center(
          child: PPTap(
            onTap: () => showCheckInSheet(context, draftLog(h, pet.id, DateTime.now()), petName: pet.name),
            semanticLabel: 'Add more details',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: Text('Add more details (water, poop, note)', style: PPText.label.copyWith(color: c.ink2, decoration: TextDecoration.underline, decorationColor: c.line)),
            ),
          ),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------- quick log

/// Big one-tap buttons for everyday things (Fed, Walk, Poop...), each showing when it last happened,
/// and today's timeline. Logging also ticks the matching task in Daily routine.
class _QuickLogCard extends StatelessWidget {
  const _QuickLogCard({required this.pet});
  final Pet pet;

  static String icon(String kind) => switch (kind) {
        'food' => PPIcons.food,
        'walk' => PPIcons.walk,
        'water' => PPIcons.water,
        'poop' => PPIcons.poop,
        'pee' => PPIcons.pee,
        'treat' => PPIcons.treat,
        'play' => PPIcons.paw,
        _ => PPIcons.heart,
      };

  void _log(BuildContext context, String kind) {
    final app = context.appRead;
    final e = app.health.logEvent(pet.id, kind, by: app.account.logger);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${quickLogLabel(kind)} · ${Fmt.time(e.at)}'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(label: 'Undo', onPressed: () => app.health.removeEvent(e.id)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final today = h.eventsOn(pet.id, DateTime.now());
    final palette = [(c.tanSoft, c.tanText), (c.leafSoft, c.leaf), (c.skySoft, c.skyText), (c.amberSoft, c.amberText)];
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const CardTitle('Quick log'),
        Text('Tap when it happens.', style: PPText.caption.copyWith(color: c.muted)),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - 3 * 8) / 4;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, (kind, label, _, _)) in kQuickLogs.indexed)
              SizedBox(
                width: w,
                child: PPTap(
                  onTap: () => _log(context, kind),
                  semanticLabel: 'Log $label',
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    decoration: BoxDecoration(color: palette[i % 4].$1, borderRadius: BorderRadius.circular(16)),
                    child: Column(children: [
                      PPIcon(icon(kind), size: 26, color: palette[i % 4].$2),
                      const SizedBox(height: 6),
                      Text(label, style: PPText.text(14, weight: 800, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(_last(h.lastEvent(pet.id, kind)), style: PPText.text(11, weight: 600, color: c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
        const SizedBox(height: 14),
        Text('Today', style: PPText.label.copyWith(color: c.ink)),
        if (today.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('Nothing logged yet today.', style: PPText.text(14, color: c.muted)),
          )
        else
          for (final (i, e) in today.indexed)
            PPListRow(
              divider: i > 0,
              minHeight: 48,
              leading: PPIcon(icon(e.kind), size: 20, color: c.ink2),
              title: quickLogLabel(e.kind),
              titleStyle: PPText.text(15, weight: 700, color: c.ink),
              subtitle: '${Fmt.time(e.at)}${e.by == null ? '' : ' · ${e.by}'}',
              trailing: PPIconButton(PPIcons.close, label: 'Remove', background: Colors.transparent, color: c.muted, onTap: () => context.appRead.health.removeEvent(e.id)),
            ),
      ]),
    );
  }

  static String _last(CareEvent? e) {
    if (e == null) return 'Not yet';
    final now = DateTime.now();
    final m = now.difference(e.at).inMinutes;
    if (m < 1) return 'Just now';
    if (m < 60) return '$m min ago';
    if (m < 60 * 12) return '${m ~/ 60} h ago';
    if (e.at.day == now.day && e.at.month == now.month) return Fmt.time(e.at);
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(e.at.year, e.at.month, e.at.day)).inDays;
    return days == 1 ? 'Yesterday' : '$days days ago';
  }
}

// ----------------------------------------------------------------------------- care

class _CareCard extends StatelessWidget {
  const _CareCard({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final tasks = h.careTasks(pet.id);
    final done = tasks.where((t) => t.done).length;
    final streak = h.streak(pet.id);
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle('Daily routine', action: 'Edit', onAction: () => Navigator.pushNamed(context, Routes.careTasks)),
        Row(children: [
          Expanded(child: Text('$done of ${tasks.length} done', style: PPText.caption.copyWith(color: done == tasks.length && tasks.isNotEmpty ? c.leaf : c.muted))),
          if (streak > 0) PPBadge.ok(context, '$streak-day streak'),
        ]),
        const SizedBox(height: 8),
        PPProgressBar(value: tasks.isEmpty ? 0 : done / tasks.length, color: c.leaf, height: 8),
        const SizedBox(height: 4),
        if (tasks.isEmpty) const PPEmpty('No daily tasks yet. Tap Edit to add some.'),
        for (var i = 0; i < tasks.length; i++)
          PPListRow(
            divider: i > 0,
            leading: PPIconBox(tasks[i].icon, background: c.leafSoft, color: c.leaf),
            title: tasks[i].label,
            titleStyle: PPText.bodyStrong.copyWith(color: tasks[i].done ? c.muted : c.ink, decoration: tasks[i].done ? TextDecoration.lineThrough : null),
            subtitle: tasks[i].time == null ? null : fmtHm(tasks[i].time),
            trailing: CareToggle(done: tasks[i].done, label: tasks[i].label, onTap: () => context.appRead.health.toggleCare(pet.id, tasks[i].id)),
          ),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------- weight

class _WeightCard extends StatelessWidget {
  const _WeightCard({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final h = app.health;
    final unit = app.account.weightUnit;
    final kg = h.latestWeight(pet.id) ?? pet.weightKg;
    final pts = weightPoints(h, pet.id, unit, days: 31);
    final badge = weightBadge(context, h, pet.id);
    final fmt = kg == null ? null : Fmt.weight(kg, unit).split(' ');
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      onTap: () => Navigator.pushNamed(context, Routes.weight),
      semanticLabel: 'Weight history',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Weight', style: PPText.label.copyWith(color: c.muted)),
              fmt == null
                  ? Text('Not weighed yet', style: PPText.bodyStrong.copyWith(color: c.ink))
                  : Text.rich(TextSpan(children: [
                      TextSpan(text: fmt[0], style: PPText.number(30, color: c.ink)),
                      TextSpan(text: ' ${fmt[1]}', style: PPText.text(17, weight: 700, color: c.muted)),
                    ])),
            ]),
          ),
          ?badge,
        ]),
        const SizedBox(height: 10),
        WeightChart(points: pts, unit: unit, target: targetInUnit(h, pet.id, unit)),
        if (pts.length >= 2)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              Text(Fmt.date(pts.first.$1), style: PPText.text(12, weight: 600, color: c.muted)),
              const Spacer(),
              Text('Today', style: PPText.text(12, weight: 600, color: c.muted)),
            ]),
          ),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------- medicines

class _MedicinesCard extends StatelessWidget {
  const _MedicinesCard({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final meds = h.medicinesFor(pet.id);
    final now = DateTime.now();
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle('Medicines', action: 'Add', onAction: () => Navigator.pushNamed(context, Routes.medicine)),
        if (meds.isEmpty) const PPEmpty('No medicines right now.'),
        for (var i = 0; i < meds.length; i++)
          Builder(builder: (context) {
            final m = meds[i];
            final due = m.dosesOn(now), given = m.givenOn(now);
            final next = m.nextDue();
            final sub = [
              m.scheduleLabel,
              if (m.supply != null) '${m.supply} left',
              if (m.end != null) 'until ${Fmt.date(m.end!)}',
            ].join(' · ');
            Widget trailing;
            if (due > 0 && given >= due) {
              trailing = PPTap(
                semanticLabel: 'Given. Tap to undo',
                onTap: () => context.appRead.health.giveDose(m, undo: true),
                child: Center(child: Text('Given', style: PPText.text(13, weight: 800, color: c.leaf))),
              );
            } else if (due > 0) {
              final evening = next != null && next.hour >= 17;
              trailing = PPPillButton(evening ? 'Tonight' : 'Give', background: c.tanSoft, color: c.tanText, onTap: () {
                context.appRead.health.giveDose(m);
                toastPP(context, '${m.name} marked as given');
              });
            } else {
              trailing = Text(next == null ? 'As needed' : Fmt.date(next), style: PPText.text(13, weight: 800, color: c.muted));
            }
            return PPListRow(
              divider: i > 0,
              onTap: () => Navigator.pushNamed(context, Routes.medicine, arguments: m.id),
              leading: PPIconBox(m.frequency == 'daily' ? PPIcons.pill : PPIcons.clock, background: c.tanSoft, color: c.tanText),
              title: m.name,
              subtitle: sub,
              trailing: trailing,
            );
          }),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------- reminders

class _RemindersCard extends StatelessWidget {
  const _RemindersCard({required this.pet});
  final Pet pet;
  static const limit = 3;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final list = context.app.health.upcoming(pet.id, limit: limit);
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle('Coming up', action: 'All', onAction: () => Navigator.pushNamed(context, Routes.reminders)),
        if (list.isEmpty) const PPEmpty('No reminders. Add check-ups, boosters and treatments.'),
        for (var i = 0; i < list.length; i++)
          PPListRow(
            divider: i > 0,
            onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: list[i].id),
            leading: PPIconBox(list[i].icon, background: c.amberSoft, color: c.amberText),
            title: list[i].title,
            subtitle: '${Fmt.dayLabel(list[i].due)}${list[i].every > 0 ? ' · ${everyLabel(list[i].every).toLowerCase()}' : ''}',
            trailing: dueBadge(context, list[i].daysLeft),
          ),
      ]),
    );
  }
}

class _LogLink extends StatelessWidget {
  const _LogLink({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final logs = context.app.health.logs(pet.id);
    final week = logs.where((l) => Fmt.daysUntil(l.date) > -7).length;
    return PPCard(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: PPListRow(
        divider: false,
        chevron: true,
        onTap: () => Navigator.pushNamed(context, Routes.healthLog),
        leading: PPIconBox(PPIcons.history, background: c.soft, color: c.ink),
        title: 'Check-in history',
        subtitle: logs.isEmpty ? 'No check-ins yet' : '$week of the last 7 days logged',
      ),
    );
  }
}

// ----------------------------------------------------------------------------- records

class _VaccinesCard extends StatelessWidget {
  const _VaccinesCard({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final list = context.app.health.vaccinesFor(pet.id);
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle('Vaccines', action: 'Add', onAction: () => Navigator.pushNamed(context, Routes.vaccine)),
        if (list.isEmpty) const PPEmpty('No vaccines recorded yet.'),
        for (var i = 0; i < list.length; i++)
          PPListRow(
            divider: i > 0,
            onTap: () => Navigator.pushNamed(context, Routes.vaccine, arguments: list[i].id),
            leading: PPIconBox(PPIcons.shot, background: c.leafSoft, color: c.leaf),
            title: list[i].name,
            subtitle: switch (list[i].status) {
              'overdue' => 'Was due ${Fmt.date(list[i].due, withYear: true)}',
              'soon' => 'Booster due ${Fmt.date(list[i].due, withYear: true)}',
              _ => 'Valid until ${Fmt.monthName(list[i].due.month)} ${list[i].due.year}',
            },
            trailing: switch (list[i].status) {
              'overdue' => PPBadge.urgent(context, 'Overdue'),
              'soon' => PPBadge.warn(context, 'Due soon'),
              _ => PPBadge.ok(context, 'Up to date'),
            },
          ),
      ]),
    );
  }
}

class _DocumentsCard extends StatelessWidget {
  const _DocumentsCard({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final list = context.app.health.documentsFor(pet.id);
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle('Documents', action: 'Add', onAction: () => Navigator.pushNamed(context, Routes.document)),
        if (list.isEmpty) const PPEmpty('Keep health papers, certificates and notes here.'),
        for (var i = 0; i < list.length; i++)
          PPListRow(
            divider: i > 0,
            chevron: true,
            onTap: () => Navigator.pushNamed(context, Routes.document, arguments: list[i].id),
            leading: DocThumb(doc: list[i]),
            title: list[i].title,
            subtitle: 'Added ${list[i].date.year == DateTime.now().year ? Fmt.date(list[i].date) : '${Fmt.monthName(list[i].date.month)} ${list[i].date.year}'}'
                '${list[i].kind == 'note' ? ' · note' : ' · ${list[i].pages} ${list[i].pages == 1 ? 'page' : 'pages'}'}',
          ),
      ]),
    );
  }
}

/// Small paper-like thumbnail: "PDF", "NOTE" or "PHOTO".
class DocThumb extends StatelessWidget {
  const DocThumb({super.key, required this.doc});
  final HealthDoc doc;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final label = switch (doc.kind) { 'photo' => 'PHOTO', 'note' => 'NOTE', _ => 'PDF' };
    return Container(
      width: 40,
      height: 48,
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.line)),
      child: Text(label, style: PPText.text(9, weight: 800, color: c.muted)),
    );
  }
}

/// "Who is logging?": the owner or one of the family helpers (Settings › Family and helpers).
class _WhoRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final a = context.app.account;
    final names = [a.firstName, ...a.helpers];
    return Row(children: [
      Text('Logging as', style: PPText.caption.copyWith(color: c.muted)),
      const SizedBox(width: 8),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final n in names)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PPChip(n, height: 32, expand: false, selected: a.logger == n, onTap: () => a.set((x) => x.loggedBy = n == a.firstName ? '' : n)),
              ),
          ]),
        ),
      ),
    ]);
  }
}
