import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/allergy.dart';
import '../../../engine/symptom_engine.dart';
import '../widgets/ai_widgets.dart';

/// Condition page from the bundled health library (design 49). Args: String conditionId.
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
    if (cond == null) return const PPSubPage(title: 'Health library', children: [PPCard(child: PPEmpty('Not found.'))]);

    final pet = app.pets.active;
    final species = pet != null && cond.appliesTo(pet.species) ? pet.species : (cond.species.isEmpty ? 'dog' : cond.species.first);
    final emergency = cond.urgency == 'emergency';
    final otc = emergency ? const <String>[] : cond.otc(species);
    final symptoms = cond.symptoms.isEmpty ? cond.quickSymptoms : cond.symptoms;
    final care = safeLines(cond.homeCare.isEmpty ? cond.quickSteps : cond.homeCare, pet?.allergies ?? '', pet?.name ?? 'your pet');
    final prevent = cond.prevention.isEmpty ? cond.quickPrevent : cond.prevention;
    final saved = app.ai.isSaved(cond.id);
    final aka = cond.name != cond.shortName ? cond.name.substring(cond.shortName.length).replaceAll(RegExp(r'[()]'), '').trim() : '';

    return PPSubPage(
      title: cond.shortName,
      subtitle: 'Health library',
      gap: 0,
      trailing: PPIconButton(
        PPIcons.star,
        label: saved ? 'Remove from saved' : 'Save',
        background: Colors.transparent,
        color: saved ? PPColors.yolkDeep : c.ink,
        onTap: () {
          app.ai.toggleSaved(cond.id);
          toastPP(context, saved ? 'Removed from saved' : 'Saved');
        },
      ),
      bottom: emergency
          ? PPButton('Get help now (SOS)', kind: PPButtonKind.sos, icon: PPIcons.phone, onTap: () => Navigator.pushNamed(context, Routes.sos))
          : PPGoButton("Check ${pet?.name ?? 'my pet'}'s symptoms", onTap: () => Navigator.pushNamed(context, Routes.symptomCheck, arguments: cond.quickSymptoms.take(2).toList())),
      children: [
        Text(cond.shortName, style: PPText.d1.copyWith(color: c.ink)),
        if (aka.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(aka, style: PPText.xs.copyWith(color: c.ink3))),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          urgencyBadge(context, cond.urgency),
          if (cond.type.isNotEmpty) PPBadge.plain(context, cond.type),
        ]),
        const SizedBox(height: 16),
        PPCard(
          color: c.sageT,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('WHAT IT IS', style: PPText.eyebrow.copyWith(color: c.ink3)),
            const SizedBox(height: 6),
            Text(cond.short, style: PPText.p.copyWith(color: c.ink)),
          ]),
        ),
        if (symptoms.isNotEmpty) ...[const SizedBox(height: 10), CollapsibleList(title: 'Signs', items: symptoms, icon: PPIcons.search)],
        if (!emergency && care.isNotEmpty) ...[const SizedBox(height: 10), CollapsibleList(title: 'Home care', items: care, icon: PPIcons.home2, numbered: true)],
        if (otc.isNotEmpty) ...[
          const SizedBox(height: 10),
          MedicineList(title: 'Medicines you can buy', names: otc, note: e.otcNote.isNotEmpty ? e.otcNote : 'No prescription needed. Ask a pharmacist which product suits your pet.'),
        ],
        if (prevent.isNotEmpty) ...[const SizedBox(height: 10), CollapsibleList(title: 'Prevention', items: prevent, icon: PPIcons.shield)],
        if (cond.never.isNotEmpty) ...[
          const SizedBox(height: 10),
          PPNotice('', icon: PPIcons.alert, child: _NeverText(cond.never)),
        ],
        const SizedBox(height: 16),
        const AiDisclaimer(text: 'Health info for pet owners, not a diagnosis.'),
      ],
    );
  }
}

/// "Never: …" lines in the amber notice, lead word bold like the design.
class _NeverText extends StatelessWidget {
  const _NeverText(this.lines);
  final List<String> lines;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final base = PPText.text(12.5, height: 18.1, color: c.amber);
    String bare(String s) => lowerFirst(s.trim().replaceAll(RegExp(r'\.+$'), ''));
    return Text.rich(TextSpan(style: base, children: [
      TextSpan(text: 'Never: ', style: base.copyWith(fontWeight: FontWeight.w700)),
      TextSpan(text: '${lines.map(bare).join('; ')}.'),
    ]));
  }
}
