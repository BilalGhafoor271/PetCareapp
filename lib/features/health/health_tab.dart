import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../../data/pets_store.dart';
import 'health_store.dart';
import 'widgets/check_in_sheet.dart';
import 'widgets/health_widgets.dart';

/// Health tab.
/// Today: "How is Milo today?" (one tap), Quick log, and the pet's records at a glance.
/// Records: weight, daily routine, medicines, vaccines, documents, reminders and check-ins in full.
class HealthTab extends StatefulWidget {
  const HealthTab({super.key});
  @override
  State<HealthTab> createState() => _HealthTabState();
}

class _HealthTabState extends State<HealthTab> {
  String _seg = 'today';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final pet = app.pets.active;
    final title = Text('Health', style: PPText.d1.copyWith(color: c.ink));
    if (pet == null) return PPTabPage(title: 'Health', titleWidget: title, children: const [PPCard(child: PPEmpty('Add a pet to start tracking health.'))]);
    app.health.syncPets(app.pets);
    final today = _seg == 'today';
    var i = 0;
    Widget e(Widget w) => PPEnter(index: i++, child: w);
    return PPTabPage(
      title: 'Health',
      titleWidget: SizedBox(height: 64, child: Align(alignment: Alignment.centerLeft, child: title)),
      gap: 0,
      actions: [PPIconButton(PPIcons.upload, label: 'Share health summary', onTap: () => _share(context, pet))],
      children: [
        if (app.pets.pets.length > 1) const HealthPetSwitcher(),
        const Gap(12),
        PPSegmented<String>(options: const [('today', 'Today'), ('rec', 'Records')], value: _seg, onChanged: (v) => setState(() => _seg = v)),
        const Gap(12),
        if (today) ...[
          e(_FeelCard(pet: pet)),
          HealthSection('Quick log', subtitle: 'Tap when it happens.', action: 'Edit list', onAction: () => Navigator.pushNamed(context, Routes.careTasks)),
          e(_QuickLog(pet: pet)),
          HealthSection("${pet.name}'s records"),
          e(_RecordsBento(pet: pet)),
        ] else
          ..._records(context, pet).map(e),
      ],
    );
  }

  List<Widget> _records(BuildContext context, Pet pet) => [
        _WeightCard(pet: pet),
        HealthSection('Daily routine', action: 'Edit list', onAction: () => Navigator.pushNamed(context, Routes.careTasks)),
        _RoutineGroup(pet: pet),
        HealthSection('Medicines', action: 'Add', onAction: () => Navigator.pushNamed(context, Routes.medicine)),
        _MedicinesGroup(pet: pet),
        HealthSection('Vaccines', action: 'Add', onAction: () => Navigator.pushNamed(context, Routes.vaccine)),
        _VaccinesGroup(pet: pet),
        HealthSection('Documents', action: 'Add', onAction: () => Navigator.pushNamed(context, Routes.document)),
        _DocumentsGroup(pet: pet),
        HealthSection('History'),
        _HistoryGroup(pet: pet),
      ];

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

/// "How is Milo today?" in one tap: Good / Not great / Unwell, shown as the pet's own face.
/// If something is off, tap what you notice; every tap is saved straight away.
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
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          HealthPetPic(pet: pet, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('How is ${pet.name} today?', style: PPText.h3.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text(saved == null ? 'One tap is enough.' : 'Saved${saved.by == null ? '' : ' by ${saved.by}'} · tap to change', style: PPText.xs.copyWith(color: c.muted)),
            ]),
          ),
        ]),
        if (context.app.account.helpers.isNotEmpty) ...[const SizedBox(height: 16), const _WhoRow()],
        const SizedBox(height: 16),
        Row(children: [
          for (final (k, label, sub, tint, col) in [
            ('good', 'Good', 'Eating, playing', c.mossT, c.moss),
            ('meh', 'Not great', 'A bit off', c.amberT, c.amber),
            ('sick', 'Unwell', 'Something’s wrong', c.clayT, c.clay),
          ]) ...[
            if (k != 'good') const SizedBox(width: 8),
            Expanded(child: _MoodTile(pet: pet, mood: k, label: label, sub: sub, tint: tint, color: col, on: feel == k, onTap: () => _setFeel(context, k))),
          ],
        ]),
        if (feel == 'meh' || feel == 'sick') ...[
          const SizedBox(height: 16),
          Text('What do you notice?', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in _notice) PPChip(k, expand: false, showCheck: true, selected: _isOn(d, k), onTap: () => _save(context, (x) => _toggle(x, k))),
          ]),
          const SizedBox(height: 14),
          PPButton('Check what it could be', icon: PPIcons.pulse, height: 48, kind: PPButtonKind.ai, onTap: () => _checkSymptoms(context, d)),
          if (feel == 'sick') ...[
            const SizedBox(height: 8),
            Text('If $he is struggling to breathe, collapsed or bleeding a lot, use SOS now.', style: PPText.xs.copyWith(color: c.sos)),
          ],
        ],
        const SizedBox(height: 4),
        Center(
          child: PPTap(
            onTap: () => showCheckInSheet(context, draftLog(h, pet.id, DateTime.now()), petName: pet.name),
            semanticLabel: 'Add details: water, poop, a note',
            minSize: 0,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text('Add details: water, poop, a note', style: PPText.text(13, weight: 600, color: c.ink).copyWith(decoration: TextDecoration.underline, decorationColor: c.line2)),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Mood tile (design `.mood-tile`): the pet's face on a tint circle, label and a small line;
/// when picked the tile takes the tint, gets a coloured border and a tick.
class _MoodTile extends StatelessWidget {
  const _MoodTile({required this.pet, required this.mood, required this.label, required this.sub, required this.tint, required this.color, required this.on, required this.onTap});
  final Pet pet;
  final String mood, label, sub;
  final Color tint, color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final reduced = PPMotion.reduced(context);
    final dur = reduced ? Duration.zero : const Duration(milliseconds: 220);
    return PPTap(
      onTap: onTap,
      selected: on,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: dur,
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
        decoration: BoxDecoration(color: on ? tint : c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: on ? color : c.line, width: 1.5)),
        child: Stack(clipBehavior: Clip.none, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedScale(scale: on ? 1.06 : 1, duration: dur, curve: const Cubic(.3, 1.6, .5, 1), child: MoodFace(pet: pet, mood: mood, background: on ? c.surface : tint)),
            const SizedBox(height: 8),
            Text(label, style: PPText.text(14, weight: 700, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, child: Text(sub, style: PPText.text(11, color: c.muted), maxLines: 1)),
          ]),
          Positioned(
            top: -4,
            right: 4,
            child: AnimatedOpacity(
              duration: dur,
              opacity: on ? 1 : 0,
              child: AnimatedScale(
                duration: dur,
                scale: on ? 1 : .5,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const PPIcon(PPIcons.check, size: 12, color: Colors.white),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// "Logging as": the owner or one of the family helpers (Settings › Family and helpers).
class _WhoRow extends StatelessWidget {
  const _WhoRow();
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final a = context.app.account;
    final names = [a.firstName, ...a.helpers];
    return Row(children: [
      Text('Logging as', style: PPText.xs.copyWith(color: c.muted)),
      const SizedBox(width: 10),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final n in names)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PPChip(n, expand: false, selected: a.logger == n, onTap: () => a.set((x) => x.loggedBy = n == a.firstName ? '' : n)),
              ),
          ]),
        ),
      ),
    ]);
  }
}

// ----------------------------------------------------------------------------- quick log

/// One-tap logs (Fed, Walk, Water, Poop, Pee, Treat, Play, Brush) in a 4-column grid. Logged today:
/// filled with its tint; not yet: dashed outline. Logging also ticks the matching daily-care task.
class _QuickLog extends StatelessWidget {
  const _QuickLog({required this.pet});
  final Pet pet;

  static (String, Color, Color) _look(BuildContext context, String kind) {
    final c = context.pp;
    return switch (kind) {
      'food' => (PPIcons.bowl, c.clayT, c.clay),
      'walk' => (PPIcons.route, c.mossT, c.moss),
      'water' => (PPIcons.drop, c.skyT, c.sky),
      'poop' => (PPIcons.poop, c.amberT, c.amber),
      'pee' => (PPIcons.drop, c.amberT, c.amber),
      'treat' => (PPIcons.bone, c.clayT, c.clay),
      'play' => (PPIcons.ball, c.mossT, c.moss),
      'groom' => (PPIcons.brush, c.sageT, c.sage),
      _ => (PPIcons.heart, c.clayT, c.clay),
    };
  }

  void _log(BuildContext context, String kind, String label) {
    final app = context.appRead;
    final e = app.health.logEvent(pet.id, kind, by: app.account.logger);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('$label logged for ${pet.name} · ${Fmt.time(e.at)}'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(label: 'Undo', onPressed: () => app.health.removeEvent(e.id)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final now = DateTime.now();
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 3 * 8) / 4;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (kind, label, _, _) in kQuickLogs)
          Builder(builder: (context) {
            final last = h.lastEvent(pet.id, kind);
            final done = last != null && Fmt.daysUntil(last.at) == 0 && last.at.isBefore(now.add(const Duration(minutes: 1)));
            final (icon, tint, col) = _look(context, kind);
            final body = Container(
              width: w,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: done ? tint : Colors.transparent, borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PPIcon(icon, size: 22, color: done ? col : c.muted),
                const SizedBox(height: 14),
                Text(label, style: PPText.text(14, weight: 700, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(_last(last), style: PPText.text(11.5, color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            );
            return PPTap(
              onTap: () => _log(context, kind, label),
              semanticLabel: 'Log $label',
              child: done ? body : DashedBorder(color: c.line2, child: body),
            );
          }),
      ]);
    });
  }

  static String _last(CareEvent? e) {
    if (e == null) return 'Not yet';
    final now = DateTime.now();
    final m = now.difference(e.at).inMinutes;
    if (Fmt.daysUntil(e.at) != 0) return 'Not yet';
    if (m < 1) return 'Just now';
    if (m < 60) return '$m min ago';
    return '${m ~/ 60} h ago';
  }
}

// ----------------------------------------------------------------------------- records bento (Today)

class _RecordsBento extends StatelessWidget {
  const _RecordsBento({required this.pet});
  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final h = app.health;
    final unit = app.account.weightUnit;

    // weight
    final weights = h.weights(pet.id);
    final kg = h.latestWeight(pet.id) ?? pet.weightKg;
    final status = weightStatus(h, pet.id);
    final since = DateTime.now().subtract(const Duration(days: 30));
    final base = weights.where((w) => !w.date.isAfter(since)).lastOrNull ?? weights.firstOrNull;
    String? change;
    if (base != null && kg != null && weights.length > 1) {
      final d = Fmt.fromKg(kg - base.kg, unit);
      change = d.abs() < .05 ? 'Steady since ${Fmt.date(base.date)}' : '${d > 0 ? 'Up' : 'Down'} ${d.abs().toStringAsFixed(1)} $unit since ${Fmt.date(base.date)}';
    }
    final spark = weights.reversed.take(8).toList().reversed.map((w) => Fmt.fromKg(w.kg, unit)).toList();
    final fmt = kg == null ? null : Fmt.weight(kg, unit).split(' ');

    // medicines
    final meds = h.medicinesFor(pet.id);
    String medLine() {
      if (meds.isEmpty) return 'None right now';
      final m = meds.first;
      final when = switch (m.frequency) {
        'daily' => 'daily ${fmtHm(m.times.first)}',
        'weekly' => 'weekly',
        'monthly' => 'monthly',
        _ => 'if needed',
      };
      return '${m.name} · $when';
    }

    // vaccines
    final vax = h.vaccinesFor(pet.id);
    String vaxLine() {
      if (vax.isEmpty) return 'None saved yet';
      final v = vax.first;
      final d = v.daysLeft;
      if (d < 0) return '${v.name} overdue';
      if (d <= 60) return '${v.name} due ${d == 0 ? 'today' : d == 1 ? 'tomorrow' : 'in $d days'}';
      return 'All up to date';
    }

    // documents
    final docs = h.documentsFor(pet.id);
    final docLine = docs.isEmpty ? 'None saved yet' : '${docs.length} saved · last ${Fmt.date(docs.first.date)}';

    // reminders
    final rem = h.remindersFor(pet.id);
    final overdue = rem.where((r) => r.overdue).length;
    final coming = rem.length - overdue;

    void open(String route, [Object? arg]) => Navigator.pushNamed(context, route, arguments: arg);
    Widget tile(String icon, Color color, String title, Widget sub, VoidCallback onTap) => PPCard(
          onTap: onTap,
          semanticLabel: title,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PPIconBox(icon, background: Colors.transparent, color: color),
            const SizedBox(height: 12),
            Text(title, style: PPText.h4.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            DefaultTextStyle(style: PPText.xs.copyWith(color: c.muted), maxLines: 2, overflow: TextOverflow.ellipsis, child: sub),
          ]),
        );

    return Column(children: [
      PPCard(
        onTap: () => Navigator.pushNamed(context, Routes.weight),
        semanticLabel: 'Weight',
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                switch (status) { 'ok' => 'Weight · in healthy range', 'above' => 'Weight · above target', 'below' => 'Weight · below target', _ => 'Weight' },
                style: PPText.xs.copyWith(color: c.muted),
              ),
              const SizedBox(height: 4),
              fmt == null
                  ? Text('Not weighed yet', style: PPText.h4.copyWith(color: c.ink))
                  : Text.rich(TextSpan(children: [
                      TextSpan(text: fmt[0], style: PPText.number(34, color: c.ink)),
                      TextSpan(text: ' ${fmt[1]}', style: PPText.number(16, color: c.muted)),
                    ])),
              if (change != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(change, style: PPText.xs.copyWith(color: c.muted))),
            ]),
          ),
          Sparkline(values: spark, color: c.moss),
        ]),
      ),
      const SizedBox(height: 10),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: tile(PPIcons.pill, c.clay, 'Medicines', Text(medLine()), () => open(Routes.medicine, meds.firstOrNull?.id))),
          const SizedBox(width: 10),
          Expanded(child: tile(PPIcons.syringe, c.sky, 'Vaccines', Text(vaxLine()), () => open(Routes.vaccine, vax.firstOrNull?.id))),
        ]),
      ),
      const SizedBox(height: 10),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: tile(PPIcons.doc, c.ink, 'Documents', Text(docLine), () => open(Routes.document, docs.firstOrNull?.id))),
          const SizedBox(width: 10),
          Expanded(
            child: tile(
              PPIcons.bell,
              c.amber,
              'Reminders',
              Text.rich(TextSpan(children: [
                if (overdue > 0) TextSpan(text: '$overdue overdue', style: TextStyle(color: c.amber, fontWeight: FontWeight.w700)),
                if (overdue > 0) const TextSpan(text: ' · '),
                TextSpan(text: coming == 0 && overdue == 0 ? 'Nothing coming up' : '$coming coming'),
              ])),
              () => open(Routes.reminders),
            ),
          ),
        ]),
      ),
    ]);
  }
}

// ----------------------------------------------------------------------------- Records view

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
    final fmt = kg == null ? null : Fmt.weight(kg, unit).split(' ');
    return PPCard(
      onTap: () => Navigator.pushNamed(context, Routes.weight),
      semanticLabel: 'Weight history',
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Weight', style: PPText.xs.copyWith(color: c.muted)),
              const SizedBox(height: 4),
              fmt == null
                  ? Text('Not weighed yet', style: PPText.h4.copyWith(color: c.ink))
                  : Text.rich(TextSpan(children: [
                      TextSpan(text: fmt[0], style: PPText.number(34, color: c.ink)),
                      TextSpan(text: ' ${fmt[1]}', style: PPText.number(16, color: c.muted)),
                    ])),
            ]),
          ),
          ?weightBadge(context, h, pet.id),
        ]),
        const SizedBox(height: 12),
        WeightChart(points: weightPoints(h, pet.id, unit, days: 90), unit: unit, target: targetInUnit(h, pet.id, unit), height: 130),
      ]),
    );
  }
}

class _RoutineGroup extends StatelessWidget {
  const _RoutineGroup({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final tasks = context.app.health.careTasks(pet.id);
    if (tasks.isEmpty) return const PPCard(child: PPEmpty('No daily tasks yet. Tap Edit list to add some.'));
    return PPGroup(children: [
      for (final t in tasks)
        HealthRow(
          icon: t.icon,
          iconColor: t.done ? c.moss : c.ink,
          title: t.label,
          titleStyle: PPText.text(15, weight: 600, color: t.done ? c.muted : c.ink).copyWith(decoration: t.done ? TextDecoration.lineThrough : null, decorationColor: c.muted),
          subtitle: t.time == null ? 'Any time' : fmtHm(t.time),
          trailing: _Tick(done: t.done, label: t.label, onTap: () => context.appRead.health.toggleCare(pet.id, t.id)),
        ),
    ]);
  }
}

/// Round tick for a care task (moss when done).
class _Tick extends StatelessWidget {
  const _Tick({required this.done, required this.onTap, required this.label});
  final bool done;
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      selected: done,
      semanticLabel: '${done ? 'Mark not done' : 'Mark done'}: $label',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: done ? c.moss : Colors.transparent, shape: BoxShape.circle, border: done ? null : Border.all(color: c.line2, width: 1.5)),
            child: done ? const Center(child: PPIcon(PPIcons.check, size: 16, color: Colors.white)) : null,
          ),
        ),
      ),
    );
  }
}

class _MedicinesGroup extends StatelessWidget {
  const _MedicinesGroup({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final meds = context.app.health.medicinesFor(pet.id);
    if (meds.isEmpty) return const PPCard(child: PPEmpty('No medicines right now.'));
    final now = DateTime.now();
    return PPGroup(children: [
      for (final m in meds)
        Builder(builder: (context) {
          final due = m.dosesOn(now), given = m.givenOn(now);
          final next = m.nextDue();
          Widget trailing;
          if (due > 0 && given >= due) {
            trailing = PPTap(
              semanticLabel: 'Given. Tap to undo',
              onTap: () => context.appRead.health.giveDose(m, undo: true),
              child: PPBadge('Given', icon: PPIcons.check, background: c.mossT, color: c.moss),
            );
          } else if (due > 0) {
            trailing = PPPillButton(next != null && next.hour >= 17 ? 'Tonight' : 'Give', icon: PPIcons.check, height: 32, background: c.surface, onTap: () {
              context.appRead.health.giveDose(m);
              toastPP(context, '${m.name} marked as given');
            });
          } else {
            trailing = Text(next == null ? 'As needed' : Fmt.date(next), style: PPText.text(13, color: c.muted));
          }
          return HealthRow(
            icon: PPIcons.pill,
            iconColor: c.clay,
            onTap: () => Navigator.pushNamed(context, Routes.medicine, arguments: m.id),
            title: m.name,
            subtitle: [m.scheduleLabel, if (m.supply != null) '${m.supply} left', if (m.end != null) 'until ${Fmt.date(m.end!)}'].join(' · '),
            trailing: trailing,
          );
        }),
    ]);
  }
}

class _VaccinesGroup extends StatelessWidget {
  const _VaccinesGroup({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final list = context.app.health.vaccinesFor(pet.id);
    if (list.isEmpty) return const PPCard(child: PPEmpty('No vaccines recorded yet.'));
    return PPGroup(children: [
      for (final v in list)
        HealthRow(
          icon: PPIcons.syringe,
          iconColor: c.sky,
          onTap: () => Navigator.pushNamed(context, Routes.vaccine, arguments: v.id),
          title: v.name,
          subtitle: switch (v.status) {
            'overdue' => 'Was due ${Fmt.date(v.due, withYear: true)}',
            'soon' => 'Due ${Fmt.date(v.due, withYear: true)}',
            _ => 'Valid until ${Fmt.monthName(v.due.month)} ${v.due.year}',
          },
          trailing: switch (v.status) {
            'overdue' => PPBadge.urgent(context, 'Overdue'),
            'soon' => PPBadge.warn(context, dueLabel(v.daysLeft)),
            _ => PPBadge.ok(context, 'Up to date'),
          },
        ),
    ]);
  }
}

class _DocumentsGroup extends StatelessWidget {
  const _DocumentsGroup({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final list = context.app.health.documentsFor(pet.id);
    if (list.isEmpty) return const PPCard(child: PPEmpty('Keep health papers, certificates and notes here.'));
    return PPGroup(children: [
      for (final d in list)
        HealthRow(
          icon: d.kind == 'photo' ? PPIcons.image : PPIcons.doc,
          iconColor: c.ink,
          chevron: true,
          onTap: () => Navigator.pushNamed(context, Routes.document, arguments: d.id),
          title: d.title,
          subtitle: '${d.date.year == DateTime.now().year ? Fmt.date(d.date) : Fmt.date(d.date, withYear: true)}'
              '${d.kind == 'note' ? ' · note' : d.kind == 'photo' ? ' · photo' : ' · ${d.pages} ${d.pages == 1 ? 'page' : 'pages'}'}',
        ),
    ]);
  }
}

class _HistoryGroup extends StatelessWidget {
  const _HistoryGroup({required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final logs = h.logs(pet.id);
    final week = logs.where((l) => Fmt.daysUntil(l.date) > -7).length;
    final rem = h.remindersFor(pet.id);
    final overdue = rem.where((r) => r.overdue).length;
    return PPGroup(children: [
      HealthRow(
        icon: PPIcons.history,
        iconColor: c.ink,
        chevron: true,
        onTap: () => Navigator.pushNamed(context, Routes.healthLog),
        title: 'Check-ins',
        subtitle: logs.isEmpty ? 'No check-ins yet' : '$week of the last 7 days logged',
      ),
      HealthRow(
        icon: PPIcons.bell,
        iconColor: c.amber,
        chevron: true,
        onTap: () => Navigator.pushNamed(context, Routes.reminders),
        title: 'Reminders',
        subtitle: [if (overdue > 0) '$overdue overdue', '${rem.length - overdue} coming'].join(' · '),
      ),
    ]);
  }
}
