import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/companion_preview.dart';
import '../../../core/avatar/sticker_rig.dart';
import '../../../data/pets_store.dart';

/// The pet itself on the body map: its avatar's side-on version (the walking companion's picture,
/// standing still), with the body-map spots placed from its pieces and joints, so they sit on the
/// right parts whichever avatar it is. Positions are in the companion's picture, turned to face
/// right (the way [CompanionPreview] shows it).
class BodyMapPet {
  BodyMapPet._(this.sticker, this.box, this.spots);

  /// The avatar it is drawn from (the pet's own, or the closest of the same species).
  final PetSticker sticker;

  /// The part of the picture the pet fills (with a little room around it).
  final Rect box;

  /// Spot key (see kBodySpots) → where it goes.
  final Map<String, Offset> spots;

  /// The avatar to show for [pet]: its own when it has a side-on version; otherwise one of the
  /// same species (its breed first). Null when there is none (rabbits and others, or avatars not
  /// loaded yet).
  static PetSticker? stickerFor(Pet pet) {
    final lib = StickerLibrary.instance;
    final path = pet.photoPath;
    PetSticker? s = path != null && path.startsWith('sticker:') ? lib.byId(path.substring(8)) : null;
    if (s?.rig == null) {
      final same = lib.all.where((x) => x.rig != null && x.species == pet.species).toList();
      if (same.isEmpty) return null;
      final breed = pet.breed.toLowerCase();
      bool matches(PetSticker x) => breed.isNotEmpty && x.label.toLowerCase().split(' ').any((w) => w.length > 3 && breed.contains(w));
      s = same.where(matches).firstOrNull ?? same.first;
    }
    return s;
  }

  static final _ready = <String, BodyMapPet?>{};
  static String _key(PetSticker s) => '${s.id}/${s.rig?.atlas}';

  /// [s] on the body map if it is ready (its picture read); otherwise null (see [load]).
  static BodyMapPet? cached(PetSticker s) => _ready[_key(s)];

  /// Reads [s]'s side-on picture (downloading it if needed) and places the spots, using the
  /// picture itself to find the top of the head. Null when the picture can't be had yet.
  static Future<BodyMapPet?> load(PetSticker s) async {
    final key = _key(s);
    if (_ready.containsKey(key)) return _ready[key];
    final art = await RigArt.load(s);
    if (art == null) return null; // not on the phone yet: try again later
    final rgba = await art.toByteData(format: ui.ImageByteFormat.rawRgba);
    return _ready[key] = of(s, rgba: rgba, atlasWidth: art.width);
  }

  /// [rgba] is the companion's picture ([RigArt]), [atlasWidth] pixels wide: without it the head
  /// spots are placed from the head piece's box alone.
  static BodyMapPet? of(PetSticker s, {ByteData? rgba, int atlasWidth = 0}) {
    final rig = s.rig;
    if (rig == null || !rig.parts.containsKey('body') || rig.legs.isEmpty) return null;
    final size = rig.size;
    final flip = rig.facing < 0;
    Offset n(Offset p) => flip ? Offset(size - p.dx, p.dy) : p;
    Rect part(String k) {
      final (src, at) = rig.parts[k]!;
      final r = Rect.fromLTWH(at.dx, at.dy, src.width, src.height);
      return flip ? Rect.fromLTRB(size - r.right, r.top, size - r.left, r.bottom) : r;
    }

    final body = part('body');
    RigLeg leg(bool front) => rig.legs.where((l) => l.front == front && !l.far).firstOrNull ?? rig.legs.firstWhere((l) => l.front == front, orElse: () => rig.legs.first);
    final fr = leg(true), hi = leg(false);
    final frHip = n(fr.hip), hiHip = n(hi.hip);
    final neck = rig.neck;
    final mouth = neck != null ? n(neck.mouth) : body.centerRight;
    final head = rig.parts.containsKey('head') ? part('head') : Rect.fromCenter(center: mouth - Offset(body.width * .12, body.height * .2), width: body.width * .34, height: body.height * .5);
    final throat = neck != null ? n(neck.b) : Offset(head.left, head.bottom);
    final top = math.min(frHip.dy, hiHip.dy);

    // The face, from two points: the nose ([mouth]) and the top of the head above and behind it
    // (an ear tip on most pets), found in the picture. The head piece also holds the neck, so its
    // box alone is too big.
    final reach = math.max(mouth.dx - head.left, 1.0) * .6; // how far back from the nose the skull goes
    final crown = _topOf(rig, 'head', rgba, atlasWidth, from: mouth.dx - reach, to: mouth.dx, flip: flip) ?? Offset(mouth.dx - reach * .5, head.top);
    final skull = math.max(mouth.dy - crown.dy, reach * .5); // ear tip (or crown) to nose, up and down

    final spots = <String, Offset>{
      'ears': crown + Offset(0, skull * .2),
      'eyes': Offset(mouth.dx - reach * .24, mouth.dy - skull * .44),
      'head': Offset(mouth.dx - reach * .82, mouth.dy - skull * .38),
      'mouth': mouth,
      // body: back along the top, belly underneath between the legs, chest in front
      'back': Offset((frHip.dx + hiHip.dx) / 2, body.top + body.height * .16),
      'belly': Offset(hiHip.dx + (frHip.dx - hiHip.dx) * .62, top - body.height * .02),
      'chest': Offset.lerp(throat, frHip, .55)! + Offset(body.width * .04, 0),
      'front': n(fr.knee),
      'hind': n(hi.knee),
      if (rig.parts.containsKey('tail')) 'tail': _tailTip(part('tail'), rig.tailPivot == null ? null : n(rig.tailPivot!)),
    };

    _spread(spots, size * .085, fixed: const {'mouth', 'tail', 'front', 'hind'});

    var box = body.expandToInclude(head);
    for (final k in rig.parts.keys) {
      box = box.expandToInclude(part(k));
    }
    for (final l in rig.legs) {
      box = box.expandToInclude(Rect.fromCircle(center: n(l.paw), radius: 4));
    }
    for (final p in spots.values) {
      box = box.expandToInclude(Rect.fromCircle(center: p, radius: 16));
    }
    box = box.inflate(size * .03).intersect(Offset.zero & Size.square(size));
    return BodyMapPet._(s, box, spots);
  }

  /// The highest picture pixel of [part] between x [from] and [to] (in the picture turned to face
  /// right, as the spots are), or null without the picture.
  static Offset? _topOf(PetRig rig, String part, ByteData? rgba, int atlasWidth, {required double from, required double to, required bool flip}) {
    final piece = rig.parts[part];
    if (rgba == null || atlasWidth <= 0 || piece == null) return null;
    final (src, at) = piece;
    final rows = rgba.lengthInBytes ~/ (4 * atlasWidth);
    for (var y = src.top.floor(); y < src.bottom.ceil() && y < rows; y++) {
      for (var x = src.left.floor(); x < src.right.ceil() && x < atlasWidth; x++) {
        if (x < 0 || y < 0 || rgba.getUint8((y * atlasWidth + x) * 4 + 3) < 140) continue;
        final px = at.dx + (x - src.left), py = at.dy + (y - src.top); // in the picture
        final fx = flip ? rig.size - px : px;
        if (fx >= from && fx <= to) return Offset(fx, py);
      }
    }
    return null;
  }

  /// Pushes spots apart until none is closer than [gap] to another (small heads have four), moving
  /// the [fixed] ones (already on a precise point) only when two of them collide.
  static void _spread(Map<String, Offset> spots, double gap, {Set<String> fixed = const {}}) {
    final keys = spots.keys.toList();
    for (var round = 0; round < 40; round++) {
      var moved = false;
      for (var i = 0; i < keys.length; i++) {
        for (var j = i + 1; j < keys.length; j++) {
          final a = keys[i], b = keys[j];
          final d = spots[b]! - spots[a]!;
          final dist = d.distance;
          if (dist >= gap) continue;
          final dir = dist < .01 ? const Offset(1, 0) : d / dist;
          final push = (gap - dist) + .5;
          final fa = fixed.contains(a), fb = fixed.contains(b);
          final wa = fa && !fb ? 0.0 : (fb && !fa ? 1.0 : .5);
          spots[a] = spots[a]! - dir * push * wa;
          spots[b] = spots[b]! + dir * push * (1 - wa);
          moved = true;
        }
      }
      if (!moved) break;
    }
  }

  /// Most of the way out along the tail, from where it joins the body.
  static Offset _tailTip(Rect tail, Offset? pivot) {
    if (pivot == null) return tail.center;
    final corners = [tail.topLeft, tail.topRight, tail.bottomLeft, tail.bottomRight];
    final far = corners.reduce((a, b) => (a - pivot).distance > (b - pivot).distance ? a : b);
    return Offset.lerp(pivot, far, .6)!;
  }
}

/// The side-on pet with its spots, filling [width]; tapping a spot calls [onTap] with its key.
class BodyMapPetView extends StatelessWidget {
  const BodyMapPetView({super.key, required this.pet, required this.width, required this.picked, required this.labels, required this.onTap});
  final BodyMapPet pet;
  final double width;
  final Set<String> picked;
  final Map<String, String> labels;
  final ValueChanged<String> onTap;

  /// Height for [width] (the pet's own proportions, kept from getting too tall).
  double heightFor(double width) => math.min(width * pet.box.height / pet.box.width, width * .9);

  @override
  Widget build(BuildContext context) {
    final box = pet.box;
    final h = heightFor(width);
    final k = math.min(width / box.width, h / box.height); // picture pixels → points
    final dx = (width - box.width * k) / 2, dy = (h - box.height * k) / 2;
    Offset at(Offset p) => Offset(dx + (p.dx - box.left) * k, dy + (p.dy - box.top) * k);
    final full = pet.sticker.rig!.size * k;
    final origin = at(Offset.zero);
    return SizedBox(
      width: width,
      height: h,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: dx,
          top: dy + box.height * k * .97,
          width: box.width * k,
          height: 10,
          child: DecoratedBox(decoration: BoxDecoration(color: const Color(0x14000000), borderRadius: BorderRadius.circular(99))),
        ),
        Positioned(left: origin.dx, top: origin.dy, width: full, height: full, child: IgnorePointer(child: CompanionPreview(pet.sticker, size: full))),
        for (final e in pet.spots.entries) _spot(at(e.value), e.key),
      ]),
    );
  }

  Widget _spot(Offset c, String key) {
    final on = picked.contains(key);
    return Positioned(
      left: c.dx - 22,
      top: c.dy - 22,
      child: Semantics(
        button: true,
        selected: on,
        label: labels[key] ?? key,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(key),
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: on ? 26 : 20,
                height: on ? 26 : 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? const Color(0xFFF5C443) : const Color(0xE6FBF8F3),
                  border: Border.all(color: const Color(0xFF1F1B16), width: 2.5),
                  boxShadow: [
                    if (on) const BoxShadow(color: Color(0x73F5C443), spreadRadius: 7),
                    const BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
