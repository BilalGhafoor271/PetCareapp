import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/allergy.dart';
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
      return const PPSubPage(title: 'Symptom check', children: [PPCard(child: PPEmpty('This check is no longer saved.'))]);
    }
    final e = SymptomEngine.instance;
    final species = r.input.species;
    final name = r.input.petName;
    final emergency = r.urgency == 'emergency';
    final (bg, fg, strong) = urgencyColors(context, r.urgency);
    final top = r.conditions.isEmpty ? null : r.conditions.first.condition;
    final guides = [for (final id in r.guideIds) ?AppGuides.get(e, id)];

    // "Do this now": first-aid guide steps when flagged, otherwise the short home steps.
    // Food advice is made safe for the pet's allergies (e.g. no chicken for a chicken-allergic dog).
    final allergies = context.app.pets.pets.where((p) => p.name == name).firstOrNull?.allergies ?? '';
    final rawNow = emergency && guides.isNotEmpty
        ? (guides.first['steps'] as List).cast<String>().take(3).toList()
        : (top?.quickSteps.isNotEmpty == true ? top!.quickSteps : r.homeSteps.take(3).toList());
    final now = safeLines(rawNow, allergies, name);
    final homeCare = safeLines(top == null ? r.homeSteps : top.homeCare.where((s) => !rawNow.contains(s)), allergies, name);
    final otc = (emergency || top == null) ? const <String>[] : top.otc(species);

    return PPSubPage(
      title: 'Symptom check',
      subtitle: 'About $name',
      bottom: emergency
          ? PPButton('Get help now (SOS)', icon: PPIcons.alarm, onTap: () => Navigator.pushNamed(context, Routes.sos))
          : PPButton('Done', onTap: () => Navigator.of(context).popUntil((route) => route.isFirst)),
      children: [
        // urgency
        PPEnter(
          child: Container(
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22)),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                color: bg,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text('HOW URGENT', style: PPText.overline.copyWith(color: fg))),
                    PPBadge(urgencyLabel(r.urgency), background: strong, color: Colors.white, height: 26),
                  ]),
                  const SizedBox(height: 10),
                  UrgencyMeter(r.urgency),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.headline, style: PPText.section.copyWith(color: c.ink)),
                  const SizedBox(height: 6),
                  Text(urgencyAction(r.urgency), style: PPText.text(15, height: 21, color: c.ink2)),
                ]),
              ),
            ]),
          ),
        ),

        // emergency signs (only when red flags fired)
        if (emergency)
          PPEnter(
            index: 1,
            child: PPCard(
              color: c.redSoft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [PPIcon(PPIcons.warn, size: 18, color: c.redText), const SizedBox(width: 8), Text('Emergency signs', style: PPText.headline.copyWith(color: c.redText, fontSize: 16))]),
                BulletList(r.flags.isEmpty ? [r.summary] : r.flags, color: c.redText, dot: c.red),
                const SizedBox(height: 8),
                Text('Do the first aid below now. Use SOS to call a helpline.', style: PPText.text(14, weight: 700, color: c.redText)),
              ]),
            ),
          ),

        // do this now
        if (now.isNotEmpty)
          PPEnter(
            index: 1,
            child: PPCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(emergency ? 'First aid now' : 'Do this now', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
                for (var i = 0; i < now.length; i++) Padding(padding: const EdgeInsets.only(top: 10), child: NumberedStep(i + 1, now[i])),
                if (guides.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final g in guides)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: PPButton('Guide: ${g['t']}', kind: PPButtonKind.outline, height: 46, icon: PPIcons.aid, onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id'])),
                    ),
                ],
              ]),
            ),
          ),

        // home care + medicines
        if (!emergency && homeCare.isNotEmpty) CollapsibleList(title: 'Home care', items: homeCare, icon: PPIcons.house, iconColor: c.leaf),
        if (otc.isNotEmpty) MedicineList(title: 'Medicines you can buy', names: otc, note: e.otcNote.isNotEmpty ? e.otcNote : 'No prescription needed. Ask a pharmacist which product suits $name\'s size.'),

        // never give
        CollapsibleList(title: 'Never give', items: e.neverGive(species), initial: 2, icon: PPIcons.close, iconColor: c.redText),

        // possible conditions
        if (r.conditions.isNotEmpty)
          PPCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Could be', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
              const SizedBox(height: 2),
              Text('Closest matches first.', style: PPText.caption.copyWith(color: c.muted)),
              for (var i = 0; i < r.conditions.length; i++)
                PPListRow(
                  divider: i > 0,
                  title: r.conditions[i].condition.shortName,
                  subtitle: r.conditions[i].condition.type,
                  trailing: urgencyBadge(context, r.conditions[i].condition.urgency),
                  chevron: true,
                  onTap: () => Navigator.pushNamed(context, Routes.condition, arguments: r.conditions[i].id),
                ),
            ]),
          ),

        PPButton('Ask a follow-up', kind: PPButtonKind.ai, icon: PPIcons.msg, onTap: () => Navigator.pushNamed(context, Routes.chat)),
        AiDisclaimer(text: e.disclaimer.isNotEmpty ? 'General guidance. ${e.disclaimer}' : 'General guidance, not a diagnosis.'),
      ],
    );
  }
}

/// Small lookup for first-aid guides (content.json GUIDES via the engine's content).
class AppGuides {
  static Map<String, dynamic>? get(SymptomEngine e, String id) => ((e.content['GUIDES'] as List?) ?? const []).cast<Map<String, dynamic>>().where((g) => g['id'] == id).firstOrNull;
}
