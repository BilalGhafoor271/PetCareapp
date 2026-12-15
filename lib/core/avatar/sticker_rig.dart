import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'avatar_catalog.dart';

/// An avatar's walking companion: the pet drawn side-on and cut into pieces that move like a real
/// animal's: the body, the head and neck (it lowers them to eat), the tail, and each leg in two
/// pieces (upper and lower, joined at the hock or wrist). The pieces are in one downloaded picture (the atlas); this says where each
/// piece is and where the joints are, in the 512 x 512 picture with the pet facing [facing]. Made by
/// extras/avatar_generator/mac_scripts/make_rig.py.
class PetRig {
  PetRig._(this.atlas, this.size, this.parts, this.legs, this.tailPivot, this.facing, this.neck);

  /// The atlas's file name in the storage bucket.
  final String atlas;

  /// Width and height of the picture the positions are in.
  final double size;

  /// The way the pet in it looks: -1 to the left, 1 to the right (its avatar may look at you).
  final int facing;

  /// Each piece: where it is in the atlas, and where its top-left corner goes in the picture.
  final Map<String, (Rect, Offset)> parts;

  /// Far legs first (they are drawn behind the near ones).
  final List<RigLeg> legs;
  final Offset? tailPivot;

  /// Where the head and neck join the body (null when the head is part of the body).
  final RigNeck? neck;

  static Offset? _pt(Object? v) => v is List && v.length == 2 && v.every((e) => e is num) ? Offset((v[0] as num).toDouble(), (v[1] as num).toDouble()) : null;

  /// Reads the rig from the avatar list, or null when it is missing or not right.
  static PetRig? fromJson(Object? j) {
    if (j is! Map) return null;
    final atlas = j['atlas'], size = j['size'], rawParts = j['parts'], rawLegs = j['legs'];
    if (atlas is! String || !RegExp(r'^[a-z0-9_.\-]{1,80}$').hasMatch(atlas) || size is! num || size <= 0 || rawParts is! Map || rawLegs is! List) return null;
    final parts = <String, (Rect, Offset)>{};
    for (final e in rawParts.entries) {
      final v = e.value;
      if (v is! Map) return null;
      final src = v['src'], at = _pt(v['at']);
      if (src is! List || src.length != 4 || !src.every((n) => n is num) || at == null) return null;
      final s = [for (final n in src) (n as num).toDouble()];
      parts[e.key.toString()] = (Rect.fromLTWH(s[0], s[1], s[2], s[3]), at);
    }
    if (!parts.containsKey('body')) return null;
    final legs = <RigLeg>[];
    for (final l in rawLegs) {
      if (l is! Map) return null;
      final id = l['id'], hip = _pt(l['hip']), knee = _pt(l['knee']), paw = _pt(l['paw']);
      if (id is! String || hip == null || knee == null || paw == null) return null;
      if (!parts.containsKey('${id}_upper') || !parts.containsKey('${id}_lower')) return null;
      legs.add(RigLeg(id, front: l['end'] == 'front', far: l['side'] == 'far', hip: hip, knee: knee, paw: paw));
    }
    final tail = j['tail'];
    final pivot = tail is Map && parts.containsKey('tail') ? _pt(tail['pivot']) : null;
    final facing = j['facing'] is num && (j['facing'] as num) < 0 ? -1 : 1;
    final n = j['neck'];
    RigNeck? neck;
    if (n is Map && parts.containsKey('head')) {
      final a = _pt(n['a']), b = _pt(n['b']), mouth = _pt(n['mouth']), eat = _pt(n['eat']), t = n['t'];
      final turn = n['turn'] ?? 1.0, bow = n['bow'] ?? .32, sink = n['sink'] ?? 22;
      final hind = legs.where((l) => !l.front).toList();
      if (a != null && b != null && mouth != null && eat != null && t is num && t > 0 && a != b && hind.isNotEmpty &&
          turn is num && turn.abs() < 2.5 && bow is num && bow.abs() < 1 && sink is num && sink.abs() < 120) {
        final pivot = hind.map((l) => l.hip).reduce((p, q) => p + q) / hind.length.toDouble();
        neck = RigNeck(a, b, mouth, t.toDouble(), eat, turn.toDouble(), pivot: pivot, bow: bow.toDouble(), sink: sink.toDouble());
      }
    }
    return PetRig._(atlas, size.toDouble(), parts, legs, pivot, facing, neck);
  }

  Map<String, dynamic> toJson() => {
        'v': 1,
        'atlas': atlas,
        'size': size,
        'facing': facing,
        'parts': {
          for (final e in parts.entries)
            e.key: {
              'src': [e.value.$1.left, e.value.$1.top, e.value.$1.width, e.value.$1.height],
              'at': [e.value.$2.dx, e.value.$2.dy],
            },
        },
        'legs': [
          for (final l in legs)
            {
              'id': l.id,
              'end': l.front ? 'front' : 'hind',
              'side': l.far ? 'far' : 'near',
              'hip': [l.hip.dx, l.hip.dy],
              'knee': [l.knee.dx, l.knee.dy],
              'paw': [l.paw.dx, l.paw.dy],
            },
        ],
        if (tailPivot != null) 'tail': {'pivot': [tailPivot!.dx, tailPivot!.dy]},
        if (neck != null)
          'neck': {
            'a': [neck!.a.dx, neck!.a.dy],
            'b': [neck!.b.dx, neck!.b.dy],
            'mouth': [neck!.mouth.dx, neck!.mouth.dy],
            'eat': [neck!.eat.dx, neck!.eat.dy],
            't': neck!.t,
            'turn': neck!.turn,
            'bow': neck!.bow,
            'sink': neck!.sink,
          },
      };

  /// The ground line: the lowest paw.
  late final double ground = legs.isEmpty ? size : legs.map((l) => l.paw.dy).reduce(math.max);
}

/// Where the head and neck join the body: the line [a]..[b] (from the withers to the throat; the
/// head and neck are on the [mouth]'s side) and how far up from that line the neck reaches ([t]);
/// beyond that is the head.
///
/// To eat, the pet goes down like a dog at a bowl on the floor: its body tips forward about the
/// hind hips ([pivot]) by [bow] radians and sinks [sink] (the legs bend at their joints so every paw
/// stays where it is, see [RigPainter]), and its head goes the rest of the way: it moves as one
/// piece forward and down, tipping nose-down by [turn] radians, until the mouth is at [eat] (in the
/// bowl), while the neck reaches smoothly from the shoulders to the head.
class RigNeck {
  RigNeck(this.a, this.b, this.mouth, this.t, this.eat, this.turn, {required this.pivot, this.bow = .32, this.sink = 22});
  final Offset a, b, mouth, eat, pivot;
  final double t, turn, bow, sink;

  late final Offset _u = (b - a) / (b - a).distance; // along the base line
  late final Offset _n = () {
    // across the base line, toward the head
    final n = Offset(_u.dy, -_u.dx);
    final m = mouth - a;
    return n.dx * m.dx + n.dy * m.dy >= 0 ? n : -n;
  }();
  double _up(Offset p) => (p.dx - a.dx) * _n.dx + (p.dy - a.dy) * _n.dy; // how far up the neck

  // where the neck meets the head (the head turns about it): on the way from the middle of the base
  // line to the mouth, t up the neck
  late final Offset _joint = () {
    final m0 = (a + b) / 2;
    final d = _up(mouth);
    return d <= 0 ? m0 : m0 + (mouth - m0) * (t / d).clamp(0.0, 1.0);
  }();

  static Offset _rot(Offset v, double a) {
    final c = math.cos(a), s = math.sin(a);
    return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
  }

  static double _ease(double x) {
    final v = x.clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  /// Where a point of the body goes at [nod] (0 standing .. 1 down at the bowl) for a pet facing
  /// [f] (1 right, -1 left): tipped forward about the hind hips and sunk. [lean] tips it more
  /// (radians, + front down) and [crouch] sinks it more, for its other moves (barking, sneezing...).
  Offset body(Offset p, double nod, int f, {double lean = 0, double crouch = 0}) {
    final a = bow * nod + lean, down = sink * nod + crouch;
    return a == 0 && down == 0 ? p : pivot + _rot(p - pivot, f * a) + Offset(0, down);
  }

  /// Moves [canvas] the way the body moves (see [body]).
  void moveBody(Canvas canvas, double nod, int f, {double lean = 0, double crouch = 0}) {
    final a = bow * nod + lean, down = sink * nod + crouch;
    if (a == 0 && down == 0) return;
    canvas
      ..translate(pivot.dx, pivot.dy + down)
      ..rotate(f * a)
      ..translate(-pivot.dx, -pivot.dy);
  }

  // the head, in the body's own frame, at nod: how far it has turned and where its joint has gone
  // (forward and down on an arc, to put the mouth at eat once the body is down too)
  (double, Offset) _head(double nod, int f) {
    final local = pivot + _rot(eat - Offset(0, sink) - pivot, -f * bow); // eat, as the tipped body sees it
    final end = local - _rot(mouth - _joint, f * turn);
    final v = end - _joint;
    final ctrl = (_joint + end) / 2 + Offset(v.dy, -v.dx) * (f * .2); // bulges forward and up
    final k = 1 - nod;
    return (f * turn * nod, _joint * (k * k) + ctrl * (2 * k * nod) + end * (nod * nod));
  }

  /// Where point [p] of the head and neck goes at [nod] (0 .. 1), for a pet facing [f] (1 right,
  /// -1 left); the body's side of the base line goes with the body.
  Offset bend(Offset p, double nod, int f, {double lean = 0, double crouch = 0}) => body(local(p, nod, f), nod, f, lean: lean, crouch: crouch);

  /// [bend] as the body itself sees it (before the body tips and sinks).
  Offset local(Offset p, double nod, int f) {
    if (nod <= 0) return p;
    final d = _up(p);
    if (d <= 0) return p;
    final (angle, j) = _head(nod, f);
    final q = j + _rot(p - _joint, angle); // carried by the head
    return d >= t ? q : p + (q - p) * _ease(d / t); // the neck: from the shoulders to the head
  }

  /// Where the mouth is at full nod: the bowl goes under it.
  Offset bowl(int f) => bend(mouth, 1, f);

  /// Moves [canvas] the way the head moves at [nod], for the collar: it goes with the head, as a
  /// collar slides up behind the ears when a dog puts its head down.
  void moveWithHead(Canvas canvas, double nod, int f, {double lean = 0, double crouch = 0}) {
    moveBody(canvas, nod, f, lean: lean, crouch: crouch);
    if (nod <= 0) return;
    final (angle, j) = _head(nod, f);
    canvas
      ..translate(j.dx, j.dy)
      ..rotate(angle)
      ..translate(-_joint.dx, -_joint.dy);
  }
}

class RigLeg {
  RigLeg(this.id, {required this.front, required this.far, required this.hip, required this.knee, required this.paw});
  final String id;
  final bool front, far;
  final Offset hip, knee, paw;

  /// Hip to paw.
  late final double length = (paw - hip).distance;
}

/// The atlas pictures, read once each.
class RigArt {
  static final _done = <String, ui.Image?>{};
  static final _loading = <String, Future<ui.Image?>>{};

  /// The atlas of [s] if it has been read (null while it downloads or loads).
  static ui.Image? of(PetSticker s) => s.rig == null ? null : _done[s.rig!.atlas];

  /// Reads the atlas of [s], downloading it first if needed.
  static Future<ui.Image?> load(PetSticker s) {
    final rig = s.rig;
    if (rig == null) return Future.value(null);
    if (_done.containsKey(rig.atlas)) return Future.value(_done[rig.atlas]);
    return _loading[rig.atlas] ??= () async {
      final f = await StickerLibrary.instance.ensureRig(s.id);
      if (f == null) {
        _loading.remove(rig.atlas); // not on the phone yet: try again later
        return null;
      }
      try {
        final codec = await ui.instantiateImageCodec(await f.readAsBytes());
        final img = (await codec.getNextFrame()).image;
        codec.dispose();
        return _done[rig.atlas] = img;
      } catch (e) {
        debugPrint('Rig: could not read ${rig.atlas}: $e');
        return _done[rig.atlas] = null;
      }
    }();
  }
}

/// Draws a rigged avatar walking or trotting like a real dog.
///
/// Each leg goes round a stride: while its paw is on the ground (the stance) the leg swings back
/// from the hip exactly as far as the body moves, so the paw stays put; then (the swing) it lifts,
/// the hock or wrist folds, and it reaches forward again. Walking, the paws step one after another
/// (hind, front on the same side, then the other side: a dog's walk); running, diagonal pairs move
/// together (a trot). In the air the legs tuck up.
class RigPainter extends CustomPainter {
  RigPainter({
    required this.rig,
    required this.image,
    required this.facing,
    required this.gait,
    required this.stride,
    this.step = 0,
    this.run = false,
    this.tuck = 0,
    this.wag = 0,
    this.nod = 0,
    this.lean = 0,
    this.crouch = 0,
  });

  final PetRig rig;
  final ui.Image image;

  /// Which way the pet in the picture looks: 1 right, -1 left.
  final int facing;

  /// Strides walked so far (goes up by 1 per stride, with the distance moved).
  final double gait;

  /// How far the body moves in one stride, in the picture's pixels (keeps the paws from sliding).
  final double stride;

  /// 0 standing .. 1 walking at full pace.
  final double step;
  final bool run;

  /// 0 .. 1: legs tucked up (jumping, falling).
  final double tuck;

  /// The tail's turn, radians.
  final double wag;

  /// 0 .. 1: the head and neck lowered to eat from a bowl (see [RigNeck]).
  final double nod;

  /// Its body tipped forward (radians, + front down, - rearing back) about the hind hips, and sunk
  /// ([crouch], in the picture's pixels), with all four paws staying on the ground: barking,
  /// sneezing, shaking, getting ready to jump. Only for a rig with a [PetRig.neck].
  final double lean, crouch;

  static final _identity = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

  static final _paint = Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = true;

  // when each leg starts its stride
  static const _walkAt = {'hind_near': 0.0, 'front_near': .25, 'hind_far': .5, 'front_far': .75};
  static const _trotAt = {'hind_near': 0.0, 'front_far': 0.0, 'hind_far': .5, 'front_near': .5};

  /// The leg's swing (radians, + reaches forward), how far its middle joint folds (radians), and
  /// how far it slides down from the hip: a straight leg swung to the front or back of its step
  /// reaches less far down, so it moves down by that much (under the round cap over the hip) and
  /// the paw stays on the ground.
  (double, double, double) _legPose(RigLeg leg) {
    var swing = 0.0, fold = 0.0, drop = 0.0;
    if (step > 0) {
      final duty = run ? .42 : .62; // part of the stride the paw is on the ground
      final f = facing == 0 ? 1 : facing;
      final l = leg.length;
      final rest = math.atan2(f * (leg.paw.dx - leg.hip.dx), leg.paw.dy - leg.hip.dy); // + = paw ahead of the hip
      final x0 = l * math.sin(rest);
      final reach = math.min(stride * duty / 2, l * .6); // how far the paw goes ahead of / behind its place
      // the turn that puts the paw x ahead of the hip, and how far the leg then slides down to reach the ground
      double turnFor(double x) => math.asin(((x0 + x) / l).clamp(-1.0, 1.0)) - rest;
      double dropFor(double t) => l * (math.cos(rest) - math.cos(rest + t));
      final p = (gait + ((run ? _trotAt : _walkAt)[leg.id] ?? 0)) % 1;
      if (p < duty) {
        // on the ground: the paw stays put while the body passes over it (its place moves back
        // under the body exactly as fast as the body goes)
        swing = turnFor(reach * (1 - 2 * p / duty));
        drop = dropFor(swing);
      } else {
        final v = (p - duty) / (1 - duty);
        final e = v * v * (3 - 2 * v);
        final up = math.sin(math.pi * v);
        final base = turnFor(reach * (2 * e - 1));
        drop = dropFor(base);
        // in the air: back to the front, the leg lifting forward on the way (a high step in front)
        swing = base + up * (leg.front ? (run ? .42 : .3) : (run ? .2 : .1));
        fold = up * (leg.front ? (run ? 1.25 : .95) : (run ? .75 : .5));
      }
      swing *= step;
      fold *= step;
      drop *= step * step;
    }
    if (tuck > 0) {
      swing += ((leg.front ? .45 : -.4) - swing) * tuck;
      fold += ((leg.front ? 1.3 : .35) - fold) * tuck;
      drop *= 1 - tuck;
    }
    return (swing, fold, drop);
  }

  /// True while the paw of [leg] is on the ground (walking or running; for tests).
  @visibleForTesting
  bool pawDown(RigLeg leg) => step > 0 && (gait + ((run ? _trotAt : _walkAt)[leg.id] ?? 0)) % 1 < (run ? .42 : .62);

  /// Where the paw of [leg] is, in the picture, at this frame (for tests: a paw on the ground
  /// must stay put while the body moves over it).
  @visibleForTesting
  Offset pawOf(RigLeg leg) {
    final (swing, fold, drop) = _legPose(leg);
    final f = facing == 0 ? 1 : facing;
    Offset turn(Offset p, Offset about, double a) {
      final d = p - about, c = math.cos(a), s = math.sin(a);
      return about + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
    }

    final hipTurn = -f * swing;
    final knee = turn(leg.knee, leg.hip, hipTurn);
    final paw = turn(leg.paw, leg.hip, hipTurn);
    return turn(paw, knee, (leg.front ? f : -f) * fold) + Offset(0, drop);
  }

  void _part(Canvas c, String name) {
    final p = rig.parts[name];
    if (p == null) return;
    final (src, at) = p;
    c.drawImageRect(image, src, Rect.fromLTWH(at.dx, at.dy, src.width, src.height), _paint);
  }

  static void _turn(Canvas c, Offset about, double a) {
    if (a == 0) return;
    c
      ..translate(about.dx, about.dy)
      ..rotate(a)
      ..translate(-about.dx, -about.dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / rig.size;
    canvas
      ..save()
      ..scale(k);
    final f = facing == 0 ? 1 : facing;
    final neck = rig.neck;
    // eating (the body bows, see RigNeck) or leaning or crouching: the paws stay on the ground
    final down = neck != null && (nod > 0 || lean != 0 || crouch != 0);
    final tail = rig.tailPivot;
    if (tail != null) {
      canvas.save();
      if (down) neck.moveBody(canvas, nod, f, lean: lean, crouch: crouch);
      _turn(canvas, tail, wag);
      _part(canvas, 'tail');
      canvas.restore();
    }
    if (down) {
      // each paw stays flat where it is; the upper leg reaches down to it from the lowered hip (bending
      // at the elbow or stifle, which from the side shows as the leg leaning and getting shorter)
      for (final leg in rig.legs) {
        _part(canvas, '${leg.id}_lower');
        canvas.save();
        final hip = neck.body(leg.hip, nod, f, lean: lean, crouch: crouch);
        _place(canvas, leg.hip, hip, leg.knee - leg.hip, leg.knee - hip);
        _part(canvas, '${leg.id}_upper');
        canvas.restore();
      }
    }
    for (final leg in down ? const <RigLeg>[] : rig.legs) {
      final (swing, fold, drop) = _legPose(leg);
      canvas
        ..save()
        ..translate(0, drop);
      _turn(canvas, leg.hip, -f * swing); // + swing moves the paw forward
      canvas.save();
      // a front paw folds back under the wrist; a hind paw lifts forward under the hock
      _turn(canvas, leg.knee, (leg.front ? f : -f) * fold);
      _part(canvas, '${leg.id}_lower');
      canvas.restore();
      _part(canvas, '${leg.id}_upper');
      canvas.restore();
    }
    canvas.save();
    if (down) neck.moveBody(canvas, nod, f, lean: lean, crouch: crouch);
    _part(canvas, 'body');
    canvas.restore();
    if (!down) {
      _part(canvas, 'head');
      _part(canvas, 'collar');
    } else {
      _bentHead(canvas, neck, f);
      canvas.save();
      neck.moveWithHead(canvas, nod, f, lean: lean, crouch: crouch);
      _part(canvas, 'collar');
      canvas.restore();
    }
    canvas.restore();
  }

  // moves [canvas] so the piece point [from] is at [to] and the bone [was] (from there) becomes
  // [now]: turned, and longer or shorter along itself (not wider)
  static void _place(Canvas c, Offset from, Offset to, Offset was, Offset now) {
    final a0 = math.atan2(was.dy, was.dx);
    c
      ..translate(to.dx, to.dy)
      ..rotate(math.atan2(now.dy, now.dx))
      ..scale(now.distance / was.distance, 1)
      ..rotate(-a0)
      ..translate(-from.dx, -from.dy);
  }

  // the head and neck drawn on a grid of triangles, each corner moved by RigNeck.bend
  void _bentHead(Canvas canvas, RigNeck neck, int f) {
    final piece = rig.parts['head'];
    if (piece == null) return;
    final (src, at) = piece;
    const cell = 14.0;
    final nx = math.max(1, (src.width / cell).ceil()), ny = math.max(1, (src.height / cell).ceil());
    final pos = Float32List((nx + 1) * (ny + 1) * 2), tex = Float32List((nx + 1) * (ny + 1) * 2);
    var i = 0;
    for (var y = 0; y <= ny; y++) {
      for (var x = 0; x <= nx; x++) {
        final dx = src.width * x / nx, dy = src.height * y / ny;
        final p = neck.bend(Offset(at.dx + dx, at.dy + dy), nod, f, lean: lean, crouch: crouch);
        pos[i] = p.dx;
        pos[i + 1] = p.dy;
        tex[i] = src.left + dx;
        tex[i + 1] = src.top + dy;
        i += 2;
      }
    }
    final idx = Uint16List(nx * ny * 6);
    var k = 0;
    for (var y = 0; y < ny; y++) {
      for (var x = 0; x < nx; x++) {
        final a = y * (nx + 1) + x, b = a + 1, c = a + nx + 1, d = c + 1;
        idx.setAll(k, [a, b, c, b, d, c]);
        k += 6;
      }
    }
    final paint = Paint()
      ..isAntiAlias = true
      ..shader = ui.ImageShader(image, TileMode.clamp, TileMode.clamp, _identity, filterQuality: FilterQuality.medium);
    canvas.drawVertices(ui.Vertices.raw(VertexMode.triangles, pos, textureCoordinates: tex, indices: idx), BlendMode.srcOver, paint);
  }

  /// Where the mouth is at this frame (for placing the bowl and for tests).
  Offset mouthAt() {
    final neck = rig.neck;
    if (neck == null) return Offset.zero;
    return neck.bend(neck.mouth, nod, facing == 0 ? 1 : facing, lean: lean, crouch: crouch);
  }

  @override
  bool shouldRepaint(RigPainter o) => o.gait != gait || o.step != step || o.run != run || o.tuck != tuck || o.wag != wag || o.nod != nod || o.lean != lean || o.crouch != crouch || o.image != image || o.rig != rig;
}
