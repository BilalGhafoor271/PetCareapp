// Pet portrait from photo · web test lab (not part of the app build).
//   flutter run -d chrome -t lib/lab/portrait_lab.dart
// Upload a pet photo: the pet is cut out (MediaPipe in this lab; Apple Vision / ML Kit on phones),
// then PetPortrait redraws that exact pet as a cartoon, painted or photo sticker.
// Gallery: add ?photos=samples/a.jpg,samples/b.jpg to the address.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../core/theme/theme.dart';
import '../core/widgets/widgets.dart';
import '../engine/pet_portrait.dart';

void main() => runApp(MaterialApp(debugShowCheckedModeBanner: false, title: 'Petlee · Pet portrait', theme: buildTheme(PPColors.light), home: const PortraitLab()));

@JS('petleeCut')
external JSPromise<JSString> _petleeCut(JSString dataUrl);

const _scripts = [
  'https://cdn.jsdelivr.net/npm/@tensorflow/tfjs@4.22.0/dist/tf.min.js',
  'https://cdn.jsdelivr.net/npm/@tensorflow-models/coco-ssd@2.2.3/dist/coco-ssd.min.js',
];

/// Finds the pet (COCO-SSD box), then cuts it out with MediaPipe's "magic touch" segmenter by tapping a few
/// points inside the box, and keeps the cut-outs that stay inside the box. Returns the upright photo and the mask.
const _helper = r'''
window.petleeCutModels = null;
window.petleeCut = async function (url) {
  const V = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14';
  if (!window.petleeCutModels) {
    const mp = await import(V + '/vision_bundle.mjs');
    const files = await mp.FilesetResolver.forVisionTasks(V + '/wasm');
    const seg = await mp.InteractiveSegmenter.createFromOptions(files, {
      baseOptions: { modelAssetPath: 'https://storage.googleapis.com/mediapipe-models/interactive_segmenter/magic_touch/float32/1/magic_touch.tflite' },
      outputCategoryMask: false, outputConfidenceMasks: true,
    });
    window.petleeCutModels = [await cocoSsd.load(), seg];
  }
  const [coco, seg] = window.petleeCutModels;
  const img = new Image(); img.src = url; await img.decode();
  const k = Math.min(1, 720 / Math.max(img.naturalWidth, img.naturalHeight));
  const W = Math.round(img.naturalWidth * k), H = Math.round(img.naturalHeight * k);
  const c = document.createElement('canvas'); c.width = W; c.height = H;
  c.getContext('2d').drawImage(img, 0, 0, W, H);
  const animals = ['dog', 'cat', 'bird', 'teddy bear', 'sheep', 'horse', 'cow', 'bear'];
  const dets = (await coco.detect(c, 10)).filter(d => animals.includes(d.class));
  dets.sort((a, b) => b.bbox[2] * b.bbox[3] * b.score - a.bbox[2] * a.bbox[3] * a.score);
  const [bx, by, bw, bh] = dets.length ? dets[0].bbox : [W * .15, H * .1, W * .7, H * .85];
  const pts = [[.5, .5], [.5, .35], [.35, .55], [.65, .55], [.5, .7]].map(([u, v]) => [bx + u * bw, by + v * bh]);
  const acc = new Float32Array(W * H);
  let used = 0, best = null, bestScore = -1;
  for (const [px, py] of pts) {
    const res = seg.segment(c, { keypoint: { x: px / W, y: py / H } });
    const masks = res.confidenceMasks;
    // pick the channel that is high where we tapped
    let arr = null, mw = 0, mh = 0;
    for (const m of masks) {
      const a = m.getAsFloat32Array();
      const v = a[Math.floor(py * m.height / H) * m.width + Math.floor(px * m.width / W)];
      if (arr === null || v > 0.5) { arr = a; mw = m.width; mh = m.height; }
    }
    res.close();
    // score: share of the cut-out inside the (slightly bigger) box, and how much of the box it fills
    const ex = bw * .08, ey = bh * .08;
    let inside = 0, total = 0;
    const full = new Float32Array(W * H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const v = arr[Math.floor(y * mh / H) * mw + Math.floor(x * mw / W)];
      full[y * W + x] = v;
      if (v < .5) continue;
      total++;
      if (x >= bx - ex && x <= bx + bw + ex && y >= by - ey && y <= by + bh + ey) inside++;
    }
    const fill = inside / (bw * bh), within = total ? inside / total : 0;
    const score = within * Math.min(1, fill / .35);
    if (score > bestScore) { bestScore = score; best = full; }
    if (within > .92 && fill > .12) { used++; for (let i = 0; i < W * H; i++) if (full[i] > acc[i]) acc[i] = full[i]; }
  }
  const pick = used ? acc : best;
  // the pet is inside its box: drop anything the cut-out grabbed well outside it
  const ex2 = bw * .06, ey2 = bh * .06;
  const alpha = new Uint8Array(W * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x;
    const inBox = !dets.length || (x >= bx - ex2 && x <= bx + bw + ex2 && y >= by - ey2 && y <= by + bh + ey2);
    alpha[i] = inBox ? Math.max(0, Math.min(255, Math.round(pick[i] * 255))) : 0;
  }
  let s = ''; for (let i = 0; i < alpha.length; i += 32768) s += String.fromCharCode.apply(null, alpha.subarray(i, i + 32768));
  const out = JSON.stringify({ w: W, h: H, png: c.toDataURL('image/png'), alpha: btoa(s), found: dets.length > 0, taps: used });
  (window.petleeCuts = window.petleeCuts || []).push(out); // lets a test script read the masks back
  return out;
};
''';

Future<void> _loadScript(String src) {
  final el = web.document.createElement('script') as web.HTMLScriptElement;
  final f = Future.any([
    web.EventStreamProviders.loadEvent.forTarget(el).first.then((_) {}),
    web.EventStreamProviders.errorEvent.forTarget(el).first.then((_) => throw 'Could not load $src'),
  ]);
  el.src = src;
  web.document.head!.append(el);
  return f;
}

Future<ui.Image> _toImage(Uint8List rgba, int w, int h) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

class _Result {
  _Result(this.photo, this.portraits, this.ms, this.note);
  final Uint8List photo;
  final Map<String, ui.Image?> portraits; // style → picture (null: no pet found)
  final int ms;
  final String note;
}

class PortraitLab extends StatefulWidget {
  const PortraitLab({super.key});
  @override
  State<PortraitLab> createState() => _PortraitLabState();
}

class _PortraitLabState extends State<PortraitLab> {
  String _status = 'Loading the cut-out model…';
  bool _ready = false, _busy = false;
  final List<(String, _Result)> _results = [];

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
      web.document.head!.append(web.document.createElement('script') as web.HTMLScriptElement..text = _helper);
      setState(() {
        _ready = true;
        _status = 'Ready. Upload a photo of your pet.';
      });
      final list = Uri.base.queryParameters['photos'];
      if (list != null && list.isNotEmpty) {
        for (final u in list.split(',')) {
          setState(() => _status = 'Gallery: ${_results.length + 1} of ${list.split(',').length}…');
          try {
            final r = await _run(await XFile(u).readAsBytes(), _mime(u));
            setState(() => _results.add((u.split('/').last, r)));
          } catch (e) {
            setState(() => _status = 'Could not read $u: $e');
          }
        }
        setState(() => _status = 'Gallery done: ${_results.length} photos.');
        web.document.title = 'done';
      }
    } catch (e) {
      setState(() => _status = 'The cut-out model could not load (this lab needs internet once to download it): $e');
    }
  }

  static String _mime(String name) {
    final n = name.toLowerCase();
    return n.endsWith('.png') ? 'image/png' : (n.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
  }

  Future<_Result> _run(Uint8List bytes, String mime) async {
    final sw = Stopwatch()..start();
    final json = jsonDecode((await _petleeCut('data:$mime;base64,${base64Encode(bytes)}'.toJS).toDart).toDart) as Map<String, dynamic>;
    final w = json['w'] as int, h = json['h'] as int;
    final upright = base64Decode((json['png'] as String).split(',').last);
    final alpha = base64Decode(json['alpha'] as String);
    final img = (await (await ui.instantiateImageCodec(upright)).getNextFrame()).image;
    final rgba = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final portraits = <String, ui.Image?>{};
    for (final (style, _) in PetPortrait.styles) {
      final out = PetPortrait.render(rgba, w, h, alpha, style: style, size: 512);
      portraits[style] = out == null ? null : await _toImage(out, 512, 512);
    }
    sw.stop();
    final note = json['found'] == true ? 'Found the pet · ${json['taps']} cut-out taps' : 'No animal found by the detector: cut out from the middle of the photo';
    return _Result(upright, portraits, sw.elapsedMilliseconds, note);
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.xFile.readAsBytes();
    setState(() {
      _busy = true;
      _status = 'Cutting out your pet… (the first photo takes a few seconds)';
    });
    try {
      final r = await _run(bytes, _mime(f.name));
      setState(() {
        _results.insert(0, (f.name, r));
        _status = 'Done in ${(r.ms / 1000).toStringAsFixed(1)} s.';
      });
    } catch (e) {
      setState(() => _status = 'Something went wrong: $e');
    } finally {
      setState(() => _busy = false);
    }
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
              Text('Pet portrait from photo', style: PPText.display(34, color: c.ink)),
              const SizedBox(width: 12),
              PPBadge('Test lab', background: c.tanSoft, color: c.tanText),
              const Spacer(),
              SizedBox(width: 220, child: PPButton(_busy ? 'Working…' : 'Upload a pet photo', icon: PPIcons.photo, onTap: _busy || !_ready ? null : _pick)),
            ]),
            const SizedBox(height: 8),
            Text(_status, style: PPText.body.copyWith(color: c.ink2)),
            const SizedBox(height: 24),
            if (_results.isEmpty)
              PPCard(radius: 24, padding: const EdgeInsets.all(40), child: Text('Tip: one pet, whole body or face in view, works best.', style: PPText.body.copyWith(color: c.muted)))
            else
              for (final (name, r) in _results) Padding(padding: const EdgeInsets.only(bottom: 18), child: _row(c, name, r)),
          ],
        ),
      ),
    );
  }

  Widget _row(PPColors c, String name, _Result r) {
    const tile = 210.0;
    Widget frame(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: tile, height: tile, child: child),
          const SizedBox(height: 6),
          Text(label, style: PPText.caption.copyWith(color: c.muted)),
        ]);
    return PPCard(
      radius: 22,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$name · ${r.note} · ${(r.ms / 1000).toStringAsFixed(1)} s', style: PPText.caption.copyWith(color: c.ink2)),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 16, children: [
          frame('Your photo', ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(r.photo, fit: BoxFit.cover))),
          for (final (style, label) in PetPortrait.styles)
            frame(
              label,
              r.portraits[style] == null
                  ? Center(child: Text('No pet found', style: PPText.caption.copyWith(color: c.muted)))
                  : Container(
                      decoration: BoxDecoration(color: const Color(0xFFFFF1E2), borderRadius: BorderRadius.circular(14)),
                      child: RawImage(image: r.portraits[style], fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                    ),
            ),
          // how it would look as the round avatar in the app
          frame(
            'In the app',
            Center(
              child: r.portraits['cartoon'] == null
                  ? const SizedBox()
                  : Container(
                      width: 150,
                      height: 150,
                      decoration: const BoxDecoration(color: Color(0xFFDDE7CF), shape: BoxShape.circle),
                      clipBehavior: Clip.antiAlias,
                      child: RawImage(image: r.portraits['cartoon'], fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                    ),
            ),
          ),
        ]),
      ]),
    );
  }
}
