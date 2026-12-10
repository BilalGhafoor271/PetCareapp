import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/core/avatar/pet_cutout.dart';
import 'package:pawpilot/engine/photo_avatar.dart';

/// Made-up photos: a pet-shaped ellipse on grass, with optional markings, in a known box.
Uint8List pic(int w, int h, List<int> bg, List<int> fur, {List<int>? mark, String? kind}) {
  final px = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var c = bg;
      final dx = (x - w / 2) / (w * .3), dy = (y - h / 2) / (h * .38);
      if (dx * dx + dy * dy < 1) {
        c = fur;
        if (mark != null) {
          if (kind == 'blaze' && (x - w / 2).abs() < w * .07) c = mark;
          if (kind == 'patch' && x > w * .52 && x < w * .72 && y > h * .3 && y < h * .5) c = mark;
          if (kind == 'eyes' && (y - h * .4).abs() < h * .025 && ((x - w * .42).abs() < w * .025 || (x - w * .58).abs() < w * .025)) c = mark;
          if (kind == 'spots' && ((x ~/ 14) % 3 == 0) && ((y ~/ 14) % 3 == 0)) c = mark;
        }
      }
      // a little noise, like a real photo
      final n = ((x * 31 + y * 17) % 7) - 3;
      final i = (y * w + x) * 4;
      px[i] = (c[0] + n).clamp(0, 255);
      px[i + 1] = (c[1] + n).clamp(0, 255);
      px[i + 2] = (c[2] + n).clamp(0, 255);
      px[i + 3] = 255;
    }
  }
  return px;
}

const grass = [96, 140, 70];
const box = (.18, .1, .82, .9);

void main() {
  test('golden retriever on grass: golden fur, plain, floppy ears', () {
    final r = PhotoAvatar.analyze(pic(300, 300, grass, [205, 150, 85]), 300, 300,
        detection: const PetDetection(box: box, labels: [('dog', .95), ('golden retriever', .8)]));
    expect(r.appSpecies, 'dog');
    expect(r.breed, 'golden retriever');
    expect(r.furName, 'Golden');
    expect(r.spec.pattern, 'none');
    expect(r.spec.ears, 'floppy');
  });

  test('husky: pointy ears from the breed', () {
    final r = PhotoAvatar.analyze(pic(300, 300, grass, [140, 145, 150]), 300, 300,
        detection: const PetDetection(box: box, labels: [('dog', .9), ('Siberian husky', .7)]));
    expect(r.spec.ears, 'pointy');
    expect(r.furName, 'Silver');
  });

  test('black cat with a white stripe: charcoal + blaze, pointy ears', () {
    final r = PhotoAvatar.analyze(pic(300, 300, [200, 190, 175], [40, 40, 44], mark: [245, 245, 240], kind: 'blaze'), 300, 300,
        detection: const PetDetection(box: box, labels: [('cat', .9), ('Egyptian cat', .4)]));
    expect(r.appSpecies, 'cat');
    expect(r.furName, 'Charcoal');
    expect(r.spec.pattern, 'blaze');
    expect(r.spec.ears, 'pointy');
  });

  test('white dog with a dark eye patch: snow + patch', () {
    final r = PhotoAvatar.analyze(pic(300, 300, grass, [240, 236, 228], mark: [70, 45, 30], kind: 'patch'), 300, 300,
        detection: const PetDetection(box: box, labels: [('dog', .9), ('Jack Russell terrier', .5)]));
    expect(r.furName, 'Snow');
    expect(r.spec.pattern, 'patch');
  });

  test('spotted dog: spots', () {
    final r = PhotoAvatar.analyze(pic(300, 300, grass, [240, 238, 232], mark: [30, 30, 30], kind: 'spots'), 300, 300,
        detection: const PetDetection(box: box, labels: [('dog', .9), ('dalmatian', .8)]));
    expect(r.spec.pattern, 'spots');
  });

  test('rabbits, guinea pigs and hamsters', () {
    expect(PhotoAvatar.speciesFrom(const [('hare', .6), ('wood rabbit', .3)]).$1, 'rabbit');
    expect(PhotoAvatar.speciesFrom(const [('guinea pig', .7)]).$1, 'guinea');
    expect(PhotoAvatar.speciesFrom(const [('hamster', .8)]).$1, 'hamster');
    expect(PhotoAvatar.earsFor('guinea', null).$1, 'round');
  });

  test('no detector: still picks a colour, and asks to check the species', () {
    final r = PhotoAvatar.analyze(pic(200, 260, [230, 230, 235], [224, 138, 60]), 200, 260);
    expect(r.furName, 'Ginger');
    expect(r.confidence['species']!, lessThan(.5));
  });

  test('a white dog\'s eyes and nose are not a patch', () {
    final r = PhotoAvatar.analyze(pic(300, 300, grass, [240, 236, 228], mark: [20, 20, 20], kind: 'eyes'), 300, 300,
        detection: const PetDetection(box: box, labels: [('dog', .9), ('Samoyed', .7)]));
    expect(r.spec.pattern, 'none');
    expect(r.spec.ears, 'pointy');
  });

  test('cut-out: only the opaque pixels count, even when the pet looks like the floor', () {
    // a cut-out (see-through around the pet) whose transparent pixels are grey like a floor
    final px = pic(240, 300, [150, 150, 150], [224, 138, 60], mark: [245, 243, 238], kind: 'blaze');
    for (var y = 0; y < 300; y++) {
      for (var x = 0; x < 240; x++) {
        final dx = (x - 120) / (240 * .3), dy = (y - 150) / (300 * .38);
        if (dx * dx + dy * dy >= 1) px[(y * 240 + x) * 4 + 3] = 0;
      }
    }
    final r = PhotoAvatar.analyze(px, 240, 300, cutout: true);
    expect(r.furName, 'Ginger');
    expect(r.spec.pattern, 'blaze');
  });

  test('cut-out files sit next to the photo', () {
    expect(cutoutPathFor('/d/pet_photos/p1_123.jpg'), '/d/pet_photos/p1_123_cut.png');
    expect(isCutout('/d/pet_photos/p1_123_cut.png'), isTrue);
    expect(isCutout('/d/pet_photos/p1_123.jpg'), isFalse);
    expect(isCutout('asset:assets/pets/milo.webp'), isFalse);
  });
}
