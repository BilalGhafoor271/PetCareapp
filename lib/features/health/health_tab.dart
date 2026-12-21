import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../../data/pets_store.dart';
import 'health_store.dart';
import 'widgets/check_in_sheet.dart';
import 'widgets/health_tab_parts.dart';
import 'widgets/health_widgets.dart';
import '../../core/icons/line_icons.dart';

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
    final title = Text('Health', style: PPText.display(32, height: 35.2, weight: 600, spacing: -.64, color: c.ink));
    if (pet == null) return PPTabPage(title: 'Health', titleWidget: title, children: const [HCard(child: PPEmpty('Add a pet to start tracking health'))]);
    app.health.syncPets(app.pets);
    final today = _seg == 'today';
    var i = 0;
    Widget e(Widget w) => PPEnter(index: i++, child: w);
    return PPTabPage(
      title: 'Health',
      titleWidget: SizedBox(height: 52, child: Align(alignment: Alignment.centerLeft, child: title)),
      gap: 0,
      actions: [PPIconButton(PPLineIcons.upload, label: 'Share health summary', square: true, onTap: () => _share(context, pet))],
      children: [
        if (app.pets.pets.length > 1) ...[const SizedBox(height: 4), const HPetChips()],
        const SizedBox(height: 16),
        HSegmented<String>(options: const [('today', 'Today'), ('rec', 'Records')], value: _seg, onChanged: (v) => setState(() => _seg = v)),
        const SizedBox(height: 20),
        if (today) ...[
          e(_FeelCard(pet: pet)),
          HSec('Quick log', action: pet.isShared ? null : 'Edit list', onAction: () => Navigator.pushNamed(context, Routes.careTasks)),
          e(_QuickLog(pet: pet)),
          HSec("${pet.name}'s records"),
          e(_RecordsList(pet: pet)),
        ] else
          ..._records(context, pet).map(e),
      ],
    );
  }

  List<Widget> _records(BuildContext context, Pet pet) => [
        _WeightCard(pet: pet),
        HSec('Daily routine', action: pet.isShared ? null : 'Edit list', onAction: () => Navigator.pushNamed(context, Routes.careTasks)),
        _RoutineGroup(pet: pet),
        HSec('Medicines', action: pet.isShared ? null : 'Add', onAction: () => Navigator.pushNamed(context, Routes.medicine)),
        _MedicinesGroup(pet: pet),
        HSec('Vaccines', action: pet.isShared ? null : 'Add', onAction: () => Navigator.pushNamed(context, Routes.vaccine)),
        _VaccinesGroup(pet: pet),
        HSec('Documents', action: pet.isShared ? null : 'Add', onAction: () => Navigator.pushNamed(context, Routes.document)),
        _DocumentsGroup(pet: pet),
        const HSec('History'),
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
    if (f == 'good') toastPP(context, 'Saved for today');
  }

  void _checkSymptoms(BuildContext context, DailyLog d) {
    const map = {'Not eating': 'Not eating', 'Vomited': 'Vomiting', 'Diarrhea': 'Diarrhea', 'Low energy': 'Lethargic / weak', 'Drinking more': 'Drinking a lot more', 'Itching': 'Itching / scratching', 'Limping': 'Limping', 'Coughing': 'Coughing', 'Sneezing': 'Sneezing'};
    final chips = [for (final k in _notice) if (_isOn(d, k) && map[k] != null) map[k]!];
    final name = context.appRead.pets.active?.name ?? 'My pet';
    Navigator.pushNamed(context, Routes.chat, arguments: chips.isEmpty ? null : "Today's check-in for $name: ${chips.join(', ').toLowerCase()}. What should I do?");
  }

  /// "Logging as": the owner or one of the family helpers (Settings › Family and helpers).
  void _pickLogger(BuildContext context) {
    final a = context.appRead.account;
    final names = [a.firstName, ...a.helpers];
    showPPSheet<void>(
      context,
      title: 'Who is logging',
      builder: (ctx) {
        final c = ctx.pp;
        return HGroup(children: [
          for (final n in names)
            PPTap(
              onTap: () {
                a.set((x) => x.loggedBy = n == a.firstName ? '' : n);
                Navigator.pop(ctx);
              },
              selected: a.logger == n,
              semanticLabel: n,
              child: SizedBox(
                height: 54,
                child: Row(children: [
                  Expanded(child: Text(n == a.firstName ? '$n (you)' : n, style: PPText.text(15.5, weight: 500, color: c.ink))),
                  if (a.logger == n) PPIcon(PPLineIcons.check, size: 18, color: c.moss),
                ]),
              ),
            ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final h = app.health;
    final saved = h.todayLog(pet.id);
    final feel = saved?.feel ?? (saved == null ? null : (saved.flags.isEmpty ? 'good' : 'meh'));
    final d = saved ?? draftLog(h, pet.id, DateTime.now());
    final he = pet.sex == 'f' ? 'she' : 'he';
    final canPick = app.account.helpers.isNotEmpty;
    final lead = saved == null ? 'One tap is enough' : 'Saved${saved.by == null ? '' : ' by ${saved.by}'} · tap to change';
    final titleStyle = PPText.display(20, height: 25, weight: 600, spacing: -.2, color: c.ink);
    final caption = Text.rich(
      TextSpan(children: [
        TextSpan(text: lead),
        if (canPick) ...[
          const TextSpan(text: ' · logging as '),
          TextSpan(text: app.account.logger, style: TextStyle(color: c.ink2, decoration: TextDecoration.underline, decorationColor: c.line2)),
        ],
      ]),
      style: PPText.text(14, weight: 400, color: c.muted),
    );
    return HCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(
          TextSpan(style: titleStyle, children: [
            const TextSpan(text: 'How is '),
            WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: YolkUnderline(text: pet.name, style: titleStyle)),
            const TextSpan(text: ' today?'),
          ]),
          semanticsLabel: 'How is ${pet.name} today?',
        ),
        const SizedBox(height: 2),
        canPick ? PPTap(onTap: () => _pickLogger(context), semanticLabel: 'Change who is logging', minSize: 0, haptic: false, child: caption) : caption,
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (k, label, sub) in [('good', 'Good', 'Eating, playing'), ('meh', 'Not great', 'A bit off'), ('sick', 'Unwell', 'Something’s wrong')]) ...[
              if (k != 'good') const SizedBox(width: 8),
              Expanded(child: _MoodTile(pet: pet, mood: k, label: label, sub: sub, on: feel == k, onTap: () => _setFeel(context, k))),
            ],
          ]),
        ),
        if (feel == 'meh' || feel == 'sick') ...[
          const SizedBox(height: 18),
          Text('What do you notice?', style: PPText.text(14.5, weight: 600, color: c.ink)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in _notice) HChip(k, selected: _isOn(d, k), onTap: () => _save(context, (x) => _toggle(x, k))),
          ]),
          const SizedBox(height: 14),
          HButton('Check what it could be', icon: PPLineIcons.pulse, onTap: () => _checkSymptoms(context, d)),
          if (feel == 'sick') ...[
            const SizedBox(height: 10),
            Text('If $he is struggling to breathe, collapsed or bleeding a lot, use SOS now', style: PPText.text(13, weight: 500, color: c.sos)),
          ],
        ],
      ]),
    );
  }
}

/// Mood tile (mock `.mood`): radius 12, hairline; the pet's face, label and a small line.
/// Picked = 2 px ink border, nothing else.
class _MoodTile extends StatelessWidget {
  const _MoodTile({required this.pet, required this.mood, required this.label, required this.sub, required this.on, required this.onTap});
  final Pet pet;
  final String mood, label, sub;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final dur = PPMotion.reduced(context) ? Duration.zero : const Duration(milliseconds: 150);
    return PPTap(
      onTap: onTap,
      selected: on,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: dur,
        padding: EdgeInsets.symmetric(horizontal: on ? 3 : 4, vertical: on ? 9 : 10),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(HR.inner), border: Border.all(color: on ? c.ink : c.line2, width: on ? 2 : 1)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          MoodFace(pet: pet, mood: mood, background: c.soft, size: 60, bare: true),
          const SizedBox(height: 6),
          Text(label, style: PPText.text(14.5, weight: 500, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(sub, textAlign: TextAlign.center, style: PPText.text(12.5, weight: 400, height: 16, color: c.muted), maxLines: 2),
        ]),
      ),
    );
  }
}

// ----------------------------------------------------------------------------- quick log

/// One-tap logs (Fed, Walk, Water, Poop, Pee, Treat, Play, Brush) in a 4×2 grid of quiet tiles.
/// Logged today: card surface with a small green dot; not yet: dashed edge, transparent.
/// Tap a "not yet" tile to log it; tap a logged tile to take back today's latest log of that kind.
/// Logging also ticks the matching daily-care task (and taking it back unticks it).
class _QuickLog extends StatelessWidget {
  const _QuickLog({required this.pet});
  final Pet pet;

  static String _icon(String kind) => switch (kind) {
        'food' => PPLineIcons.bowl,
        'walk' => PPLineIcons.route,
        'water' => PPLineIcons.drop,
        'poop' => PPLineIcons.poop,
        'pee' => PPLineIcons.drop,
        'treat' => PPLineIcons.bone,
        'play' => PPLineIcons.ball,
        'groom' => PPLineIcons.brush,
        _ => PPLineIcons.heart,
      };

  /// Today's logs of [kind] (newest first), leaving out anything set in the future.
  static List<CareEvent> _today(HealthStore h, String petId, String kind) {
    final soon = DateTime.now().add(const Duration(minutes: 1));
    return h.eventsOn(petId, DateTime.now()).where((e) => e.kind == kind && e.at.isBefore(soon)).toList();
  }

  void _snack(BuildContext context, String text, VoidCallback undo) {
    snackPP(context, text, action: 'Undo', onAction: undo, aboveTabs: true);
  }

  void _tap(BuildContext context, String kind, String label) {
    final app = context.appRead;
    final h = app.health;
    HapticFeedback.lightImpact();
    final today = _today(h, pet.id, kind);
    if (today.isNotEmpty) {
      // deselect: take back today's most recent log of this kind
      final e = today.first;
      h.removeEvent(e.id);
      _snack(context, '$label removed', () => h.logEvent(pet.id, kind, by: e.by, at: e.at));
      return;
    }
    final e = h.logEvent(pet.id, kind, by: app.account.logger);
    _snack(context, '$label logged for ${pet.name} · ${Fmt.time(e.at)}', () => h.removeEvent(e.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final h = context.app.health;
    final dur = PPMotion.reduced(context) ? Duration.zero : const Duration(milliseconds: 150);
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 3 * 8) / 4;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (kind, label, _, _) in kQuickLogs)
          Builder(builder: (context) {
            final today = _today(h, pet.id, kind);
            final done = today.isNotEmpty;
            final body = AnimatedContainer(
              duration: dur,
              width: w,
              height: 80,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: done ? c.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(HR.inner),
                border: done ? Border.all(color: c.line) : null,
              ),
              child: Stack(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  PPIcon(_icon(kind), size: 20, color: c.muted),
                  const SizedBox(height: 6),
                  Text(label, style: PPText.text(14, weight: 600, height: 18, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(done ? _ago(today.first.at) : 'Not yet', style: PPText.text(12, weight: 400, height: 16, color: c.muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()]), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
                Positioned(
                  top: 10,
                  right: 0,
                  child: AnimatedOpacity(
                    duration: dur,
                    opacity: done ? 1 : 0,
                    child: Container(width: 7, height: 7, decoration: BoxDecoration(color: c.moss, shape: BoxShape.circle)),
                  ),
                ),
              ]),
            );
            return PPTap(
              onTap: () => _tap(context, kind, label),
              haptic: false,
              selected: done,
              semanticLabel: done ? '$label, logged ${_ago(today.first.at)}. Tap to remove' : 'Log $label',
              child: done ? body : DashedBorder(color: c.line2, radius: HR.inner, width: 1, child: body),
            );
          }),
      ]);
    });
  }

  static String _ago(DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return 'Just now';
    if (m < 60) return '$m min ago';
    return '${m ~/ 60} h ago';
  }
}

// ----------------------------------------------------------------------------- records at a glance (Today)

class _RecordsList extends StatelessWidget {
  const _RecordsList({required this.pet});
  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final h = app.health;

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
      final more = meds.length > 1 ? ' · +${meds.length - 1} more' : '';
      return '${m.name} · $when$more';
    }

    // vaccines
    final vax = h.vaccinesFor(pet.id);
    final vaxLate = vax.where((v) => v.daysLeft < 0).length;
    String vaxLine() {
      if (vax.isEmpty) return 'None saved yet';
      final v = vax.first;
      final d = v.daysLeft;
      if (d < 0) return '${v.name} was due ${Fmt.date(v.due)}';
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
    return Column(children: [
      _WeightCard(pet: pet, compact: true),
      const SizedBox(height: 12),
      HGroup(children: [
        HRow(icon: PPLineIcons.pill, title: 'Medicines', subtitle: medLine(), onTap: () => open(Routes.medicine, meds.firstOrNull?.id)),
        HRow(
          icon: PPLineIcons.syringe,
          title: 'Vaccines',
          subtitle: vaxLine(),
          end: vaxLate > 0 ? '$vaxLate overdue' : null,
          endColor: vaxLate > 0 ? c.clay : null,
          onTap: () => open(Routes.vaccine, vax.firstOrNull?.id),
        ),
        HRow(icon: PPLineIcons.doc, title: 'Documents', subtitle: docLine, onTap: () => open(Routes.document, docs.firstOrNull?.id)),
        HRow(
          icon: PPLineIcons.bell,
          title: 'Reminders',
          subtitle: coming == 0 ? 'Nothing coming up' : '$coming coming',
          end: overdue > 0 ? '$overdue overdue' : null,
          endColor: overdue > 0 ? c.clay : null,
          onTap: () => open(Routes.reminders),
        ),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------- Records view

/// Weight card: label, number with its unit, a change tag from the real weigh-ins and the weight line.
/// [compact] (Today) shows the last ~3 months; the Records view shows 6 months and the healthy range.
class _WeightCard extends StatelessWidget {
  const _WeightCard({required this.pet, this.compact = false});
  final Pet pet;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final h = app.health;
    final unit = app.account.weightUnit;
    final weights = h.weights(pet.id);
    final kg = h.latestWeight(pet.id) ?? pet.weightKg;
    final status = weightStatus(h, pet.id);
    final fmt = kg == null ? null : Fmt.weight(kg, unit).split(' ');

    // change since about a month ago
    final since = DateTime.now().subtract(const Duration(days: 30));
    final base = weights.where((w) => !w.date.isAfter(since)).lastOrNull ?? weights.firstOrNull;
    String? change;
    if (base != null && kg != null && weights.length > 1) {
      final d = Fmt.fromKg(kg - base.kg, unit);
      change = d.abs() < .05 ? 'Steady since ${Fmt.date(base.date)}' : '${d > 0 ? '+' : '−'}${d.abs().toStringAsFixed(1)} $unit since ${Fmt.date(base.date)}';
    }

    var pts = weightPoints(h, pet.id, unit, days: compact ? 100 : 190);
    if (pts.length < 2) pts = weightPoints(h, pet.id, unit);
    final target = targetInUnit(h, pet.id, unit);
    String n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

    return HCard(
      onTap: () => Navigator.pushNamed(context, Routes.weight),
      semanticLabel: compact ? 'Weight' : 'Weight history',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          switch (status) { 'ok' => 'Weight · in healthy range', 'above' => 'Weight · above target', 'below' => 'Weight · below target', _ => 'Weight' },
          style: PPText.text(14, weight: 400, color: c.muted),
        ),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: fmt == null
                ? Text('Not weighed yet', style: PPText.text(16, weight: 600, color: c.ink))
                : Text.rich(TextSpan(children: [
                    TextSpan(text: fmt[0], style: PPText.number(34, color: c.ink)),
                    TextSpan(text: ' ${fmt[1]}', style: PPText.text(15, weight: 500, color: c.ink2)),
                  ])),
          ),
          if (change != null) ...[const SizedBox(width: 8), HTag(change, tone: status == 'ok' ? 'good' : null)],
        ]),
        const SizedBox(height: 12),
        WeightTrend(points: pts, unit: unit, target: target, height: compact ? 90 : 120),
        if (!compact && target != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: c.mossT, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            Text('Healthy range ${n(target.$1)}–${n(target.$2)} $unit', style: PPText.text(12.5, weight: 400, color: c.muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ],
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
    if (tasks.isEmpty) return const HCard(child: PPEmpty('No daily tasks yet. Tap Edit list to add some'));
    return HGroup(children: [
      for (final t in tasks)
        HealthRow(
          icon: t.icon,
          iconColor: t.done ? c.moss : c.muted,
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
            child: done ? Center(child: PPIcon(PPLineIcons.check, size: 16, color: c.surface)) : null,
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
    if (meds.isEmpty) return const HCard(child: PPEmpty('No medicines right now'));
    final now = DateTime.now();
    return HGroup(children: [
      for (final m in meds)
        Builder(builder: (context) {
          final due = m.dosesOn(now), given = m.givenOn(now);
          final next = m.nextDue();
          Widget trailing;
          if (due > 0 && given >= due) {
            trailing = PPTap(
              semanticLabel: 'Given. Tap to undo',
              onTap: () => context.appRead.health.giveDose(m, undo: true),
              child: const Align(widthFactor: 1, heightFactor: 1, child: HTag('Given', tone: 'good')),
            );
          } else if (due > 0) {
            trailing = HSmallButton(next != null && next.hour >= 17 ? 'Tonight' : 'Give', icon: PPLineIcons.check, onTap: () {
              context.appRead.health.giveDose(m);
              toastPP(context, '${m.name} marked as given');
            });
          } else {
            trailing = Text(next == null ? 'As needed' : Fmt.date(next), style: PPText.text(13, color: c.muted));
          }
          return HealthRow(
            icon: PPLineIcons.pill,
            iconColor: c.muted,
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
    if (list.isEmpty) return const HCard(child: PPEmpty('No vaccines recorded yet'));
    return HGroup(children: [
      for (final v in list)
        HealthRow(
          icon: PPLineIcons.syringe,
          iconColor: c.muted,
          onTap: () => Navigator.pushNamed(context, Routes.vaccine, arguments: v.id),
          title: v.name,
          subtitle: switch (v.status) {
            'overdue' => 'Was due ${Fmt.date(v.due, withYear: true)}',
            'soon' => 'Due ${Fmt.date(v.due, withYear: true)}',
            _ => 'Valid until ${Fmt.monthName(v.due.month)} ${v.due.year}',
          },
          trailing: switch (v.status) {
            'overdue' => const HTag('Overdue', tone: 'late'),
            'soon' => HTag(dueLabel(v.daysLeft), tone: 'watch'),
            _ => const HTag('Up to date', tone: 'good'),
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
    if (list.isEmpty) return const HCard(child: PPEmpty('Keep health papers, certificates and notes here'));
    return HGroup(children: [
      for (final d in list)
        HealthRow(
          icon: d.kind == 'photo' ? PPLineIcons.image : PPLineIcons.doc,
          iconColor: c.muted,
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
    return HGroup(children: [
      HealthRow(
        icon: PPLineIcons.history,
        iconColor: c.muted,
        chevron: true,
        onTap: () => Navigator.pushNamed(context, Routes.healthLog),
        title: 'Check-ins',
        subtitle: logs.isEmpty ? 'No check-ins yet' : '$week of the last 7 days logged',
      ),
      HealthRow(
        icon: PPLineIcons.bell,
        iconColor: c.muted,
        chevron: true,
        onTap: () => Navigator.pushNamed(context, Routes.reminders),
        title: 'Reminders',
        subtitle: rem.length - overdue == 0 ? 'Nothing coming up' : '${rem.length - overdue} coming',
        trailing: overdue > 0 ? Text('$overdue overdue', style: PPText.text(14, weight: 600, color: c.clay)) : null,
      ),
    ]);
  }
}
