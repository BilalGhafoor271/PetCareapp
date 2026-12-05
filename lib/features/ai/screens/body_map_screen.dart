import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/dog_side.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/symptom_engine.dart';
import '../ai_brain.dart';
import '../widgets/ai_widgets.dart';

/// Body-map areas: (key, label, x, y) in DogSide's 350×236 grid, plus the common signs per area.
const kBodySpots = [
  ('eyes', 'Eyes', 96.0, 62.0),
  ('ears', 'Ears', 134.0, 74.0),
  ('mouth', 'Mouth', 58.0, 104.0),
  ('skin', 'Skin & coat', 212.0, 84.0),
  ('belly', 'Belly', 204.0, 146.0),
  ('legs', 'Legs', 154.0, 178.0),
  ('paws', 'Paws', 266.0, 206.0),
  ('tail', 'Tail', 304.0, 50.0),
];

/// Signs are worded so the symptom engine understands them on their own.
const kBodySigns = {
  'eyes': ['Red or cloudy eyes', 'Eye discharge', 'Squinting', 'Swollen eye'],
  'ears': ['Scratching ears', 'Head shaking', 'Smelly ears', 'Red ears'],
  'mouth': ['Bad breath', 'Drooling', 'Not eating', 'Bleeding gums'],
  'skin': ['Itching', 'Hair loss', 'Lump on skin', 'Red rash'],
  'belly': ['Vomiting', 'Diarrhea', 'Swollen belly', 'Not eating'],
  'legs': ['Limping', 'Stiff legs', 'Swollen leg', "Won't jump"],
  'paws': ['Licking paws', 'Cut paw pad', 'Swollen toe', 'Broken nail'],
  'tail': ['Tucked tail', 'Biting tail', 'Scooting bottom', 'Pain near tail'],
};

/// "Where's the problem?": tap spots on the pet, pick what you see, then check urgency.
class BodyMapScreen extends StatefulWidget {
  const BodyMapScreen({super.key});
  @override
  State<BodyMapScreen> createState() => _BodyMapScreenState();
}

class _BodyMapScreenState extends State<BodyMapScreen> {
  final List<String> _areas = [];
  final Set<String> _signs = {};
  String? _focus;
  String _dur = 'Today';

  String _label(String k) => kBodySpots.firstWhere((s) => s.$1 == k).$2;

  void _tapSpot(String k) {
    setState(() {
      if (!_areas.contains(k)) {
        _areas.add(k);
        _focus = k;
      } else if (_focus == k) {
        _areas.remove(k);
        _signs.removeAll(kBodySigns[k]!);
        _focus = _areas.isEmpty ? null : _areas.last;
      } else {
        _focus = k;
      }
    });
  }

  void _remove(String k) => setState(() {
        _areas.remove(k);
        _signs.removeAll(kBodySigns[k]!);
        if (_focus == k) _focus = _areas.isEmpty ? null : _areas.last;
      });

  /// Runs the check right here and opens the result (it is saved to Recent checks there).
  void _go() {
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    final chips = [..._signs, if (_signs.isEmpty) ..._areas.map((a) => '${_label(a)} problem')];
    final r = AiBrain(SymptomEngine.instance).triage(petInfo(pet), '', chips: chips, duration: _dur, region: regionOf(app));
    Navigator.pushNamed(context, Routes.triage, arguments: r);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final name = pet?.name ?? 'your pet';

    return PPSubPage(
      title: 'Body map',
      subtitle: 'About $name',
      bottom: PPButton('See result', trailingIcon: PPIcons.arrow, onTap: _areas.isEmpty ? null : _go),
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("Where's the problem?", style: PPText.display(28, height: 32, spacing: -.6, color: c.ink)),
          const SizedBox(height: 6),
          Text(pet != null && pet.species != 'dog' ? 'Tap where $name has a problem. You can pick more than one.' : 'Tap the spot on $name. You can pick more than one.', style: PPText.text(15, height: 21, color: c.ink2)),
        ]),
        // The drawing is a dog; other pets get the same body areas as big buttons with their own picture.
        if (pet != null && pet.species != 'dog')
          Column(children: [
            PetAvatar(spec: pet.avatar, photo: pet.photoPath, size: 110, background: colorHex(c.surface), animate: false, label: pet.name),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (context, box) {
              final cw = (box.maxWidth - 10) / 2;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (final (key, label, _, _) in kBodySpots)
                  SizedBox(width: cw, child: PPChip(label, height: 50, showCheck: true, selected: _areas.contains(key), onTap: () => _tapSpot(key))),
              ]);
            }),
          ])
        else
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth.clamp(0.0, 380.0);
          final k = w / DogSide.gridW;
          final h = DogSide.gridH * k + 20;
          return Center(
            child: Container(
              width: w,
              height: h,
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(26)),
              clipBehavior: Clip.antiAlias,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(left: 0, right: 0, bottom: 0, height: h * .22, child: ColoredBox(color: c.soft)),
                Positioned(left: 0, top: 6, child: pet == null ? const SizedBox() : DogSide(spec: pet.avatar, width: w)),
                for (final (key, label, x, y) in kBodySpots)
                  Positioned(
                    left: x * k - 22,
                    top: 6 + y * k - 22,
                    child: _Spot(label: label, on: _areas.contains(key), focus: _focus == key, onTap: () => _tapSpot(key)),
                  ),
              ]),
            ),
          );
        }),
        SizedBox(
          height: 40,
          child: _areas.isEmpty
              ? Align(alignment: Alignment.centerLeft, child: Text('Nothing picked yet', style: PPText.text(14, color: c.muted)))
              : ListView(scrollDirection: Axis.horizontal, children: [
                  for (final a in _areas)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: PPPillButton(_label(a), icon: PPIcons.close, background: c.ink, color: c.onInk, onTap: () => _remove(a)),
                    ),
                ]),
        ),
        if (_focus != null)
          PPCard(
            key: ValueKey(_focus),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${_label(_focus!)} · what do you see?', style: PPText.section.copyWith(color: c.ink)),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, box) {
                final cw = (box.maxWidth - 8) / 2;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in kBodySigns[_focus]!)
                    SizedBox(
                      width: cw,
                      child: PPChip(s, selected: _signs.contains(s), showCheck: true, onTap: () => setState(() => _signs.contains(s) ? _signs.remove(s) : _signs.add(s))),
                    ),
                ]);
              }),
              const SizedBox(height: 16),
              Text('How long has this been going on?', style: PPText.label.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              PPSegmented<String>(
                options: const [('Today', 'Today'), ('2–3 days', '2–3 days'), ('More than 3 days', 'A week+')],
                value: _dur,
                fontSize: 14,
                onChanged: (v) => setState(() => _dur = v),
              ),
            ]),
          ),
        PPAiNote(child: Text('The check uses $name\'s species and age to judge how urgent this is.')),
      ],
    );
  }
}

class _Spot extends StatelessWidget {
  const _Spot({required this.label, required this.on, required this.focus, required this.onTap});
  final String label;
  final bool on, focus;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            AnimatedContainer(
              duration: PPMotion.select,
              curve: PPMotion.spring,
              width: on ? 26 : 20,
              height: on ? 26 : 20,
              decoration: BoxDecoration(
                color: on ? c.ink : Colors.white.withValues(alpha: .92),
                shape: BoxShape.circle,
                border: Border.all(color: on ? Colors.white : c.ink, width: focus ? 3 : 2.5),
                boxShadow: const [BoxShadow(color: Color(0x331F3A2E), blurRadius: 6, offset: Offset(0, 2))],
              ),
              child: on ? Center(child: PPIcon(PPIcons.check, size: 12, color: c.onInk)) : null,
            ),
            if (on)
              Positioned(
                top: -8,
                child: ExcludeSemantics(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(999)),
                    child: Text(label, style: PPText.text(11, weight: 800, color: c.onInk), maxLines: 1, softWrap: false),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
