import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/allergy.dart';
import '../../../engine/no_vet.dart';
import '../../../engine/symptom_engine.dart';
import '../../../engine/triage.dart';
import '../widgets/ai_widgets.dart';

/// Result of an offline symptom check: first aid and home care.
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
    final e = SymptomEngine.instance;
    final app = context.app;
    final species = r.input.species;
    final name = r.input.petName;
    final emergency = r.urgency == 'emergency';
    final top = r.conditions.isEmpty ? null : r.conditions.first.condition;
    final guides = [for (final id in r.guideIds) ?AppGuides.get(e, id)];
    final arg = widget.result ?? ModalRoute.of(context)?.settings.arguments;
    final when = (arg is String ? app.ai.check(arg)?.date : null) ?? _now;
    final he = (app.pets.pets.where((p) => p.name == name).firstOrNull?.sex ?? 'm') == 'f' ? 'she' : 'he';

    // "Do this now": first-aid guide steps when flagged, otherwise the short home steps.
    // Food advice is made safe for the pet's allergies (e.g. no chicken for a chicken-allergic dog).
    final allergies = app.pets.pets.where((p) => p.name == name).firstOrNull?.allergies ?? '';
    final rawNow = emergency && guides.isNotEmpty
        ? (guides.first['steps'] as List).cast<String>().take(3).toList()
        : (top?.quickSteps.isNotEmpty == true ? top!.quickSteps : r.homeSteps.take(3).toList());
    final now = safeLines(rawNow, allergies, name);
    final homeCare = safeLines(top == null ? r.homeSteps : top.homeCare.where((s) => !rawNow.contains(s)), allergies, name);
    final otc = (emergency || top == null) ? const <String>[] : top.otc(species);
    final watch = cleanList(r.goNowIf).map((s) => s.replaceAll(RegExp(r'\bThey\b'), he[0].toUpperCase() + he.substring(1)).replaceAll(RegExp(r'\bthey\b'), he)).take(3).toList();
    final headline = r.headline.endsWith('.') ? r.headline : '${r.headline}.';

    return PPSubPage(
      title: 'Check result',
      subtitle: 'About $name · ${Fmt.dayLabel(when)} ${Fmt.time(when)}',
      gap: 0,
      bottom: emergency
          ? PPButton('Get help now (SOS)', kind: PPButtonKind.sos, icon: PPIcons.phone, onTap: () => Navigator.pushNamed(context, Routes.sos))
          : PPButton('Done', onTap: () => Navigator.of(context).popUntil((route) => route.isFirst)),
      bottomNote: 'General guidance, not a diagnosis.',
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

        // possible causes
        if (r.conditions.isNotEmpty) ...[
          const AiSect('Possible causes'),
          PPGroup(inset: 14, children: [
            for (var i = 0; i < r.conditions.length; i++)
              PPListRow(
                title: r.conditions[i].condition.shortName,
                subtitle: '${i == 0 ? 'Most likely' : 'Less likely'} · ${urgencyLabel(r.conditions[i].condition.urgency).toLowerCase()}',
                trailing: i == 0 ? urgencyBadge(context, r.conditions[i].condition.urgency, text: urgencyShort(r.conditions[i].condition.urgency)) : null,
                chevron: i > 0,
                onTap: () => Navigator.pushNamed(context, Routes.condition, arguments: r.conditions[i].id),
              ),
          ]),
        ],

        // home care, medicines, never give
        if (!emergency && homeCare.isNotEmpty) ...[const SizedBox(height: 10), CollapsibleList(title: 'Home care', items: homeCare, icon: PPIcons.home2, numbered: true)],
        if (otc.isNotEmpty) ...[
          const SizedBox(height: 10),
          MedicineList(title: 'Medicines you can buy', names: otc, note: e.otcNote.isNotEmpty ? e.otcNote : 'No prescription needed. Ask a pharmacist which product suits $name\'s size.'),
        ],
        const SizedBox(height: 10),
        CollapsibleList(title: 'Never give', items: e.neverGive(species), initial: 2, icon: PPIcons.x, iconColor: c.sos),
      ],
    );
  }
}

/// Small lookup for first-aid guides (content.json GUIDES via the engine's content).
class AppGuides {
  static Map<String, dynamic>? get(SymptomEngine e, String id) => ((e.content['GUIDES'] as List?) ?? const []).cast<Map<String, dynamic>>().where((g) => g['id'] == id).firstOrNull;
}
