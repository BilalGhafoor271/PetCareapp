import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../../../data/repo.dart';
import '../../../engine/symptom_engine.dart';
import '../ai_brain.dart';
import '../ai_store.dart';

/// "Can my pet eat this?": search the bundled food list, verdict per species.
class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key});
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  final _brain = AiBrain(SymptomEngine.instance);
  String _q = '';
  String? _species;

  (Color, Color) _colors(String lv) {
    final c = context.pp;
    return switch (lv) { 't' => (c.redSoft, c.redText), 'c' => (c.amberSoft, c.amberText), _ => (c.leafSoft, c.leaf) };
  }

  bool _allergic(Pet? p, FoodVerdict f) {
    if (p == null || p.allergies.trim().isEmpty) return false;
    final words = p.allergies.toLowerCase().split(RegExp(r'[,;/ ]+')).where((a) => a.length > 2);
    return words.any((a) => f.name.toLowerCase().contains(a) || f.aliases.contains(a));
  }

  void _open(FoodVerdict f, String species, Pet? pet) {
    final c = context.pp;
    final (bg, fg) = _colors(f.level);
    final spLabel = kSpeciesLabels[species] ?? species;
    if (pet != null) {
      context.appRead.ai.addCheck(AiCheck(
        id: newId('chk'),
        date: DateTime.now(),
        title: 'Is ${f.name.split(' (').first.toLowerCase()} safe for ${spLabel.toLowerCase()}s?',
        urgency: switch (f.level) { 't' => 'emergency', 'c' => 'soon', _ => 'monitor' },
        summary: _brain.foodLevelLabel(f.level),
        petId: pet.id,
        kind: 'food',
        key: 'food:${pet.id}:${f.name}:${todayIso()}',
      ));
    }
    showPPSheet(context, title: f.name, builder: (ctx) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [PPBadge(_brain.foodLevelLabel(f.level), background: bg, color: fg), const SizedBox(width: 8), Text('for ${spLabel.toLowerCase()}s', style: PPText.caption.copyWith(color: c.muted))]),
        const SizedBox(height: 12),
        Text(f.note, style: PPText.body.copyWith(color: c.ink)),
        if (_allergic(pet, f)) ...[
          const SizedBox(height: 12),
          PPCard(color: c.amberSoft, child: Text('${pet!.name} is allergic to ${pet.allergies.toLowerCase()}. Skip this one.', style: PPText.text(14, weight: 700, color: c.amberText))),
        ],
        if (f.level == 't') ...[
          const SizedBox(height: 16),
          Text('Already eaten?', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          PPButton('Poisoning first aid', kind: PPButtonKind.strong, icon: PPIcons.aid, onTap: () {
            Navigator.pop(ctx);
            Navigator.pushNamed(context, Routes.guide, arguments: 'poison');
          }),
          const SizedBox(height: 8),
          PPButton('Call for help (SOS)', kind: PPButtonKind.danger, icon: PPIcons.phone, onTap: () {
            Navigator.pop(ctx);
            Navigator.pushNamed(context, Routes.sos);
          }),
        ],
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final sp = _brain.foodSpecies;
    final species = _species ?? (pet != null && sp.contains(pet.species) ? pet.species : (pet?.species == 'other' ? 'other' : 'dog'));
    final list = _brain.searchFoods(_q, species);
    final shown = _q.trim().isEmpty ? list.take(14).toList() : list;

    return PPSubPage(
      title: 'Food safety',
      subtitle: 'AI · offline list',
      children: [
        Text('Can ${pet?.name ?? 'my pet'} eat this?', style: PPText.display(28, height: 32, spacing: -.6, color: c.ink)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final s in sp)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: PPChip(kSpeciesLabels[s] ?? s, expand: false, height: 38, selected: s == species, onTap: () => setState(() => _species = s)),
              ),
          ]),
        ),
        PPField(hint: 'e.g. grapes, cheese, onion', onChanged: (v) => setState(() => _q = v), textInputAction: TextInputAction.search),
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: shown.isEmpty
              ? const PPEmpty('Not in our list. If unsure, skip it.')
              : Column(children: [
                  for (final (i, f) in shown.indexed)
                    PPListRow(
                      divider: i > 0,
                      title: f.name,
                      subtitle: _allergic(pet, f) ? 'Allergy: ${pet!.name} should avoid this' : f.note,
                      trailing: PPBadge(_brain.foodLevelLabel(f.level).split(' ').take(f.level == 's' ? 1 : 3).join(' '), background: _colors(f.level).$1, color: _colors(f.level).$2),
                      onTap: () => _open(f, species, pet),
                    ),
                ]),
        ),
        PPCard(
          color: c.redSoft,
          onTap: () => Navigator.pushNamed(context, Routes.sos),
          semanticLabel: 'Ate something toxic? Open SOS',
          child: Row(children: [
            PPIcon(PPIcons.warn, size: 18, color: c.redText),
            const SizedBox(width: 10),
            Expanded(child: Text('Already ate something toxic? Open SOS', style: PPText.text(14, weight: 800, color: c.redText))),
            PPIcon(PPIcons.chev, size: 16, color: c.redText),
          ]),
        ),
      ],
    );
  }
}
