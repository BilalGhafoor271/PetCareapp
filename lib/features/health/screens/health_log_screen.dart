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

    return PPSubPage(
      title: 'Check-ins',
      subtitle: 'For ${pet.name}',
      bottom: PPButton('Log a missed day', icon: PPIcons.plus, onTap: () async {
        final d = await pickDate(context, today.subtract(const Duration(days: 1)), first: today.subtract(const Duration(days: 60)), last: today);
        if (d != null && context.mounted) await open(d);
      }),
      children: [
        if (context.app.pets.pets.length > 1) const HealthPetSwitcher(),
        PPCard(
          radius: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Last 2 weeks', style: PPText.section.copyWith(color: c.ink)),
            const SizedBox(height: 12),
            Row(children: [
              for (final d in strip)
                Expanded(
                  child: Builder(builder: (context) {
                    final l = h.logOn(pet.id, d);
                    final color = l == null ? c.ground : l.issues == 0 ? c.leaf : l.issues <= 1 ? c.amberText : c.red;
                    return PPTap(
                      minSize: 0,
                      semanticLabel: '${Fmt.date(d)}: ${l == null ? 'not logged' : l.flags.isEmpty ? 'normal day' : l.flags.join(', ')}',
                      onTap: () => open(d),
                      child: Column(children: [
                        Container(height: 28, margin: const EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
                        const SizedBox(height: 4),
                        Text('${d.day}', style: PPText.text(10, weight: 700, color: c.muted)),
                      ]),
                    );
                  }),
                ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 4, children: [
              _Legend(color: c.leaf, label: 'Normal'),
              _Legend(color: c.amberText, label: 'Something to watch'),
              _Legend(color: c.red, label: 'Several things'),
            ]),
          ]),
        ),
        if (logs.isEmpty) PPCard(child: PPEmpty('No check-ins yet. A 20-second check-in each day shows trends early.')),
        for (final l in logs) _LogCard(log: l, onTap: () => open(l.date)),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: PPText.caption.copyWith(color: context.pp.muted)),
      ]);
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log, required this.onTap});
  final DailyLog log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final flags = log.flags;
    final facts = [
      if (log.appetiteLabel != null) 'Appetite: ${log.appetiteLabel}',
      if (log.energyLabel != null) 'Energy: ${log.energyLabel}',
      if (log.moodLabel != null) log.moodLabel!,
      if (log.water != null) 'Water: ${HealthContent.waterLabel(log.water!)}',
      if (log.stool != null) 'Stool: ${HealthContent.stoolLabel(log.stool!)}',
    ];
    return PPCard(
      onTap: onTap,
      semanticLabel: 'Check-in ${Fmt.dayLabel(log.date)}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(Fmt.dayLabel(log.date), style: PPText.headline.copyWith(color: c.ink))),
          flags.isEmpty ? PPBadge.ok(context, 'Normal') : PPBadge.warn(context, flags.length == 1 ? '1 thing' : '${flags.length} things'),
        ]),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in facts)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(10)),
                child: Text(f, style: PPText.text(13, weight: 700, color: c.ink2)),
              ),
          ]),
        ],
        if (flags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Worth watching: ${flags.join(' · ')}', style: PPText.text(14, weight: 700, color: c.amberText)),
        ],
        if (log.note != null && log.note!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('"${log.note}"', style: PPText.text(14, color: c.ink2)),
        ],
        if (log.by != null) ...[
          const SizedBox(height: 6),
          Text('By ${log.by}', style: PPText.caption.copyWith(color: c.muted)),
        ],
      ]),
    );
  }
}
