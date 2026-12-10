import 'dart:math' as math;
import 'dart:typed_data';

import '../core/avatar/avatar_spec.dart';

/// What a pet detector found in the photo (Apple Vision / ML Kit on phones, TensorFlow.js in the web lab).
class PetDetection {
  const PetDetection({this.box, this.labels = const []});

  /// Where the pet is, as fractions of the image (left, top, right, bottom). Null = unknown.
  final (double, double, double, double)? box;

  /// Things the detector thinks it sees, best first, e.g. ('golden retriever', 0.82), ('cat', 0.9).
  final List<(String, double)> labels;
}

/// One colour found on the pet.
class FurColour {
  const FurColour(this.hex, this.share, this.lightness);
  final String hex;
  final double share; // 0..1 of the pet's pixels
  final double lightness; // CIE L*, 0..100
}

/// The avatar chosen from a photo, with how sure we are about each choice.
class PhotoAvatarResult {
  const PhotoAvatarResult({required this.spec, required this.appSpecies, required this.colours, required this.confidence, required this.why, this.breed, this.mask, this.maskWidth = 0});

  final AvatarSpec spec;

  /// App species: dog, cat, rabbit, guinea, hamster.
  final String appSpecies;

  /// Colours on the pet, biggest first.
  final List<FurColour> colours;

  /// 0..1 per field: species, fur, pattern, ears.
  final Map<String, double> confidence;

  /// A short plain reason per field, for the user.
  final Map<String, String> why;
  final String? breed;

  /// Which pixels were read as the pet (1) on a small grid, maskWidth wide; for the test lab.
  final Uint8List? mask;
  final int maskWidth;

  /// Name of the closest studio swatch ("Golden", "Charcoal"…), for the label under the colour.
  String get furName {
    var best = AvatarSpec.furs.first;
    var bestD = double.infinity;
    final f = _Lab.fromHex(spec.fur);
    for (final s in AvatarSpec.furs) {
      final d = f.dist(_Lab.fromHex(s.$1));
      if (d < bestD) {
        bestD = d;
        best = s;
      }
    }
    return best.$2;
  }
}

/// Makes an avatar look like the pet in a photo, fully on the device:
/// species from the detector, fur colour and markings from the pixels, ears from the breed.
class PhotoAvatar {
  PhotoAvatar._();

  /// [rgba] is the photo as 8-bit RGBA, [width] × [height]. With [cutout] the photo is a see-through
  /// cut-out of the pet (Apple Vision / ML Kit), and its opaque pixels are exactly the pet.
  static PhotoAvatarResult analyze(Uint8List rgba, int width, int height, {PetDetection detection = const PetDetection(), bool cutout = false}) {
    // ---- species and breed
    final (appSpecies, speciesConf, breed) = speciesFrom(detection.labels);

    // ---- pixels: small copy, pet area and background
    final step = math.max(1, (math.max(width, height) / 180).ceil());
    final gw = width ~/ step, gh = height ~/ step;
    final box = cutout ? (0.0, 0.0, 1.0, 1.0) : detection.box ?? (.15, .1, .85, .95);
    final bx0 = (box.$1 * gw).floor().clamp(0, gw - 1), by0 = (box.$2 * gh).floor().clamp(0, gh - 1);
    final bx1 = (box.$3 * gw).ceil().clamp(bx0 + 1, gw), by1 = (box.$4 * gh).ceil().clamp(by0 + 1, gh);

    _Lab px(int gx, int gy) {
      final i = ((gy * step) * width + gx * step) * 4;
      return _Lab.fromRgb(rgba[i], rgba[i + 1], rgba[i + 2]);
    }

    // Background model: colours outside the pet box (or the image edge when the box fills the photo).
    final bg = <_Lab>[];
    final hasOutside = !cutout && detection.box != null && (bx1 - bx0) * (by1 - by0) < gw * gh * .8;
    for (var y = 0; y < gh; y++) {
      for (var x = 0; x < gw; x++) {
        final inside = x >= bx0 && x < bx1 && y >= by0 && y < by1;
        final edge = x < gw * .06 || x >= gw * .94 || y < gh * .05 || y >= gh * .97;
        if (hasOutside ? !inside : edge) bg.add(px(x, y));
      }
    }
    final bgCentres = cutout || bg.length < 20 ? <_Cluster>[] : _kmeans(bg, List.filled(bg.length, 1.0), 4).where((c) => c.weight > .05).toList();

    // Background inside the box: background-looking pixels joined to the box edge (flood fill).
    // A pet the same colour as the floor in the middle of the photo is kept because it is not joined to the edge
    // through background-looking pixels alone.
    final bw = bx1 - bx0, bh = by1 - by0;
    final isBg = List<bool>.filled(bw * bh, false);
    if (bgCentres.isNotEmpty) {
      // Pet model: the middle of the box, minus colours that are clearly background.
      final cxb = bw / 2, cyb = bh / 2;
      final mid = <_Lab>[];
      for (var y = 0; y < bh; y++) {
        for (var x = 0; x < bw; x++) {
          final dx = (x - cxb) / cxb, dy = (y - cyb) / cyb;
          if (dx * dx + dy * dy > .16) continue;
          final p = px(bx0 + x, by0 + y);
          if (bgCentres.any((c) => c.weight > .15 && c.centre.dist(p) < 8)) continue;
          mid.add(p);
        }
      }
      final fgCentres = mid.length < 10 ? <_Cluster>[] : _kmeans(mid, List.filled(mid.length, 1.0), 4).where((c) => c.weight > .04).toList();
      double near(List<_Cluster> cs, _Lab p) => cs.isEmpty ? 999 : cs.map((c) => c.centre.dist(p)).reduce(math.min);
      final like = List<bool>.generate(bw * bh, (i) {
        final p = px(bx0 + i % bw, by0 + i ~/ bw);
        final dB = near(bgCentres, p);
        return dB < 18 && dB < near(fgCentres, p) - 1;
      });
      final stack = <int>[];
      for (var i = 0; i < bw * bh; i++) {
        final x = i % bw, y = i ~/ bw;
        if ((x == 0 || y == 0 || x == bw - 1 || y == bh - 1) && like[i]) {
          isBg[i] = true;
          stack.add(i);
        }
      }
      while (stack.isNotEmpty) {
        final i = stack.removeLast();
        final x = i % bw, y = i ~/ bw;
        for (final j in [if (x > 0) i - 1, if (x < bw - 1) i + 1, if (y > 0) i - bw, if (y < bh - 1) i + bw]) {
          if (!isBg[j] && like[j]) {
            isBg[j] = true;
            stack.add(j);
          }
        }
      }
    }

    // Pet pixels: inside the box, weighted toward the middle, without the joined background.
    final pts = <_Lab>[], wts = <double>[], at = <(int, int)>[];
    final cxm = (bx0 + bx1) / 2, cym = (by0 + by1) / 2, rx = (bx1 - bx0) / 2, ry = (by1 - by0) / 2;
    for (var pass = 0; pass < 2 && pts.length < bw * bh * .12; pass++) {
      pts.clear();
      wts.clear();
      at.clear();
      for (var y = by0; y < by1; y++) {
        for (var x = bx0; x < bx1; x++) {
          final dx = (x - cxm) / rx, dy = (y - cym) / ry;
          final r = dx * dx + dy * dy;
          if (cutout) {
            if (rgba[((y * step) * width + x * step) * 4 + 3] < 200) continue; // see-through: not the pet
          } else if (r > 1.1) {
            continue; // corners of the box are mostly background
          }
          if (pass == 0 && isBg[(y - by0) * bw + (x - bx0)]) continue; // second pass: pet looks like the background, keep all
          pts.add(px(x, y));
          wts.add(1.25 - .6 * r);
          at.add((x, y));
        }
      }
    }
    final fp = pts, fw = wts, fa = at;

    // ---- fur colours
    var clusters = _kmeans(fp, fw, 5);
    clusters = _merge(clusters, 12);
    clusters = _mergeShades(clusters);
    // Ignore tiny dark bits (eyes, nose) unless the pet is mostly dark.
    final main = clusters.first;
    final colours = [for (final c in clusters) FurColour(c.centre.toHex(), c.weight, c.centre.l)];

    // The avatar reads better a little brighter and cleaner than a shaded photo.
    final fur = _furOf(main, fp, cutout: cutout).cartoon(upTo: cutout ? 40 : 28).toHex();
    final furConf = (main.weight * 1.2).clamp(.35, .95).toDouble();

    // ---- markings
    _Cluster? second;
    for (final c in clusters.skip(1)) {
      final darker = c.centre.l < main.centre.l;
      // Small darker marks count (eye patches are small); shadows are only a little darker, so they need more contrast.
      if (c.weight >= (darker ? .08 : .1) && c.centre.dist(main.centre) > (darker ? 32 : 24)) {
        second = c;
        break;
      }
    }
    var pattern = 'none';
    var patternConf = .7;
    var patternWhy = 'One main colour.';
    if (second != null) {
      final lighter = second.centre.l > main.centre.l;
      // where is the second colour?
      final mask = List.generate(by1 - by0, (_) => List<bool>.filled(bx1 - bx0, false));
      var total = 0, left = 0, mid = 0;
      for (var i = 0; i < fp.length; i++) {
        if (_nearest(clusters, fp[i]) != second) continue;
        final (x, y) = fa[i];
        mask[y - by0][x - bx0] = true;
        total++;
        if (x < cxm) left++;
        if ((x - cxm).abs() < rx * .3) mid++;
      }
      final asym = total == 0 ? 0.0 : (2 * left - total).abs() / total;
      final central = total == 0 ? 0.0 : mid / total;
      final blobs = _blobs(mask, math.max(3, (fp.length * .004).round()));
      final biggest = blobs.isEmpty ? 0 : blobs.reduce(math.max);
      if (!lighter && blobs.length >= 4 && biggest < total * .3) {
        pattern = 'spots';
        patternConf = .7;
        patternWhy = 'Several darker spots.';
      } else if (lighter) {
        pattern = 'blaze';
        patternConf = central > .4 ? .75 : .55;
        patternWhy = central > .4 ? 'Lighter stripe or face down the middle.' : 'Lighter areas (face, chest or paws).';
      } else if (biggest >= fp.length * .035) {
        pattern = 'patch';
        patternConf = asym > .3 ? .7 : .5;
        patternWhy = asym > .3 ? 'A darker patch on one side.' : 'Darker areas on the coat.';
      } else {
        patternWhy = 'Only small dark bits (eyes and nose).';
      }
    }

    // ---- ears
    final (ears, earsConf, earsWhy) = earsFor(appSpecies, breed);

    final base = AvatarSpec.forSpecies(appSpecies);
    final spec = base.copyWith(fur: fur, pattern: pattern, ears: ears);
    return PhotoAvatarResult(
      spec: spec,
      appSpecies: appSpecies,
      colours: colours,
      breed: breed,
      mask: () {
        final m = Uint8List(gw * gh);
        for (final (x, y) in fa) {
          m[y * gw + x] = 1;
        }
        return m;
      }(),
      maskWidth: gw,
      confidence: {'species': speciesConf, 'fur': furConf, 'pattern': patternConf, 'ears': earsConf},
      why: {
        'species': speciesConf >= .5 ? 'Looks like a ${_speciesWord(appSpecies)}${breed == null ? '' : ' ($breed)'}.' : 'Not sure. Check the species.',
        'fur': 'Main colour covers ${(main.weight * 100).round()}% of your pet.',
        'pattern': patternWhy,
        'ears': earsWhy,
      },
    );
  }

  static String _speciesWord(String s) => switch (s) { 'guinea' => 'guinea pig', _ => s };

  // ---------------------------------------------------------------- species and ears from labels

  static const _catWords = ['cat', 'tabby', 'persian', 'siamese', 'egyptian', 'kitten', 'tiger cat', 'maine coon', 'ragdoll', 'bengal', 'sphynx'];
  static const _rabbitWords = ['rabbit', 'hare', 'angora', 'bunny', 'lop'];
  static const _dogWords = [
    'dog', 'puppy', 'retriever', 'terrier', 'spaniel', 'hound', 'shepherd', 'collie', 'poodle', 'husky', 'malamute', 'pug', 'beagle', 'chihuahua', 'corgi', 'pembroke', 'cardigan',
    'dachshund', 'bulldog', 'boxer', 'dalmatian', 'labrador', 'rottweiler', 'doberman', 'schnauzer', 'setter', 'pointer', 'mastiff', 'pomeranian', 'shih', 'maltese', 'samoyed', 'chow',
    'akita', 'basenji', 'whippet', 'greyhound', 'pinscher', 'papillon', 'spitz', 'sheepdog', 'vizsla', 'weimaraner', 'kelpie', 'malinois', 'newfoundland', 'pyrenees', 'bernese', 'bernard',
    'keeshond', 'griffon', 'lhasa', 'borzoi', 'saluki', 'bloodhound', 'basset', 'great dane', 'pekinese', 'pekingese', 'blenheim', 'dingo', 'elkhound', 'schipperke', 'leonberg', 'bull',
    'cocker', 'springer', 'brittany', 'havanese', 'bichon', 'yorkshire', 'westie', 'cairn', 'boston', 'frenchie', 'shiba', 'eskimo', 'kuvasz', 'komondor', 'briard', 'bouvier', 'airedale',
  ];

  /// (app species, confidence, breed) from detector labels.
  static (String, double, String?) speciesFrom(List<(String, double)> labels) {
    double score(List<String> words) {
      var s = 0.0;
      for (final (l, p) in labels) {
        final low = l.toLowerCase();
        if (words.any((w) => RegExp('\\b$w').hasMatch(low))) s += p;
      }
      return s;
    }

    String? breedOf(List<String> skip) {
      for (final (l, p) in labels) {
        final low = l.toLowerCase().split(',').first.trim();
        if (p < .08 || skip.contains(low)) continue;
        return low;
      }
      return null;
    }

    final guinea = score(['guinea pig', 'cavy']), hamster = score(['hamster']);
    final scores = {'dog': score(_dogWords), 'cat': score(_catWords), 'rabbit': score(_rabbitWords), 'guinea': guinea, 'hamster': hamster};
    final best = scores.entries.reduce((a, b) => b.value > a.value ? b : a);
    if (best.value <= 0) return ('dog', .2, null);
    final total = scores.values.fold(0.0, (a, b) => a + b);
    final conf = (best.value / total * math.min(1.0, best.value + .3)).clamp(0.0, 1.0).toDouble();
    final breed = best.key == 'dog' || best.key == 'cat' || best.key == 'rabbit' ? breedOf(const ['dog', 'cat', 'rabbit', 'puppy', 'kitten']) : null;
    return (best.key, conf, breed);
  }

  static const _pointyDogs = ['husky', 'malamute', 'shepherd', 'corgi', 'pembroke', 'cardigan', 'chihuahua', 'akita', 'samoyed', 'spitz', 'pomeranian', 'malinois', 'dingo', 'eskimo',
    'keeshond', 'basenji', 'schipperke', 'papillon', 'doberman', 'pinscher', 'kelpie', 'chow', 'elkhound', 'west highland', 'westie', 'cairn', 'boston', 'french bulldog', 'frenchie', 'shiba',
    'norwich', 'scottie', 'scotch terrier', 'bull terrier', 'miniature schnauzer', 'yorkshire', 'australian cattle', 'heeler', 'pharaoh', 'ibizan'];

  /// (ears, confidence, reason) from species and breed.
  static (String, double, String) earsFor(String appSpecies, String? breed) {
    switch (appSpecies) {
      case 'cat':
        return ('pointy', .9, 'Cats have pointy ears.');
      case 'guinea':
      case 'hamster':
        return ('round', .85, 'Small round ears.');
      case 'rabbit':
        final lop = breed != null && breed.contains('lop');
        return (lop ? 'floppy' : 'tall', lop ? .7 : .6, lop ? 'Lop ears hang down.' : 'Rabbits usually have tall ears.');
    }
    if (breed != null) {
      final b = breed.toLowerCase();
      if (_pointyDogs.any(b.contains)) return ('pointy', .75, 'The $breed usually has pointy ears.');
      return ('floppy', .65, 'The $breed usually has floppy ears.');
    }
    return ('floppy', .35, 'Not sure. Floppy ears are the most common.');
  }
}

// ---------------------------------------------------------------- colour maths (CIE Lab)

class _Lab {
  const _Lab(this.l, this.a, this.b);
  final double l, a, b;

  static double _lin(int c) {
    final v = c / 255;
    return v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  }

  static double _f(double t) => t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : (7.787 * t + 16 / 116);

  factory _Lab.fromRgb(int r, int g, int bl) {
    final rl = _lin(r), gl = _lin(g), bll = _lin(bl);
    final x = (rl * .4124 + gl * .3576 + bll * .1805) / .95047;
    final y = rl * .2126 + gl * .7152 + bll * .0722;
    final z = (rl * .0193 + gl * .1192 + bll * .9505) / 1.08883;
    final fx = _f(x), fy = _f(y), fz = _f(z);
    return _Lab(116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz));
  }

  factory _Lab.fromHex(String hex) {
    final v = int.parse(hex.substring(1), radix: 16);
    return _Lab.fromRgb((v >> 16) & 255, (v >> 8) & 255, v & 255);
  }

  double dist(_Lab o) => math.sqrt((l - o.l) * (l - o.l) + (a - o.a) * (a - o.a) + (b - o.b) * (b - o.b));

  /// A little brighter and more even, like a drawing rather than a shaded photo.
  // Cartoons are cleaner and a little more colourful than a shaded photo; greys stay grey.
  double get chroma => math.sqrt(a * a + b * b);

  _Lab cartoon({double upTo = 28}) {
    // Photos wash colours out: lift dull colours (up to chroma 28), leave greys and strong colours alone.
    final c = chroma;
    final boost = c < 5 ? 1.0 : math.min(c * 1.6, math.max(c, upTo)) / c;
    return _Lab(math.min(96, l < 30 ? l + 5 : l + 6), a * boost, b * boost);
  }

  String toHex() {
    final fy = (l + 16) / 116, fx = fy + a / 500, fz = fy - b / 200;
    double inv(double t) => t * t * t > 0.008856 ? t * t * t : (t - 16 / 116) / 7.787;
    final x = inv(fx) * .95047, y = inv(fy), z = inv(fz) * 1.08883;
    double g(double c) => c <= .0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - .055;
    int ch(double v) => (g(v).clamp(0.0, 1.0) * 255).round();
    final r = ch(x * 3.2406 + y * -1.5372 + z * -.4986);
    final gg = ch(x * -.9689 + y * 1.8758 + z * .0415);
    final bb = ch(x * .0557 + y * -.2040 + z * 1.0570);
    return '#${[r, gg, bb].map((v) => v.toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';
  }
}

class _Cluster {
  _Cluster(this.centre, this.weight);
  _Lab centre;
  double weight; // share of total weight, 0..1
}

_Cluster _nearest(List<_Cluster> cs, _Lab p) {
  var best = cs.first;
  var d = double.infinity;
  for (final c in cs) {
    final e = c.centre.dist(p);
    if (e < d) {
      d = e;
      best = c;
    }
  }
  return best;
}

/// Weighted k-means in Lab, deterministic start (k-means++ with a fixed seed). Biggest cluster first.
List<_Cluster> _kmeans(List<_Lab> pts, List<double> w, int k) {
  if (pts.isEmpty) return [_Cluster(const _Lab(60, 10, 30), 1)];
  final rnd = math.Random(42);
  final centres = <_Lab>[pts[rnd.nextInt(pts.length)]];
  while (centres.length < math.min(k, pts.length)) {
    final d2 = [for (final p in pts) centres.map((c) => math.pow(c.dist(p), 2).toDouble()).reduce(math.min)];
    final sum = d2.fold(0.0, (a, b) => a + b);
    if (sum == 0) break;
    var r = rnd.nextDouble() * sum;
    var i = 0;
    while (i < d2.length - 1 && (r -= d2[i]) > 0) {
      i++;
    }
    centres.add(pts[i]);
  }
  final assign = List<int>.filled(pts.length, 0);
  for (var it = 0; it < 14; it++) {
    for (var i = 0; i < pts.length; i++) {
      var best = 0;
      var bd = double.infinity;
      for (var c = 0; c < centres.length; c++) {
        final d = centres[c].dist(pts[i]);
        if (d < bd) {
          bd = d;
          best = c;
        }
      }
      assign[i] = best;
    }
    for (var c = 0; c < centres.length; c++) {
      var sl = 0.0, sa = 0.0, sb = 0.0, sw = 0.0;
      for (var i = 0; i < pts.length; i++) {
        if (assign[i] != c) continue;
        sl += pts[i].l * w[i];
        sa += pts[i].a * w[i];
        sb += pts[i].b * w[i];
        sw += w[i];
      }
      if (sw > 0) centres[c] = _Lab(sl / sw, sa / sw, sb / sw);
    }
  }
  final weights = List<double>.filled(centres.length, 0);
  for (var i = 0; i < pts.length; i++) {
    weights[assign[i]] += w[i];
  }
  final total = weights.fold(0.0, (a, b) => a + b);
  return [for (var c = 0; c < centres.length; c++) _Cluster(centres[c], weights[c] / total)]..sort((a, b) => b.weight.compareTo(a.weight));
}

/// Joins clusters whose colours are nearly the same.
List<_Cluster> _merge(List<_Cluster> cs, double within) {
  final out = <_Cluster>[];
  for (final c in cs) {
    final same = out.where((o) => o.centre.dist(c.centre) < within).firstOrNull;
    if (same == null) {
      out.add(_Cluster(c.centre, c.weight));
    } else {
      final w = same.weight + c.weight;
      same.centre = _Lab((same.centre.l * same.weight + c.centre.l * c.weight) / w, (same.centre.a * same.weight + c.centre.a * c.weight) / w, (same.centre.b * same.weight + c.centre.b * c.weight) / w);
      same.weight = w;
    }
  }
  return out..sort((a, b) => b.weight.compareTo(a.weight));
}

/// Joins clusters that are the same colour in light and shade: close in hue and saturation, not too far in lightness.
List<_Cluster> _mergeShades(List<_Cluster> cs) {
  final out = <_Cluster>[];
  for (final c in cs) {
    final same = out.where((o) {
      final dab = math.sqrt(math.pow(o.centre.a - c.centre.a, 2) + math.pow(o.centre.b - c.centre.b, 2));
      final dl = (o.centre.l - c.centre.l).abs();
      // Very dark colours carry little hue, so black is never a shade of brown or grey.
      final neutral = o.centre.chroma < 12 && c.centre.chroma < 12; // white and grey coats shade over a wider range
      return dab < 9 && dl < (neutral ? 34 : 26) && math.min(o.centre.l, c.centre.l) > 22;
    }).firstOrNull;
    if (same == null) {
      out.add(_Cluster(c.centre, c.weight));
    } else {
      final w = same.weight + c.weight;
      same.centre = _Lab((same.centre.l * same.weight + c.centre.l * c.weight) / w, (same.centre.a * same.weight + c.centre.a * c.weight) / w, (same.centre.b * same.weight + c.centre.b * c.weight) / w);
      same.weight = w;
    }
  }
  return out..sort((a, b) => b.weight.compareTo(a.weight));
}

/// The coat colour in good light: the brighter part of the pixels nearest the main colour (photos are mostly shade).
/// A clean cut-out has no glare from the background, so its mid-tones are the truest colour.
_Lab _furOf(_Cluster main, List<_Lab> pts, {bool cutout = false}) {
  final near = [for (final p in pts) if (p.dist(main.centre) < 24) p]..sort((a, b) => a.l.compareTo(b.l));
  if (near.length < 10) return main.centre;
  final top = near.sublist((near.length * (cutout ? .4 : .6)).floor(), (near.length * (cutout ? .8 : .92)).floor());
  var l = 0.0, a = 0.0, b = 0.0;
  for (final p in top) {
    l += p.l;
    a += p.a;
    b += p.b;
  }
  return _Lab(l / top.length, a / top.length, b / top.length);
}

/// Sizes of connected areas in a mask (4-neighbour), ignoring areas smaller than [minSize].
List<int> _blobs(List<List<bool>> m, int minSize) {
  final h = m.length, w = h == 0 ? 0 : m[0].length;
  final seen = List.generate(h, (_) => List<bool>.filled(w, false));
  final sizes = <int>[];
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (!m[y][x] || seen[y][x]) continue;
      var n = 0;
      final stack = [(x, y)];
      seen[y][x] = true;
      while (stack.isNotEmpty) {
        final (cx, cy) = stack.removeLast();
        n++;
        for (final (nx, ny) in [(cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)]) {
          if (nx < 0 || ny < 0 || nx >= w || ny >= h || seen[ny][nx] || !m[ny][nx]) continue;
          seen[ny][nx] = true;
          stack.add((nx, ny));
        }
      }
      if (n >= minSize) sizes.add(n);
    }
  }
  return sizes;
}
