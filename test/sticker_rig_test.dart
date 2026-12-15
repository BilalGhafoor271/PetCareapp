import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:pawpilot/core/avatar/sticker_rig.dart';

/// The walking companions (avatars with a `rig`: the pet side-on, cut into moving pieces, in
/// supabase/avatars): each list entry is read right, every pose draws, and a paw on the ground
/// stays where it is while the body walks over it (no sliding feet).
void main() {
  final list = jsonDecode(File('supabase/avatars/manifest.json').readAsStringSync()) as List;
  final all = [for (final e in list) PetSticker.fromJson((e as Map).cast<String, dynamic>())!];
  final withRig = all.where((s) => s.rig != null).toList();

  test('walking companions: two Beagles, a Golden Retriever, a Husky and two cats; the Walking Beagle avatar is gone', () {
    expect(withRig.map((s) => s.id), containsAll(['milo', 'biscuit', 'golden', 'husky', 'miso', 'luna']));
    expect(withRig.where((s) => s.species == 'cat').length, greaterThanOrEqualTo(2));
    expect(all.where((s) => s.id == 'walker'), isEmpty);
    expect(upgradeStickerPath('sticker:walker'), 'sticker:milo', reason: 'its pets get the Beagle pup');
  });

  for (final companion in withRig) {
    _companion(companion);
  }
}

void _companion(PetSticker companion) {
  final rig = companion.rig!;
  final name = companion.label;

  test('$name: a body, a tail and four legs in two pieces each', () {
    expect(rig.parts.keys, containsAll(['body', 'tail']));
    expect(rig.legs.length, 4);
    expect(rig.legs.where((l) => l.front).length, 2);
    expect(rig.legs.first.far, isTrue, reason: 'far legs are drawn first, behind');
    expect(File('supabase/avatars/${rig.atlas}').existsSync(), isTrue);
    // the list entry survives being saved on the phone and read back
    final again = PetSticker.fromJson(jsonDecode(jsonEncode(companion.toJson())) as Map<String, dynamic>)!;
    expect(again.rig!.parts.length, rig.parts.length);
    expect(again.rig!.facing, rig.facing);
    expect(again.files, [companion.file, rig.atlas]);
    expect(rig.facing, 1, reason: 'drawn facing right (its avatar looks at you)');
    // a broken rig is ignored (the avatar is then a plain picture)
    expect(PetRig.fromJson({'atlas': 'x.webp', 'size': 512, 'parts': {}, 'legs': []}), isNull);
    expect(PetRig.fromJson('nope'), isNull);
  });

  test('$name: a paw on the ground stays put while the body walks over it', () {
    for (final run in [false, true]) {
      const k = 64 / 512; // drawn 64 pt wide
      final stride = (run ? 54 : 26) / k; // as RoamingPet uses for a rigged avatar
      for (final leg in rig.legs) {
        // follow the paw in the world (the body moves forward stride per 1 of gait)
        final ground = <double>[];
        for (var i = 0; i <= 200; i++) {
          final g = i / 200;
          final painter = RigPainter(rig: rig, image: _NoImage.it, facing: 1, gait: g, stride: stride, step: 1, run: run);
          if (!painter.pawDown(leg)) continue;
          final p = painter.pawOf(leg);
          expect((p.dy - leg.paw.dy).abs(), lessThan(.5), reason: '${leg.id} on the ground stays at ground height');
          ground.add(p.dx + g * stride);
        }
        expect(ground.length, greaterThan(70), reason: '${leg.id} spends time on the ground');
        // within one stance the paw's place on the ground hardly changes
        var drift = 0.0;
        for (var i = 1; i < ground.length; i++) {
          final d = (ground[i] - ground[i - 1]).abs();
          if (d < 20) drift = drift > d ? drift : d; // same stance (a new step jumps a stride ahead)
        }
        expect(drift, lessThan(.5), reason: '${leg.id} slides (${run ? 'trot' : 'walk'})');
      }
    }
  });

  test('$name: to eat it bows over its front legs and puts its head down into the bowl', () {
    final neck = rig.neck;
    expect(neck, isNotNull, reason: 'a companion has a neck so it can eat like a real pet');
    expect(rig.parts.keys, contains('head'), reason: 'a collar is a piece of its own too, when it has one');
    // standing, nothing moves
    expect(neck!.bend(neck.mouth, 0, 1), neck.mouth);
    expect(neck.body(rig.legs.first.hip, 0, 1), rig.legs.first.hip);
    // the front end goes down (the front legs bend), the hind end hardly moves
    for (final leg in rig.legs) {
      final hip = neck.body(leg.hip, 1, 1);
      if (leg.front) {
        expect(hip.dy - leg.hip.dy, inInclusiveRange(20, 60), reason: '${leg.id}: the shoulders go down a little');
      } else {
        expect((hip - leg.hip).distance, lessThan(20), reason: '${leg.id}: the hind end hardly moves');
      }
      expect(hip.dy, lessThan(leg.knee.dy - 30), reason: '${leg.id}: the leg still reaches down to its paw');
    }
    // with the head down the mouth is low, in front of the front paws, at bowl height
    final mouth = RigPainter(rig: rig, image: _NoImage.it, facing: 1, gait: 0, stride: 160, nod: 1).mouthAt();
    final front = rig.legs.where((l) => l.front).map((l) => l.paw.dx).reduce((a, b) => a > b ? a : b);
    expect(mouth.dx, greaterThan(front), reason: 'it reaches past its front paws');
    expect(rig.ground - mouth.dy, inInclusiveRange(40, 130), reason: 'mouth at the bowl (5 to 16 pt up), not in the floor or the air');
    expect(mouth.dy - neck.mouth.dy, greaterThan(150), reason: 'the head really goes down');
    expect((neck.bowl(1) - neck.eat).distance, lessThan(.01), reason: 'the mouth ends where the rig says');
    // facing the other way it does the same, mirrored
    Offset mir(Offset p) => Offset(rig.size - p.dx, p.dy);
    final mirrored = RigNeck(mir(neck.a), mir(neck.b), mir(neck.mouth), neck.t, mir(neck.eat), neck.turn, pivot: mir(neck.pivot), bow: neck.bow, sink: neck.sink);
    for (final nod in [.3, .7, 1.0]) {
      final p = neck.bend(neck.mouth, nod, 1), q = mirrored.bend(mir(neck.mouth), nod, -1);
      expect(q.dx, closeTo(rig.size - p.dx, .01));
      expect(q.dy, closeTo(p.dy, .01));
    }
    // no tear where the neck meets the head: points either side of the joint stay together
    final base = (neck.a + neck.b) / 2;
    for (var nod = .25; nod <= 1; nod += .25) {
      for (var i = 1; i < 60; i++) {
        final p = base + (neck.mouth - base) * (i / 60);
        final q = base + (neck.mouth - base) * ((i + .02) / 60);
        expect((neck.bend(p, nod, 1) - neck.bend(q, nod, 1)).distance, lessThan(2), reason: 'torn at ${i / 60} of the neck, nod $nod');
      }
    }
  });

  test('$name: barking, sneezing, crouching... the body leans and sinks, the paws stay down', () {
    final neck = rig.neck!;
    for (final (lean, crouch) in const [(-.12, 0.0), (-.05, 36.0), (.16, 10.0), (-.07, -4.0), (.24, 0.0)]) {
      for (final leg in rig.legs) {
        // the paw piece is drawn where it is; the upper leg reaches it from the moved hip, so it
        // must not have to stretch or squash too far
        final hip = neck.body(leg.hip, 0, 1, lean: lean, crouch: crouch);
        final k = (leg.knee - hip).distance / (leg.knee - leg.hip).distance;
        expect(k, inInclusiveRange(.45, 1.4), reason: '${leg.id} at lean $lean, crouch $crouch');
        expect(hip.dy, lessThan(leg.knee.dy), reason: '${leg.id}: the hip stays above the joint');
      }
    }
    expect(neck.body(rig.legs.first.hip, 0, 1), rig.legs.first.hip, reason: 'standing, nothing moves');
  });

  testWidgets('$name: every pose draws', (t) async {
    await t.runAsync(() async {
      final codec = await ui.instantiateImageCodec(File('supabase/avatars/${rig.atlas}').readAsBytesSync());
      final img = (await codec.getNextFrame()).image;
      for (final (step, run, tuck) in const [(0.0, false, 0.0), (1.0, false, 0.0), (1.0, true, 0.0), (0.0, false, 1.0), (.5, true, .5)]) {
        for (var g = 0.0; g < 1; g += .1) {
          final rec = ui.PictureRecorder();
          RigPainter(rig: rig, image: img, facing: 1, gait: g, stride: 160, step: step, run: run, tuck: tuck, wag: .2).paint(Canvas(rec), const Size(64, 64));
          rec.endRecording().dispose();
        }
      }
      for (final (lean, crouch) in const [(-.12, 0.0), (.16, 10.0), (-.05, 36.0)]) {
        final rec = ui.PictureRecorder();
        RigPainter(rig: rig, image: img, facing: 1, gait: 0, stride: 160, step: 0, lean: lean, crouch: crouch, nod: .3).paint(Canvas(rec), const Size(64, 64));
        rec.endRecording().dispose();
      }
      // eating: the head and neck going down and up again
      for (var nod = 0.0; nod <= 1; nod += .125) {
        final rec = ui.PictureRecorder();
        RigPainter(rig: rig, image: img, facing: 1, gait: 0, stride: 160, step: 0, nod: nod, wag: .1).paint(Canvas(rec), const Size(64, 64));
        rec.endRecording().dispose();
      }
    });
  });
}

// pawOf doesn't draw, so it needs no real picture
class _NoImage {
  static final ui.Image it = _make();
  static ui.Image _make() {
    final rec = ui.PictureRecorder();
    Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint());
    return rec.endRecording().toImageSync(1, 1);
  }
}
