import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';

/// What to look for in each photo area. Findings are worded so the symptom engine understands them.
const kScanChecklist = {
  'eye': ['Red eye', 'Yellow or green discharge', 'Cloudy eye', 'Squinting', 'Swollen eyelid', 'Third eyelid showing'],
  'ear': ['Dark ear wax', 'Red ear', 'Smelly ear', 'Swollen ear flap', 'Scratching ears', 'Head shaking'],
  'skin': ['Red rash', 'Hair loss', 'Flaky skin', 'Fleas or flea dirt', 'Lump on skin', 'Wet sore (hot spot)'],
  'mouth': ['Tartar on teeth', 'Red gums', 'Bad breath', 'Broken tooth', 'Drooling', 'Pale gums'],
  'wound': ['Small cut', 'Swelling', 'Pus or bad smell', 'Growing lump', 'Bleeding', 'Bite wound'],
  'paw': ['Cut paw pad', 'Broken nail', 'Swollen toe', 'Licking paws', 'Limping', 'Something stuck in paw'],
  'stool': ['Diarrhea', 'Blood in stool', 'Worms in stool', 'Vomiting', 'Mucus in stool', 'Black tarry stool'],
  'body': ['Overweight, ribs hard to feel', 'Ribs showing, weight loss', 'Swollen belly', 'Muscle loss', 'Lump on body'],
};

const _tips = {
  'eye': 'Good light, eye level, both eyes. Compare left and right.',
  'ear': 'Lift the flap gently. Look inside and smell it.',
  'skin': 'Part the fur against the grain. Check belly and armpits.',
  'mouth': 'Lift the lip at the side. Look at the back teeth and gum colour.',
  'wound': 'Put a coin next to it for size. Take another photo tomorrow.',
  'paw': 'Spread the toes. Check pads, nails and between toes.',
  'stool': 'Note colour, how firm, and anything unusual.',
  'body': 'Look from above and from the side. Feel the ribs.',
};

/// Photo check: take or pick a photo, then a guided checklist. No vision model, so no diagnosis from the photo.
class PhotoScanScreen extends StatefulWidget {
  const PhotoScanScreen({super.key});
  @override
  State<PhotoScanScreen> createState() => _PhotoScanScreenState();
}

class _PhotoScanScreenState extends State<PhotoScanScreen> {
  String _area = 'skin';
  Uint8List? _photo;
  final Set<String> _found = {};

  List<(String, String)> get _areas => ((AppContent.instance.raw['SCAN_AREAS'] as List?) ?? const [])
      .map((e) => ((e as List)[0] as String, (e[1] as String).replaceFirst(RegExp(r'^\S+\s'), '')))
      .toList();

  Future<void> _pick(ImageSource src) async {
    try {
      final f = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 85);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (mounted) setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) toastPP(context, src == ImageSource.camera ? 'Camera not available. Try choosing a photo.' : 'Could not open your photos.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final name = app.pets.active?.name ?? 'your pet';
    final list = kScanChecklist[_area] ?? const <String>[];

    return PPSubPage(
      title: 'Photo check',
      subtitle: 'About $name · AI checklist',
      bottom: PPButton(
        _found.isEmpty ? 'Tick what you see' : 'Check ${_found.length} ${_found.length == 1 ? 'sign' : 'signs'}',
        trailingIcon: PPIcons.arrow,
        onTap: _found.isEmpty ? null : () => Navigator.pushNamed(context, Routes.symptomCheck, arguments: _found.toList()),
      ),
      children: [
        Text('Where should we look?', style: PPText.display(26, height: 30, spacing: -.5, color: c.ink)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, l) in _areas)
            PPChip(l, expand: false, height: 38, selected: k == _area, onTap: () => setState(() {
                  _area = k;
                  _found.clear();
                })),
        ]),
        if (_photo == null)
          PPCard(
            child: Column(children: [
              PPIconBox(PPIcons.camera, background: c.skySoft, color: c.skyText, size: 56, iconSize: 26, radius: 18),
              const SizedBox(height: 10),
              Text(_tips[_area] ?? '', textAlign: TextAlign.center, style: PPText.text(15, height: 21, color: c.ink2)),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: PPButton('Take photo', kind: PPButtonKind.ai, height: 48, icon: PPIcons.camera, onTap: () => _pick(ImageSource.camera))),
                const SizedBox(width: 8),
                Expanded(child: PPButton('Choose', kind: PPButtonKind.outline, height: 48, icon: PPIcons.photo, onTap: () => _pick(ImageSource.gallery))),
              ]),
            ]),
          )
        else
          Stack(children: [
            ClipRRect(borderRadius: BorderRadius.circular(22), child: AspectRatio(aspectRatio: 4 / 3, child: Image.memory(_photo!, fit: BoxFit.cover, semanticLabel: 'Your photo'))),
            Positioned(
              right: 10,
              top: 10,
              child: PPIconButton(PPIcons.close, label: 'Remove photo', onTap: () => setState(() => _photo = null)),
            ),
          ]),
        PPAiNote(
          child: Text(_photo == null
              ? 'PawPilot cannot read photos. It gives you a checklist so you know what to look for. Photos stay on your phone.'
              : 'Look closely at your photo and tick what you see. PawPilot does not diagnose from photos.'),
        ),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('What do you see?', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, box) {
              final w = (box.maxWidth - 8) / 2;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final f in list)
                  SizedBox(width: w, child: PPChip(f, height: 46, selected: _found.contains(f), showCheck: true, onTap: () => setState(() => _found.contains(f) ? _found.remove(f) : _found.add(f)))),
              ]);
            }),
            const SizedBox(height: 10),
            Text('All looks normal? Great. Take another photo in a few days to compare.', style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
      ],
    );
  }
}
