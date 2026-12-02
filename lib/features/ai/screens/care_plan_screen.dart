import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../../data/pets_store.dart';
import '../ai_brain.dart';
import '../widgets/ai_widgets.dart';

class CareItem {
  const CareItem(this.icon, this.title, [this.note = '']);
  final String icon;
  final String title;
  final String note;
}

/// Builds a personal care plan from species, age, weight and allergies. Pure and offline.
Map<String, List<CareItem>> buildCarePlan(Pet p) {
  final stage = AiBrain.stageOf(p.species, p.ageYears);
  final allergy = p.allergies.trim();
  final daily = <CareItem>[];
  final weekly = <CareItem>[];
  final monthly = <CareItem>[];
  final yearly = <CareItem>[];

  switch (p.species) {
    case 'dog':
      daily.addAll([
        CareItem(PPIcons.walk, stage == 'young' ? 'Short play sessions' : (stage == 'senior' ? 'Gentle walks, 30–40 min' : 'Walks, 60–90 min'), stage == 'young' ? 'About 5 min per month of age, twice a day' : 'Split into two or more walks'),
        CareItem(PPIcons.food, stage == 'young' ? '3–4 small meals' : '2 meals', allergy.isEmpty ? 'Amount from the food pack for ${p.weightKg?.toStringAsFixed(1) ?? 'their'} kg' : 'No $allergy in food or treats'),
        CareItem(PPIcons.water, 'Fresh water'),
        CareItem(PPIcons.bone, 'Chew or sniff game', 'Keeps the brain busy'),
      ]);
      weekly.addAll([CareItem(PPIcons.heart, 'Brush coat'), CareItem(PPIcons.search, 'Check ears, eyes and paws'), CareItem(PPIcons.shield, 'Brush teeth 3 times', 'Pet toothpaste only')]);
      monthly.addAll([CareItem(PPIcons.pill, 'Flea and tick prevention'), CareItem(PPIcons.pulse, 'Weigh ${p.name}'), CareItem(PPIcons.edit, 'Trim nails')]);
    case 'cat':
      daily.addAll([
        CareItem(PPIcons.food, stage == 'young' ? '4 small meals' : '2–3 small meals', allergy.isEmpty ? 'Wet food helps them drink more' : 'No $allergy in food or treats'),
        CareItem(PPIcons.water, 'Fresh water', 'A fountain helps cats drink'),
        CareItem(PPIcons.heart, 'Play 2 × 10 min', 'Wand toys and climbing'),
        CareItem(PPIcons.house, 'Clean the litter box'),
      ]);
      weekly.addAll([CareItem(PPIcons.heart, 'Brush coat'), CareItem(PPIcons.search, 'Check ears, eyes and teeth')]);
      monthly.addAll([CareItem(PPIcons.pill, 'Flea prevention', 'Never use dog flea products'), CareItem(PPIcons.pulse, 'Weigh ${p.name}'), CareItem(PPIcons.edit, 'Trim claws')]);
    case 'rabbit':
    case 'guinea':
      daily.addAll([
        CareItem(PPIcons.food, 'Unlimited hay', 'About 80% of the diet'),
        CareItem(PPIcons.food, 'Fresh greens', allergy.isEmpty ? 'A handful, plus a few pellets' : 'Avoid $allergy'),
        CareItem(PPIcons.water, 'Fresh water'),
        CareItem(PPIcons.search, 'Check eating and droppings', 'Not eating is an emergency'),
        CareItem(PPIcons.walk, '3–4 hours out to run'),
      ]);
      weekly.addAll([CareItem(PPIcons.house, 'Deep clean the enclosure'), CareItem(PPIcons.heart, 'Brush and check the bottom', 'Prevents flystrike in summer')]);
      monthly.addAll([CareItem(PPIcons.pulse, 'Weigh ${p.name}'), CareItem(PPIcons.edit, 'Check teeth and nails')]);
    default:
      daily.addAll([CareItem(PPIcons.food, 'Fresh food', allergy.isEmpty ? '' : 'Avoid $allergy'), CareItem(PPIcons.water, 'Fresh water'), CareItem(PPIcons.walk, 'Time to run and play')]);
      weekly.addAll([CareItem(PPIcons.house, 'Clean the enclosure'), CareItem(PPIcons.search, 'Health check: eyes, coat, droppings')]);
      monthly.add(CareItem(PPIcons.pulse, 'Weigh ${p.name}'));
  }

  if (p.species == 'dog' || p.species == 'cat' || p.species == 'ferret') monthly.add(CareItem(PPIcons.pill, 'Worming', 'Every 3 months for most adults'));
  final vax = ((AppContent.instance.raw['VAXS'] as Map?)?[p.species] as List?)?.cast<String>() ?? const [];
  yearly.addAll([
    CareItem(PPIcons.heart, stage == 'senior' ? 'Health check every 6 months' : 'Yearly health check', stage == 'senior' ? 'Senior pets change faster' : ''),
    if (vax.isNotEmpty) CareItem(PPIcons.shot, 'Vaccines', vax.join(', ')),
    if (p.species == 'dog' || p.species == 'cat') CareItem(PPIcons.shield, 'Dental check'),
    if (stage == 'senior') CareItem(PPIcons.pulse, 'Blood test', 'Kidneys and thyroid'),
  ]);
  if (p.weightKg != null && p.species == 'dog' && p.weightKg! > 30) weekly.add(CareItem(PPIcons.walk, 'Watch joints', 'Big dogs: keep them lean'));
  return {'Every day': daily, 'Every week': weekly, 'Every month': monthly, 'Every year': yearly};
}

class CarePlanScreen extends StatelessWidget {
  const CarePlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    if (pet == null) return const PPSubPage(title: 'Care plan', children: [PPCard(child: PPEmpty('Add a pet first.'))]);
    final plan = buildCarePlan(pet);
    final stage = AiBrain.stageOf(pet.species, pet.ageYears);
    return PPSubPage(
      title: 'Care plan',
      subtitle: 'For ${pet.name} · AI',
      bottom: PPButton('Set up reminders', icon: PPIcons.bell, onTap: () => Navigator.pushNamed(context, Routes.reminders)),
      children: [
        PPAiNote(
          title: 'AI PLAN',
          child: Text([
            'Built for ${pet.name}:',
            pet.speciesLabel.toLowerCase(),
            if (pet.ageLabel.isNotEmpty) '${pet.ageLabel} ($stage)',
            if (pet.weightKg != null) Fmt.weight(pet.weightKg!, app.account.weightUnit),
            if (pet.allergies.isNotEmpty) 'no ${pet.allergies.toLowerCase()}',
          ].join(' · ').replaceFirst(': ·', ':')),
        ),
        for (final (i, e) in plan.entries.indexed)
          if (e.value.isNotEmpty)
            PPEnter(
              index: i,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PPGroupLabel(e.key),
                const SizedBox(height: 8),
                PPCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(children: [
                    for (final (k, item) in e.value.indexed)
                      PPListRow(
                        divider: k > 0,
                        leading: PPIconBox(item.icon, background: c.skySoft, color: c.skyText, size: 36, iconSize: 18, radius: 12),
                        title: item.title,
                        subtitle: item.note,
                      ),
                  ]),
                ),
              ]),
            ),
        const AiDisclaimer(text: 'A general plan for your pet.'),
      ],
    );
  }
}
