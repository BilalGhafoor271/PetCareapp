// Avatar from photo · web test lab (not part of the app build).
//   flutter run -d chrome -t lib/lab/avatar_lab.dart
// Upload a pet photo: a detector finds the pet and guesses the breed (TensorFlow.js in this lab;
// Apple Vision / ML Kit on phones), then PhotoAvatar picks fur colour, markings and ears.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../core/avatar/avatar_spec.dart';
import '../core/avatar/pet_avatar.dart';
import '../core/theme/theme.dart';
import '../core/widgets/widgets.dart';
import '../engine/photo_avatar.dart';

void main() => runApp(MaterialApp(debugShowCheckedModeBanner: false, title: 'Petlee · Avatar from photo', theme: buildTheme(PPColors.light), home: const AvatarLab()));

@JS('petleeDetect')
external JSPromise<JSString> _petleeDetect(JSString dataUrl);

const _scripts = [
  'https://cdn.jsdelivr.net/npm/@tensorflow/tfjs@4.22.0/dist/tf.min.js',
  'https://cdn.jsdelivr.net/npm/@tensorflow-models/coco-ssd@2.2.3/dist/coco-ssd.min.js',
  'https://cdn.jsdelivr.net/npm/@tensorflow-models/mobilenet@2.1.1/dist/mobilenet.min.js',
];

/// Finds the biggest animal (COCO-SSD), classifies the crop (MobileNet: breeds), and returns the
/// photo upright and resized, so the Dart side reads exactly the pixels the box refers to.
const _helper = r'''
window.petleeModels = null;
window.petleeDetect = async function (url) {
  if (!window.petleeModels) {
    window.petleeModels = await Promise.all([cocoSsd.load(), mobilenet.load({ version: 2, alpha: 1.0 })]);
  }
  const [coco, net] = window.petleeModels;
  const img = new Image(); img.src = url; await img.decode();
  const k = Math.min(1, 720 / Math.max(img.naturalWidth, img.naturalHeight));
  const W = Math.round(img.naturalWidth * k), H = Math.round(img.naturalHeight * k);
  const c = document.createElement('canvas'); c.width = W; c.height = H;
  c.getContext('2d').drawImage(img, 0, 0, W, H);
  const animals = ['dog', 'cat', 'bird', 'teddy bear', 'sheep', 'horse', 'cow', 'bear'];
  const dets = (await coco.detect(c, 10)).filter(d => animals.includes(d.class));
  dets.sort((a, b) => b.bbox[2] * b.bbox[3] * b.score - a.bbox[2] * a.bbox[3] * a.score);
  let box = null, crop = c;
  if (dets.length) {
    const [x, y, w, h] = dets[0].bbox;
    box = [x / W, y / H, (x + w) / W, (y + h) / H];
    crop = document.createElement('canvas'); crop.width = Math.max(1, w); crop.height = Math.max(1, h);
    crop.getContext('2d').drawImage(c, x, y, w, h, 0, 0, w, h);
  }
  const cls = await net.classify(crop, 5);
  const labels = cls.map(r => [r.className, r.probability]);
  if (dets.length) labels.unshift([dets[0].class, dets[0].score]);
  return JSON.stringify({ box, labels, png: c.toDataURL('image/png') });
};
''';

Future<void> _loadScript(String src) {
  final done = web.document.createElement('script') as web.HTMLScriptElement;
  final f = Future<void>(() async {
    final c = web.EventStreamProviders.loadEvent.forTarget(done).first;
    final e = web.EventStreamProviders.errorEvent.forTarget(done).first.then((_) => throw 'Could not load $src');
    await Future.any([c, e]);
  });
  done.src = src;
  web.document.head!.append(done);
  return f;
}

class _Run {
  _Run(this.photo, this.box, this.labels, this.result, this.ms);
  final Uint8List photo;
  final (double, double, double, double)? box;
  final List<(String, double)> labels;
  final PhotoAvatarResult result;
  final int ms;
}

class AvatarLab extends StatefulWidget {
  const AvatarLab({super.key});
  @override
  State<AvatarLab> createState() => _AvatarLabState();
}

class _AvatarLabState extends State<AvatarLab> {
  String _status = 'Loading the pet detector…';
  bool _ready = false, _busy = false;
  Uint8List? _photo;
  (double, double, double, double)? _box;
  List<(String, double)> _labels = [];
  PhotoAvatarResult? _result;
  AvatarSpec? _spec; // result with the user's changes
  int _ms = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      for (final s in _scripts) {
        await _loadScript(s);
      }
      final h = web.document.createElement('script') as web.HTMLScriptElement..text = _helper;
      web.document.head!.append(h);
      setState(() {
        _ready = true;
        _status = 'Ready. Upload a photo of a dog, cat, rabbit, guinea pig or hamster.';
      });
      final list = Uri.base.queryParameters['photos'];
      if (list != null && list.isNotEmpty) await _runGallery(list.split(','));
    } catch (e) {
      setState(() => _status = 'The detector could not load (are you online?). Colours still work; pick the species yourself.');
    }
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final bytes = await files.first.xFile.readAsBytes();
    setState(() {
      _busy = true;
      _status = _ready ? 'Finding your pet… (the first photo takes a few seconds)' : 'Reading colours…';
    });
    final run = await _run(bytes, _mime(files.first.name));
    setState(() {
      _busy = false;
      _photo = run.photo;
      _box = run.box;
      _labels = run.labels;
      _result = run.result;
      _spec = run.result.spec;
      _ms = run.ms;
      _status = run.box == null && _ready ? 'No animal found by the detector. Colours are from the middle of the photo.' : 'Done in ${(_ms / 1000).toStringAsFixed(1)} s.';
    });
  }

  static String _mime(String name) {
    final n = name.toLowerCase();
    return n.endsWith('.png') ? 'image/png' : (n.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
  }

  /// Detector (if loaded) → upright pixels → PhotoAvatar.
  Future<_Run> _run(Uint8List bytes, String mime) async {
    final sw = Stopwatch()..start();
    var upright = bytes;
    (double, double, double, double)? box;
    var labels = <(String, double)>[];
    if (_ready) {
      try {
        final json = jsonDecode((await _petleeDetect('data:$mime;base64,${base64Encode(bytes)}'.toJS).toDart).toDart) as Map<String, dynamic>;
        final b = json['box'] as List?;
        if (b != null) box = ((b[0] as num).toDouble(), (b[1] as num).toDouble(), (b[2] as num).toDouble(), (b[3] as num).toDouble());
        labels = [for (final l in (json['labels'] as List)) ((l as List)[0] as String, (l[1] as num).toDouble())];
        upright = base64Decode((json['png'] as String).split(',').last);
      } catch (e) {
        _status = 'Detector error: $e';
      }
    }
    final codec = await ui.instantiateImageCodec(upright);
    final img = (await codec.getNextFrame()).image;
    final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final r = PhotoAvatar.analyze(data, img.width, img.height, detection: PetDetection(box: box, labels: labels));
    sw.stop();
    return _Run(upright, box, labels, r, sw.elapsedMilliseconds);
  }

  // ---------------------------------------------------------------- gallery: ?photos=a.jpg,b.jpg
  final List<(String, _Run)> _gallery = [];

  Future<void> _runGallery(List<String> urls) async {
    for (final u in urls) {
      setState(() => _status = 'Gallery: ${_gallery.length + 1} of ${urls.length}…');
      try {
        final bytes = await XFile(u).readAsBytes();
        final run = await _run(bytes, _mime(u));
        setState(() => _gallery.add((u.split('/').last, run)));
      } catch (e) {
        setState(() => _status = 'Could not read $u: $e');
      }
    }
    setState(() => _status = 'Gallery done: ${_gallery.length} photos.');
    web.document.documentElement!.setAttribute('data-det', jsonEncode({
      for (final (n, r) in _gallery) n: {'box': r.box == null ? null : [r.box!.$1, r.box!.$2, r.box!.$3, r.box!.$4], 'labels': [for (final l in r.labels) [l.$1, l.$2]]}
    }));
    web.document.title = 'done';
  }

  void _setSpecies(String s) {
    final r = _result;
    if (r == null || _spec == null) return;
    final (ears, _, _) = PhotoAvatar.earsFor(s, r.breed);
    final base = AvatarSpec.forSpecies(s);
    setState(() => _spec = base.copyWith(fur: _spec!.fur, pattern: _spec!.pattern, ears: ears));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(28),
          children: [
            Row(children: [
              Text('Avatar from photo', style: PPText.display(34, color: c.ink)),
              const SizedBox(width: 12),
              PPBadge('Test lab', background: c.tanSoft, color: c.tanText),
              const Spacer(),
              SizedBox(width: 220, child: PPButton(_busy ? 'Working…' : 'Upload a pet photo', icon: PPIcons.photo, onTap: _busy ? null : _pick)),
            ]),
            const SizedBox(height: 8),
            Text(_status, style: PPText.body.copyWith(color: c.ink2)),
            const SizedBox(height: 24),
            if (_gallery.isNotEmpty)
              Wrap(spacing: 16, runSpacing: 16, children: [for (final (name, run) in _gallery) _galleryCard(c, name, run)])
            else if (_result == null)
              PPCard(radius: 24, padding: const EdgeInsets.all(40), child: Text('Tip: a clear photo of one pet, facing the camera, works best.', style: PPText.body.copyWith(color: c.muted)))
            else
              Wrap(spacing: 24, runSpacing: 24, crossAxisAlignment: WrapCrossAlignment.start, children: [
                _photoCard(c),
                _avatarCard(c),
                _detailsCard(c),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _galleryCard(PPColors c, String name, _Run run) {
    final r = run.result;
    final s = r.spec;
    String pct(String k) => '${((r.confidence[k] ?? 0) * 100).round()}%';
    return SizedBox(
      width: 460,
      child: PPCard(
        radius: 20,
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 170,
              child: Stack(children: [
                Image.memory(run.photo, width: 170, fit: BoxFit.fitWidth),
                if (run.box != null)
                  Positioned.fill(child: LayoutBuilder(builder: (_, sz) {
                    final b = run.box!;
                    return Stack(children: [
                      Positioned(left: b.$1 * sz.maxWidth, top: b.$2 * sz.maxHeight, width: (b.$3 - b.$1) * sz.maxWidth, height: (b.$4 - b.$2) * sz.maxHeight,
                          child: Container(decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFF8A3D), width: 2)))),
                    ]);
                  })),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          PetAvatar(spec: s, size: 120, background: '#FFF4E8', animate: false),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${r.appSpecies}${r.breed == null ? '' : ' · ${r.breed}'}', style: PPText.label.copyWith(color: c.ink), maxLines: 2),
              Text('species ${pct('species')}', style: PPText.caption.copyWith(color: c.muted)),
              const SizedBox(height: 4),
              Row(children: [Container(width: 14, height: 14, decoration: BoxDecoration(color: hexColor(s.fur), shape: BoxShape.circle)), const SizedBox(width: 4), Text('${r.furName} ${pct('fur')}', style: PPText.caption.copyWith(color: c.ink2))]),
              Text('${_label(AvatarSpec.patternOptions, s.pattern)} ${pct('pattern')}', style: PPText.caption.copyWith(color: c.ink2)),
              Text('${_label(AvatarSpec.earOptions, s.effectiveEars)} ears ${pct('ears')}', style: PPText.caption.copyWith(color: c.ink2)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _photoCard(PPColors c) => SizedBox(
        width: 420,
        child: PPCard(
          radius: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Your photo', style: PPText.section.copyWith(color: c.ink)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(children: [
                Image.memory(_photo!, width: 388, fit: BoxFit.fitWidth),
                if (_box != null)
                  Positioned.fill(
                    child: LayoutBuilder(builder: (_, s) {
                      final b = _box!;
                      return Stack(children: [
                        Positioned(
                          left: b.$1 * s.maxWidth,
                          top: b.$2 * s.maxHeight,
                          width: (b.$3 - b.$1) * s.maxWidth,
                          height: (b.$4 - b.$2) * s.maxHeight,
                          child: Container(decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFF8A3D), width: 3), borderRadius: BorderRadius.circular(10))),
                        ),
                      ]);
                    }),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Text('Colours on your pet', style: PPText.label.copyWith(color: c.ink)),
            const SizedBox(height: 8),
            Row(children: [
              for (final col in _result!.colours.take(5))
                Expanded(
                  flex: (col.share * 100).round().clamp(4, 100),
                  child: Container(height: 34, color: hexColor(col.hex), alignment: Alignment.center, child: col.share > .12 ? Text('${(col.share * 100).round()}%', style: PPText.caption.copyWith(color: col.lightness > 60 ? Colors.black87 : Colors.white)) : null),
                ),
            ]),
            const SizedBox(height: 14),
            Text('Detector says', style: PPText.label.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            if (_labels.isEmpty) Text('Nothing (no detector).', style: PPText.caption.copyWith(color: c.muted)),
            for (final (l, p) in _labels.take(6)) Text('${(p * 100).round()}%  $l', style: PPText.caption.copyWith(color: c.ink2)),
          ]),
        ),
      );

  Widget _avatarCard(PPColors c) => SizedBox(
        width: 380,
        child: PPCard(
          radius: 24,
          child: Column(children: [
            Align(alignment: Alignment.centerLeft, child: Text('Petlee avatar', style: PPText.section.copyWith(color: c.ink))),
            const SizedBox(height: 16),
            PetAvatar(spec: _spec!, size: 300, background: '#FFF4E8'),
            const SizedBox(height: 16),
            Text('${_result!.furName} · ${_label(AvatarSpec.patternOptions, _spec!.pattern)} · ${_label(AvatarSpec.earOptions, _spec!.effectiveEars)} ears', style: PPText.bodyStrong.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text(_spec!.fur, style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
      );

  static String _label(List<(String, String)> opts, String v) => opts.firstWhere((o) => o.$1 == v, orElse: () => (v, v)).$2;

  Widget _detailsCard(PPColors c) {
    final r = _result!;
    Widget field(String key, String title, Widget chips) {
      final conf = r.confidence[key] ?? 0;
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(title, style: PPText.bodyStrong.copyWith(color: c.ink))),
            Text(conf >= .7 ? 'Sure' : (conf >= .5 ? 'Fairly sure' : 'Please check'), style: PPText.caption.copyWith(color: conf >= .7 ? c.leaf : (conf >= .5 ? c.tanText : c.redText))),
          ]),
          const SizedBox(height: 4),
          PPProgressBar(value: conf, color: conf >= .7 ? c.leaf : (conf >= .5 ? c.tan : c.red), height: 5),
          const SizedBox(height: 4),
          Text(r.why[key] ?? '', style: PPText.caption.copyWith(color: c.muted)),
          const SizedBox(height: 8),
          chips,
        ]),
      );
    }

    Wrap chips(List<(String, String)> opts, String value, void Function(String) on) => Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (k, l) in opts) PPChip(l, expand: false, selected: value == k, onTap: () => on(k)),
        ]);

    final s = _spec!;
    final speciesNow = s.species == 'rabbit' && s.ears == 'round' ? (r.appSpecies == 'hamster' ? 'hamster' : 'guinea') : s.species;
    return SizedBox(
      width: 440,
      child: PPCard(
        radius: 24,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('What we found', style: PPText.section.copyWith(color: c.ink)),
          const SizedBox(height: 12),
          field('species', 'Species', chips(const [('dog', 'Dog'), ('cat', 'Cat'), ('rabbit', 'Rabbit'), ('guinea', 'Guinea pig'), ('hamster', 'Hamster')], speciesNow, _setSpecies)),
          field(
            'fur',
            'Fur colour',
            Wrap(spacing: 8, runSpacing: 8, children: [
              _swatch(r.spec.fur, 'From photo', s.fur == r.spec.fur, () => setState(() => _spec = s.copyWith(fur: r.spec.fur))),
              for (final (hex, name) in AvatarSpec.furs) _swatch(hex, name, s.fur == hex, () => setState(() => _spec = s.copyWith(fur: hex))),
            ]),
          ),
          field('pattern', 'Markings', chips(AvatarSpec.patternOptions, s.pattern, (v) => setState(() => _spec = s.copyWith(pattern: v)))),
          field('ears', 'Ears', chips(AvatarSpec.earOptions, s.effectiveEars, (v) => setState(() => _spec = s.copyWith(ears: v)))),
          const SizedBox(height: 4),
          Text('Saved look', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 4),
          SelectableText(jsonEncode(s.toJson()), style: PPText.caption.copyWith(color: c.ink2, fontFamily: 'monospace')),
        ]),
      ),
    );
  }

  Widget _swatch(String hex, String name, bool on, VoidCallback tap) => Tooltip(
        message: name,
        child: GestureDetector(
          onTap: tap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: hexColor(hex), shape: BoxShape.circle, border: Border.all(color: on ? const Color(0xFFFF8A3D) : const Color(0x22000000), width: on ? 3 : 1)),
          ),
        ),
      );
}
