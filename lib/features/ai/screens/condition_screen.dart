import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/allergy.dart';
import '../../../engine/symptom_engine.dart';
import '../widgets/ai_widgets.dart';

/// Condition detail from the bundled conditions list. Args: String conditionId.
class ConditionScreen extends StatelessWidget {
  const ConditionScreen({super.key, this.id});
  final String? id;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final e = SymptomEngine.instance;
    final cid = id ?? ModalRoute.of(context)?.settings.arguments as String?;
    final cond = cid == null ? null : e.condition(cid);
    if (cond == null) return const PPSubPage(title: 'Condition', children: [PPCard(child: PPEmpty('Not found.'))]);

    final pet = app.pets.active;
    final species = pet != null && cond.appliesTo(pet.species) ? pet.species : (cond.species.isEmpty ? 'dog' : cond.species.first);
    final emergency = cond.urgency == 'emergency';
    final otc = emergency ? const <String>[] : cond.otc(species);
    final symptoms = cond.symptoms.isEmpty ? cond.quickSymptoms : cond.symptoms;
    final care = safeLines(cond.homeCare.isEmpty ? cond.quickSteps : cond.homeCare, pet?.allergies ?? '', pet?.name ?? 'your pet');
    final prevent = cond.prevention.isEmpty ? cond.quickPrevent : cond.prevention;

    return PPSubPage(
      title: cond.shortName,
      subtitle: 'Health library',
      bottom: emergency
          ? PPButton('Get help now (SOS)', icon: PPIcons.alarm, onTap: () => Navigator.pushNamed(context, Routes.sos))
          : PPButton('Check ${pet?.name ?? 'my pet'}\'s symptoms', onTap: () => Navigator.pushNamed(context, Routes.symptomCheck, arguments: cond.quickSymptoms.take(2).toList())),
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(cond.shortName, style: PPText.screenTitle.copyWith(color: c.ink)),
          if (cond.name != cond.shortName) Text(cond.name.substring(cond.shortName.length).replaceAll(RegExp(r'[()]'), '').trim(), style: PPText.caption.copyWith(color: c.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            urgencyBadge(context, cond.urgency),
            if (cond.type.isNotEmpty) PPBadge(cond.type, background: c.surface, color: c.ink2),
          ]),
        ]),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('What it is', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
            const SizedBox(height: 6),
            Text(cond.short, style: PPText.body.copyWith(color: c.ink)),
          ]),
        ),
        CollapsibleList(title: 'Signs', items: symptoms, icon: PPIcons.search),
        if (!emergency && care.isNotEmpty) CollapsibleList(title: 'Home care', items: care, icon: PPIcons.house, iconColor: c.leaf, numbered: true),
        if (otc.isNotEmpty) MedicineList(title: 'Medicines you can buy', names: otc, note: e.otcNote.isNotEmpty ? e.otcNote : 'No prescription needed. Ask a pharmacist which product suits your pet.'),
        if (prevent.isNotEmpty) CollapsibleList(title: 'Prevention', items: prevent, icon: PPIcons.shield, iconColor: c.leaf),
        if (cond.never.isNotEmpty) CollapsibleList(title: 'Never', items: cond.never, icon: PPIcons.close, iconColor: c.redText),
        const AiDisclaimer(text: 'Health info for pet owners, not a diagnosis.'),
      ],
    );
  }
}
