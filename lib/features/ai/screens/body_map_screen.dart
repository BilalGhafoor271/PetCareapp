import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../engine/symptom_engine.dart';
import '../ai_brain.dart';
import '../widgets/ai_widgets.dart';

/// Body-map spots: (key, label, x, y) in the side-view dog's 300×200 grid (design `bodyDog`).
const kBodySpots = [
  ('head', 'Head', 96.0, 30.0),
  ('eyes', 'Eyes', 70.0, 50.0),
  ('ears', 'Ears', 100.0, 74.0),
  ('mouth', 'Mouth', 42.0, 86.0),
  ('chest', 'Chest', 116.0, 112.0),
  ('back', 'Back', 182.0, 74.0),
  ('belly', 'Belly', 176.0, 132.0),
  ('tail', 'Tail', 272.0, 46.0),
  ('front', 'Front legs', 122.0, 170.0),
  ('hind', 'Back legs', 222.0, 170.0),
];

/// Signs per spot, worded so the symptom engine understands them on their own.
const kBodySigns = {
  'head': ['Head shaking', 'Head tilt', 'Swollen face', 'Lump on head'],
  'eyes': ['Red or cloudy eyes', 'Eye discharge', 'Squinting', 'Swollen eye'],
  'ears': ['Scratching ears', 'Head shaking', 'Smelly ears', 'Red ears'],
  'mouth': ['Bad breath', 'Drooling', 'Not eating', 'Bleeding gums'],
  'chest': ['Coughing', 'Fast breathing', 'Wheezing', 'Lump on chest'],
  'back': ['Itching', 'Hair loss', 'Lump on skin', 'Pain when touched'],
  'belly': ['Vomiting', 'Diarrhea', 'Swollen belly', 'Not eating'],
  'tail': ['Tucked tail', 'Biting tail', 'Scooting bottom', 'Pain near tail'],
  'front': ['Limping', 'Licking paws', 'Swollen leg', 'Cut paw pad'],
  'hind': ['Limping', 'Stiff legs', "Won't jump", 'Broken nail'],
};

const _ink = '#1F1B16';

/// Side-view dog from the design (`bodyDog`), with the spot circles drawn on top.
String bodyDogSvg(Set<String> picked) {
  const f = '#C98A4B', d = '#6E4122', cr = '#FBF3E6';
  final spots = StringBuffer();
  for (final (k, _, x, y) in kBodySpots) {
    final on = picked.contains(k);
    if (on) spots.write('<circle cx="$x" cy="$y" r="17" fill="#F5C443" fill-opacity=".45"/>');
    spots.write('<circle cx="$x" cy="$y" r="10" fill="${on ? '#F5C443' : '#FBF8F3'}" stroke="$_ink" stroke-width="2.5"/>');
  }
  return '<svg viewBox="0 0 300 200" xmlns="http://www.w3.org/2000/svg">'
      '<ellipse cx="160" cy="192" rx="118" ry="7" fill="$_ink" fill-opacity=".07"/>'
      '<path d="M240 92C262 84 274 66 272 44" stroke="$f" stroke-width="11" fill="none" stroke-linecap="round"/>'
      '<rect x="200" y="118" width="18" height="70" rx="9" fill="#B07436"/><rect x="104" y="118" width="18" height="70" rx="9" fill="#B07436"/>'
      '<rect x="92" y="76" width="160" height="70" rx="35" fill="$f"/>'
      '<path d="M150 77c20-6 48-6 66 2 4 14-6 26-32 26s-38-14-34-28z" fill="$d"/>'
      '<path d="M130 138c26 9 66 9 92 0v4c-26 10-66 10-92 0z" fill="$cr"/>'
      '<rect x="222" y="122" width="18" height="66" rx="9" fill="$f"/><rect x="124" y="122" width="18" height="66" rx="9" fill="$f"/>'
      '<path d="M88 64c8-4 22 0 30 14l14 40c-10 12-34 14-46 2z" fill="$f"/>'
      '<circle cx="86" cy="52" r="30" fill="$f"/>'
      '<rect x="30" y="58" width="52" height="34" rx="17" fill="$f"/>'
      '<path d="M30 76c0-10 6-14 16-14h30v30H46c-10 0-16-6-16-16z" fill="$cr"/>'
      '<circle cx="35" cy="66" r="7" fill="$_ink"/>'
      '<circle cx="70" cy="48" r="4.5" fill="$_ink"/><circle cx="71.6" cy="46.4" r="1.4" fill="#fff"/>'
      '<path d="M92 36c14-4 24 6 22 30-1 12-8 20-15 16-8-6-14-34-7-46z" fill="$d"/>'
      '<path d="M84 96c10 8 28 10 40 4l3 8c-14 8-34 6-46-4z" fill="#C8643B"/><circle cx="104" cy="108" r="4" fill="#F5C443" stroke="$_ink" stroke-width="1.2"/>'
      '$spots</svg>';
}

/// "Where's the problem?" (design 50): tap spots on the pet, say what you see, then see the result.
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
  bool _turned = false;

  String _label(String k) => kBodySpots.firstWhere((s) => s.$1 == k).$2;

  void _tapSpot(String k) {
    setState(() {
      if (!_areas.contains(k)) {
        _areas.add(k);
        _focus = k;
      } else if (_focus == k) {
        _remove(k, rebuild: false);
      } else {
        _focus = k;
      }
    });
  }

  void _remove(String k, {bool rebuild = true}) {
    void run() {
      _areas.remove(k);
      _signs.removeAll(kBodySigns[k]!.where((s) => !_areas.any((a) => kBodySigns[a]!.contains(s))));
      if (_focus == k) _focus = _areas.isEmpty ? null : _areas.last;
    }

    rebuild ? setState(run) : run();
  }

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
    final dog = pet == null || pet.species == 'dog';

    return PPSubPage(
      title: 'Body map',
      subtitle: 'About $name',
      gap: 0,
      bottom: PPGoButton('See result', onTap: _areas.isEmpty ? null : _go),
      children: [
        Text("Where's the problem?", style: PPText.d2.copyWith(color: c.ink)),
        const SizedBox(height: 6),
        Text(dog ? 'Tap the spot on $name. You can pick more than one.' : 'Tap where $name has a problem. You can pick more than one.', style: PPText.p.copyWith(color: c.ink2)),
        const SizedBox(height: 16),
        // The drawing is a dog; other pets get the same body areas as buttons with their own picture.
        if (!dog)
          PPCard(
            radius: 28,
            child: Column(children: [
              PetAvatar(spec: pet.avatar, photo: pet.photoPath, size: 96, background: petTint(pet.species, name: pet.name, chosen: pet.photoBg), animate: false, label: pet.name),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                for (final (key, label, _, _) in kBodySpots) PPChip(label, expand: false, showCheck: true, selected: _areas.contains(key), onTap: () => _tapSpot(key)),
              ]),
            ]),
          )
        else
          PPCard(
            radius: 28,
            padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
            child: Column(children: [
              LayoutBuilder(builder: (context, box) {
                final w = box.maxWidth;
                final k = w / 300;
                return SizedBox(
                  width: w,
                  height: 200 * k,
                  child: Transform.flip(
                    flipX: _turned,
                    child: Stack(clipBehavior: Clip.none, children: [
                      Positioned.fill(child: SvgPicture.string(bodyDogSvg(_areas.toSet()), fit: BoxFit.fill)),
                      for (final (key, label, x, y) in kBodySpots)
                        Positioned(
                          left: x * k - 22,
                          top: y * k - 22,
                          child: Semantics(
                            button: true,
                            selected: _areas.contains(key),
                            label: label,
                            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _tapSpot(key), child: const SizedBox(width: 44, height: 44)),
                          ),
                        ),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 6),
              SmallChip('Turn $name', icon: PPIcons.back, onTap: () => setState(() => _turned = !_turned)),
            ]),
          ),
        const SizedBox(height: 12),
        if (_areas.isEmpty)
          Text('Nothing picked yet', style: PPText.xs.copyWith(color: c.ink3))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in _areas) SmallChip(_label(a), selected: true, trailingIcon: PPIcons.x, onTap: () => _remove(a)),
          ]),
        if (_focus != null) ...[
          const SizedBox(height: 12),
          PPCard(
            key: ValueKey(_focus),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${_label(_focus!)} · what do you see?', style: PPText.h4.copyWith(color: c.ink)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in kBodySigns[_focus]!)
                  PPChip(s, expand: false, selected: _signs.contains(s), showCheck: true, onTap: () => setState(() => _signs.contains(s) ? _signs.remove(s) : _signs.add(s))),
              ]),
              Padding(padding: const EdgeInsets.fromLTRB(2, 18, 2, 8), child: Text('How long?', style: PPText.label.copyWith(color: c.ink2))),
              PPSegmented<String>(
                options: const [('Today', 'Today'), ('2–3 days', '2–3 days'), ('More than 3 days', 'Longer')],
                value: _dur,
                onChanged: (v) => setState(() => _dur = v),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        PPNotice("The check uses $name's species and age to judge how urgent it is.", kind: PPNoticeKind.sky, icon: PPIcons.info),
      ],
    );
  }
}
