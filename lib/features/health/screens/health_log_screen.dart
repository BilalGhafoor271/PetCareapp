import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../health_store.dart';
import '../widgets/check_in_sheet.dart';
import '../widgets/health_widgets.dart';

/// History of daily check-ins. Tap a day to change it; add a missed day.
class HealthLogScreen extends StatelessWidget {
  const HealthLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    if (pet == null) return const PPSubPage(title: 'Check-ins', children: [PPEmpty('Add a pet first.')]);
    final h = context.app.health;
    final logs = h.logs(pet.id);
    final today = DateTime.now();
    final strip = [for (var i = 13; i >= 0; i--) DateTime(today.year, today.month, today.day).subtract(Duration(days: i))];

    Future<void> open(DateTime day) => showCheckInSheet(context, draftLog(context.appRead.health, pet.id, day), petName: pet.name);

    final range = '${Fmt.date(strip.first)} – ${Fmt.date(strip.last)}';
    String axis(int i) {
      final d = strip[i];
      if (i == 13) return 'Today';
      if (i > 0 && d.month != strip[0].month && (d.day <= 4 || i == 8)) return Fmt.date(d);
      return '${d.day}';
    }

    return PPSubPage(
      title: 'Check-ins',
      subtitle: 'For ${pet.name}',
      gap: 0,
      bottom: PPButton('Log a missed day', icon: PPIcons.plus, onTap: () async {
        final d = await pickDate(context, today.subtract(const Duration(days: 1)), first: today.subtract(const Duration(days: 60)), last: today);
        if (d != null && context.mounted) await open(d);
      }),
      children: [
        if (context.app.pets.pets.length > 1) ...[const HealthPetSwitcher(), const Gap(6)],
        const Gap(10),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Last 2 weeks', style: PPText.h3.copyWith(color: c.ink))),
              Text(range, style: PPText.xs.copyWith(color: c.muted)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              for (var i = 0; i < strip.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Builder(builder: (context) {
                    final d = strip[i];
                    final l = h.logOn(pet.id, d);
                    final isToday = i == strip.length - 1;
                    final color = l == null ? (isToday ? Colors.transparent : c.soft) : l.issues == 0 ? c.moss : l.issues <= 1 ? c.amber : c.clay;
                    final cell = AspectRatio(aspectRatio: 1 / 2.2, child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))));
                    return PPTap(
                      minSize: 0,
                      semanticLabel: '${Fmt.date(d)}: ${l == null ? 'not logged' : l.flags.isEmpty ? 'all normal' : l.flags.join(', ')}',
                      onTap: () => open(d),
                      child: l == null && isToday ? DashedBorder(color: c.line2, radius: 6, child: cell) : cell,
                    );
                  }),
                ),
              ],
            ]),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final i in const [0, 4, 8, 13]) Text(axis(i), style: PPText.xs.copyWith(color: c.muted))]),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 6, children: [
              LegendDot(color: c.moss, label: 'All normal'),
              LegendDot(color: c.amber, label: 'Something to watch'),
              LegendDot(color: c.clay, label: 'Several things'),
            ]),
          ]),
        ),
        if (logs.isEmpty) ...[const Gap(10), const PPCard(child: PPEmpty('No check-ins yet. A 20-second check-in each day shows trends early.'))],
        for (final l in logs) ...[const Gap(10), _LogCard(log: l, onTap: () => open(l.date))],
      ],
    );
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log, required this.onTap});
  final DailyLog log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final flags = log.flags;
    String low(String s) => s.replaceAll(RegExp(r'^[^A-Za-z]+'), '').toLowerCase();
    final facts = [
      if (log.appetiteLabel != null) 'Appetite: ${low(log.appetiteLabel!)}',
      if (log.energyLabel != null) 'Energy: ${low(log.energyLabel!)}',
      if (log.moodLabel != null) 'Mood: ${low(log.moodLabel!)}',
      if (log.water != null) 'Water: ${low(HealthContent.waterLabel(log.water!))}',
      if (log.stool != null) 'Stool: ${low(HealthContent.stoolLabel(log.stool!))}',
      if (log.vomit > 0) 'Vomited: ${log.vomit}×',
    ];
    final n = flags.length;
    final tag = n == 0
        ? PPBadge.ok(context, 'All normal')
        : log.issues <= 1
            ? PPBadge.warn(context, n == 1 ? '1 thing' : '$n things')
            : PPBadge(n == 1 ? '1 thing' : '$n things', background: c.clayT, color: c.clay);
    // the "worth watching" line names only what a fact chip doesn't already say plainly
    final watch = flags.where((f) => !RegExp(r'^(Ate little|Not eating|Low energy|Soft stool|Hard stool)$').hasMatch(f)).map(low).toList();
    return PPCard(
      onTap: onTap,
      semanticLabel: 'Check-in ${Fmt.dayLabel(log.date)}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(Fmt.dayLabel(log.date), style: PPText.h4.copyWith(color: c.ink))),
          tag,
        ]),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 8, children: [
            for (final f in facts)
              Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(999)),
                child: Center(widthFactor: 1, child: Text(f, style: PPText.text(11.5, weight: 600, color: c.ink2))),
              ),
          ]),
        ],
        if (watch.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PPIcon(PPIcons.eye, size: 18, color: c.amber),
            const SizedBox(width: 8),
            Expanded(child: Text('Worth watching: ${watch.join(', ')}', style: PPText.text(13.5, weight: 700, color: c.amber))),
          ]),
        ],
        if (log.note != null && log.note!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('“${log.note}”', style: PPText.sm.copyWith(color: c.ink2, fontStyle: FontStyle.italic)),
        ],
        if (log.by != null) ...[
          const SizedBox(height: 8),
          Text('Logged by ${log.by}', style: PPText.xs.copyWith(color: c.muted)),
        ],
      ]),
    );
  }
}
