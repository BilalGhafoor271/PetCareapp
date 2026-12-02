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

/// Health tab: Today (check-in, care, weight, wellness, medicines, reminders) and Records (vaccines, documents).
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
        if (today) ...[
          e(_CheckInCard(key: ValueKey('ci_${pet.id}'), pet: pet)),
          e(_CareCard(pet: pet)),
          e(_WeightCard(pet: pet)),
          e(_WellnessCard(pet: pet)),
          e(_MedicinesCard(pet: pet)),
          e(_RemindersCard(pet: pet)),
          e(_LogLink(pet: pet)),
        ] else ...[
          e(_VaccinesCard(pet: pet)),
          e(_DocumentsCard(pet: pet)),
          e(_RemindersCard(pet: pet, limit: 5)),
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

// ----------------------------------------------------------------------------- check-in

class _CheckInCard extends StatefulWidget {
  const _CheckInCard({super.key, required this.pet});
  final Pet pet;
  @override
  State<_CheckInCard> createState() => _CheckInCardState();
}

class _CheckInCardState extends State<_CheckInCard> {
  DailyLog? _draft;

  DailyLog _d(HealthStore h) => _draft ??= draftLog(h, widget.pet.id, DateTime.now());

  void _save(BuildContext context) {
    final app = context.appRead;
    final d = _d(app.health)..by = app.account.firstName;
    app.health.saveLog(d);
    setState(() => _draft = d.copy());
    toastPP(context, 'Check-in saved');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final saved = h.todayLog(widget.pet.id);
    final d = _d(h);
    final flags = saved?.flags ?? const <String>[];
    final serious = flags.where((f) => RegExp(r'Not eating|Diarrhea|Vomited|Low energy').hasMatch(f)).length;
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PetAvatar(spec: widget.pet.avatar, size: 48, background: '#EEF2E6', mood: 'calm', animate: false, label: widget.pet.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('How is ${widget.pet.name} today?', style: PPText.section.copyWith(color: c.ink)),
              Text(saved == null ? 'Takes 20 seconds. Tap what fits.' : 'Saved${saved.by == null ? '' : ' by ${saved.by}'} · tap to change', style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
          if (saved != null) PPIcon(PPIcons.check, size: 20, color: c.leaf),
        ]),
        const SizedBox(height: 16),
        CheckInRow(label: 'Appetite', options: HealthContent.appetite, selected: d.appetite, onPick: (i) => setState(() => d.appetite = d.appetite == i ? null : i)),
        CheckInRow(label: 'Energy', options: HealthContent.energy, selected: d.energy, onPick: (i) => setState(() => d.energy = d.energy == i ? null : i)),
        MoodPicker(selected: d.mood, onPick: (k) => setState(() => d.mood = d.mood == k ? null : k)),
        if (flags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.amberSoft, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Worth watching: ${flags.join(' · ')}', style: PPText.text(14, weight: 700, color: c.amberText)),
                if (serious >= 2) ...[
                  const SizedBox(height: 8),
                  PPPillButton('Run a symptom check', icon: PPIcons.sparks, background: c.skySoft, color: c.skyText, onTap: () => openSymptomCheck(context, saved!)),
                ],
              ]),
            ),
          ),
        Row(children: [
          Expanded(
            child: PPTap(
              semanticLabel: 'More details',
              onTap: () async {
                final ok = await showCheckInSheet(context, d, petName: widget.pet.name);
                if (mounted) setState(() => _draft = ok ? null : _draft);
              },
              child: Container(
                height: 48,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c.isDark ? c.line : const Color(0xFFC3CDB7), width: 1.5)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PPIcon(PPIcons.edit, size: 18, color: c.ink2),
                  const SizedBox(width: 8),
                  Flexible(child: Text('More details', style: PPText.text(15, weight: 700, color: c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: PPButton(saved == null ? 'Save check-in' : 'Update', height: 48, radius: 14, fontSize: 16, onTap: () => _save(context))),
        ]),
      ]),
    );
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
        CardTitle("Today's care", action: 'Edit', onAction: () => Navigator.pushNamed(context, Routes.careTasks)),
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

// ----------------------------------------------------------------------------- wellness

class _WellnessCard extends StatelessWidget {
  const _WellnessCard({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final parts = h.wellnessParts(pet.id);
    final score = h.wellness(pet.id);
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Wellness score', style: PPText.section.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text(score >= 75 ? 'Doing well this week.' : score >= 55 ? 'A few things to watch.' : 'Keep a close eye this week.', style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
          WellnessRing(score: score, size: 72),
        ]),
        const SizedBox(height: 12),
        for (final e in parts.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              SizedBox(width: 76, child: Text(e.key, style: PPText.text(14, weight: 700, color: c.ink))),
              Expanded(child: PPProgressBar(value: e.value / 100, color: c.leaf, height: 8)),
              SizedBox(width: 36, child: Text('${e.value}', textAlign: TextAlign.right, style: PPText.text(14, weight: 800, color: c.ink))),
            ]),
          ),
        Text('Built from your check-ins, weight and care tasks. Not a medical score.', style: PPText.caption.copyWith(color: c.muted)),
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
  const _RemindersCard({required this.pet, this.limit = 3});
  final Pet pet;
  final int limit;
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
