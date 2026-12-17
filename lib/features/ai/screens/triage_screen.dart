import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../check_result.dart';
import '../widgets/ai_widgets.dart';

/// Result of a symptom check (written by Claude from the pet's record): first aid and home care.
/// Args: TriageResult (new check, saved to history) or String savedCheckId.
class TriageScreen extends StatefulWidget {
  const TriageScreen({super.key, this.result});
  final TriageResult? result;
  @override
  State<TriageScreen> createState() => _TriageScreenState();
}

class _TriageScreenState extends State<TriageScreen> {
  TriageResult? _r;
  final DateTime _now = DateTime.now();
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final arg = widget.result ?? ModalRoute.of(context)?.settings.arguments;
    final app = context.appRead;
    if (arg is TriageResult) {
      _r = arg;
      final pet = app.pets.active;
      if (pet != null) WidgetsBinding.instance.addPostFrameCallback((_) => app.ai.saveTriage(pet.id, arg));
    } else if (arg is String) {
      _r = app.ai.savedResult(arg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final c = context.pp;
    if (r == null) {
      return const PPSubPage(title: 'Check result', children: [PPCard(child: PPEmpty('This check is no longer saved.'))]);
    }
    final app = context.app;
    final name = r.input.petName;
    final emergency = r.urgency == 'emergency';
    final guides = [for (final id in r.guideIds) ?app.content.guide(id)];
    final arg = widget.result ?? ModalRoute.of(context)?.settings.arguments;
    final when = (arg is String ? app.ai.check(arg)?.date : null) ?? _now;
    // "Do this now": Claude's steps, or the first-aid guide's first steps if it gave none
    final now = r.now.isNotEmpty || guides.isEmpty ? r.now : (guides.first['steps'] as List).cast<String>().take(3).toList();
    final watch = r.goNowIf.take(4).toList();
    final headline = r.headline.endsWith('.') || r.headline.endsWith('!') ? r.headline : '${r.headline}.';

    return PPSubPage(
      title: 'Check result',
      subtitle: 'About $name · ${Fmt.dayLabel(when)} ${Fmt.time(when)}',
      gap: 0,
      bottom: emergency
          ? PPButton('Get help now (SOS)', kind: PPButtonKind.sos, icon: PPIcons.phone, onTap: () => Navigator.pushNamed(context, Routes.sos))
          : PPButton('Done', onTap: () => Navigator.of(context).popUntil((route) => route.isFirst)),
      children: [
        // how urgent
        PPCard(
          radius: 26,
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('HOW URGENT', style: PPText.eyebrow.copyWith(color: c.ink3)),
            const SizedBox(height: 12),
            UrgencyMeter(r.urgency),
            const SizedBox(height: 20),
            Text(headline, style: PPText.d3.copyWith(color: c.ink)),
            const SizedBox(height: 8),
            if (r.summary.isNotEmpty) ...[Text(r.summary, style: PPText.sm.copyWith(color: c.ink2)), const SizedBox(height: 6)],
            Text('${urgencyAction(r.urgency)}${r.urgency == 'monitor' && watch.isNotEmpty ? ' below.' : '.'}', style: PPText.sm.copyWith(color: c.ink2)),
          ]),
        ),

        // emergency signs (only when red flags fired)
        if (emergency) ...[
          const SizedBox(height: 10),
          PPCard(
            color: c.sosT,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardTitle('Emergency signs', icon: PPIcons.alert, color: c.sos),
              const SizedBox(height: 4),
              BulletList(r.flags.isEmpty ? [r.summary] : r.flags),
              const SizedBox(height: 8),
              Text('Do the first aid below now. Use SOS to call a helpline.', style: PPText.text(13, weight: 700, color: c.sos)),
            ]),
          ),
        ],

        // do this now
        if (now.isNotEmpty) ...[
          const SizedBox(height: 10),
          PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(emergency ? 'First aid now' : 'Do this now', style: PPText.h3.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              for (var i = 0; i < now.length; i++) NumberedStep(i + 1, now[i]),
              for (final g in guides)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PPButton('Guide: ${g['t']}', kind: PPButtonKind.outline, height: 44, icon: PPIcons.aid, onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id'])),
                ),
            ]),
          ),
        ],

        // when to act faster
        if (!emergency && watch.isNotEmpty) ...[
          const SizedBox(height: 10),
          PPCard(
            color: c.sosT,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardTitle('Get help fast if', icon: PPIcons.alert, color: c.sos),
              const SizedBox(height: 4),
              BulletList(watch),
            ]),
          ),
        ],

        // possible causes: tap one to ask Petlee about it
        if (r.causes.isNotEmpty) ...[
          const AiSect('Possible causes'),
          PPGroup(inset: 14, children: [
            for (var i = 0; i < r.causes.length; i++)
              PPListRow(
                title: r.causes[i].name,
                subtitle: [
                  if (r.causes[i].why.isNotEmpty) r.causes[i].why else (i == 0 ? 'Most likely' : 'Less likely'),
                  urgencyLabel(r.causes[i].urgency).toLowerCase(),
                ].join(' · '),
                trailing: i == 0 ? urgencyBadge(context, r.causes[i].urgency, text: urgencyShort(r.causes[i].urgency)) : null,
                chevron: true,
                onTap: () => Navigator.pushNamed(context, Routes.chat, arguments: 'Tell me more about ${r.causes[i].name} for $name. What should I watch for?'),
              ),
          ]),
        ],

        // home care, medicines, never give
        if (!emergency && r.homeCare.isNotEmpty) ...[const SizedBox(height: 10), CollapsibleList(title: 'Home care', items: r.homeCare, icon: PPIcons.home2, numbered: true)],
        if (r.medicines.isNotEmpty) ...[
          const SizedBox(height: 10),
          MedicineList(
            title: 'Medicines you can buy',
            names: r.medicines,
            note: r.medicineNote.isNotEmpty ? r.medicineNote : "No prescription needed. Follow the pack dose for $name's weight.",
          ),
        ],
        const SizedBox(height: 10),
        CollapsibleList(title: 'Never give', items: app.content.neverGive(r.input.species), initial: 2, icon: PPIcons.x, iconColor: c.sos),
      ],
    );
  }
}
