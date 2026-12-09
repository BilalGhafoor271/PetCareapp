import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../../../data/repo.dart';
import '../../../engine/symptom_engine.dart';
import '../ai_brain.dart';
import '../ai_store.dart';
import '../widgets/ai_widgets.dart';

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
    return switch (lv) { 't' => (c.sosT, c.sos), 'c' => (c.amberT, c.amber), _ => (c.mossT, c.moss) };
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
        Row(children: [PPBadge(_brain.foodLevelLabel(f.level), background: bg, color: fg), const SizedBox(width: 8), Text('for ${spLabel.toLowerCase()}s', style: PPText.xs.copyWith(color: c.ink3))]),
        const SizedBox(height: 12),
        Text(f.note, style: PPText.p.copyWith(color: c.ink)),
        if (_allergic(pet, f)) ...[
          const SizedBox(height: 12),
          PPNotice('${pet!.name} is allergic to ${pet.allergies.toLowerCase()}. Skip this one.', kind: PPNoticeKind.amber, icon: PPIcons.alert),
        ],
        if (f.level == 't') ...[
          const SizedBox(height: 16),
          Text('Already eaten?', style: PPText.label.copyWith(color: c.ink2)),
          const SizedBox(height: 8),
          PPButton('Poisoning first aid', kind: PPButtonKind.primary, icon: PPIcons.aid, onTap: () {
            Navigator.pop(ctx);
            Navigator.pushNamed(context, Routes.guide, arguments: 'poison');
          }),
          const SizedBox(height: 8),
          PPButton('Call for help (SOS)', kind: PPButtonKind.sos, icon: PPIcons.phone, onTap: () {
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
    final mine = pet != null && pet.species == species ? pet : null; // allergy notes only for the pet's own species
    final list = _brain.searchFoods(_q, species);
    final never = list.where((f) => f.level == 't').toList();
    final careful = list.where((f) => f.level == 'c' || (f.level == 's' && _allergic(mine, f))).toList();
    final ok = list.where((f) => f.level == 's' && !_allergic(mine, f)).toList();

    Widget row(FoodVerdict f) {
      final allergic = _allergic(mine, f);
      final (bg, fg) = allergic && f.level != 't' ? (c.clayT, c.clay) : _colors(f.level);
      final tag = allergic && f.level != 't' ? 'Not for ${mine!.name}' : switch (f.level) { 't' => 'Toxic', 'c' => 'Limit', _ => 'Safe' };
      return PPListRow(
        title: f.name,
        subtitle: allergic ? 'Usually safe, but ${mine!.name} is allergic' : f.note.replaceAll(RegExp(r'\.$'), ''),
        trailing: PPBadge(tag, background: bg, color: fg),
        onTap: () => _open(f, species, pet),
      );
    }

    return PPSubPage(
      title: 'Food safety',
      subtitle: 'Works offline',
      gap: 0,
      children: [
        Text('Can ${pet?.name ?? 'my pet'} eat this?', style: PPText.d2.copyWith(color: c.ink)),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            for (final s in sp)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: PPChip(kSpeciesLabels[s] ?? s, expand: false, selected: s == species, onTap: () => setState(() => _species = s)),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        PPField(hint: 'e.g. grapes, cheese, onion', icon: PPIcons.search, onChanged: (v) => setState(() => _q = v), textInputAction: TextInputAction.search),
        if (list.isEmpty) ...[
          const SizedBox(height: 20),
          const PPCard(child: PPEmpty('Not in our list. If unsure, skip it.')),
        ],
        if (never.isNotEmpty) ...[AiEyebrow('Never', color: c.sos, top: 20), PPGroup(inset: 14, children: [for (final f in never) row(f)])],
        if (careful.isNotEmpty) ...[AiEyebrow('Careful', color: c.amber, top: 20), PPGroup(inset: 14, children: [for (final f in careful) row(f)])],
        if (ok.isNotEmpty) ...[AiEyebrow('OK', color: c.moss, top: 20), PPGroup(inset: 14, children: [for (final f in ok) row(f)])],
      ],
    );
  }
}
