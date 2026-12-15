import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'avatar_catalog.dart';
import '../theme/motion.dart';
import '../theme/text.dart';
import 'avatar_spec.dart';
import 'avatar_svg.dart';
import 'look_target.dart';
import 'pet_cutout.dart';

/// Animated pet avatar ("Always alive, never busy"): blinks every 4.2 s, breathes every 3.6 s, ears sway,
/// the collar tag swings and a sleepy "z" floats up. Open (calm) eyes follow the cursor or finger
/// anywhere on screen ([LookTracker]). All motion stops with Reduce Motion or [animate] = false.
/// With a [photo] (a real picture of the pet on this phone) the photo is shown instead.
///
///   PetAvatar(spec: pet.avatar, size: 160, background: '#FFFFFF')
///   PetAvatar(spec: pet.avatar, size: 34, background: '#FFE6D3', animate: false)
class PetAvatar extends StatefulWidget {
  const PetAvatar({super.key, required this.spec, this.size = 96, this.background = '#DDE7CF', this.mood, this.animate, this.label = 'Pet avatar', this.photo});
  final AvatarSpec spec;
  final double size;

  /// Circle background colour ('#RRGGBB'), or null for no background.
  final String? background;

  /// Override the mood (e.g. Home shows "sleepy" at night, "happy" after petting).
  final String? mood;

  /// Defaults to true for avatars 80 pt or larger.
  final bool? animate;
  final String label;

  /// A real photo of the pet, shown instead of the cartoon: a file path on this phone, or
  /// 'asset:assets/pets/milo.webp' for the bundled sample photos, 'sticker:milo' for a downloaded avatar (cut-outs placed on the tint, as in the design).
  final String? photo;

  @override
  State<PetAvatar> createState() => _PetAvatarState();
}

class _PetAvatarState extends State<PetAvatar> with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  final _t = ValueNotifier<double>(0);
  Offset _eye = Offset.zero; // eye offset in the 200x200 grid, eased toward the look target
  late AvatarLayers _layers;

  AvatarSpec get _spec => widget.mood == null ? widget.spec : widget.spec.copyWith(mood: widget.mood);

  @override
  void initState() {
    super.initState();
    _layers = AvatarLayers(_spec, bg: widget.background);
  }

  @override
  void didUpdateWidget(PetAvatar old) {
    super.didUpdateWidget(old);
    if (old.spec.toJson().toString() != widget.spec.toJson().toString() || old.mood != widget.mood || old.background != widget.background) {
      _layers = AvatarLayers(_spec, bg: widget.background);
    }
  }

  bool _shouldAnimate(BuildContext context) => (widget.animate ?? widget.size >= 80) && !PPMotion.reduced(context);

  void _syncTicker(bool on) {
    if (on && _ticker == null) {
      final offset = (identityHashCode(this) % 1000) / 1000 * 4.2; // so avatars don't blink/breathe in sync
      _ticker = createTicker((d) {
        _eye = Offset.lerp(_eye, _lookOffset(), .2)!;
        _t.value = d.inMicroseconds / 1e6 + offset;
      })..start();
    } else if (!on && _ticker != null) {
      _ticker!.dispose();
      _ticker = null;
      _t.value = 0;
      _eye = Offset.zero;
    }
  }

  /// How far the eyes can travel in the 200×200 grid (the eye is 13 wide, the head ~100).
  static const _maxX = 9.0, _maxY = 7.5;

  /// Where the eyes should point: against the scroll while the page is scrolling, otherwise toward
  /// the last pointer position (cursor or finger). With no input for a while, the pet glances
  /// left and right now and then. Zero for faces without open eyes.
  Offset _lookOffset() {
    if (!_layers.canBlink) return Offset.zero;
    final scroll = LookTarget.scrollLook; // page moves up → eyes look down
    if (scroll != null) return Offset(scroll.dx * _maxX, scroll.dy * _maxY);
    final target = LookTarget.current;
    if (target == null) return _idleGlance();
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return Offset.zero;
    final v = target - box.localToGlobal(box.size.center(Offset.zero));
    final dist = v.distance;
    if (dist < 1) return Offset.zero;
    final reach = (dist / (widget.size * .45)).clamp(0.0, 1.0); // only a pointer right on the face gives a small glance
    return Offset(v.dx / dist * _maxX * reach, v.dy / dist * _maxY * reach);
  }

  /// Idle (no input for 6 s): every 7 s look left, then right, then back to the front.
  Offset _idleGlance() {
    if (LookTarget.idleFor < const Duration(seconds: 6)) return Offset.zero;
    final p = _t.value % 7;
    if (p > 1.6 && p < 2.8) return const Offset(-.75 * _maxX, .1 * _maxY);
    if (p > 3.4 && p < 4.6) return const Offset(.75 * _maxX, -.15 * _maxY);
    return Offset.zero;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _t.dispose();
    super.dispose();
  }

  static Color _hex(String h) => Color(int.parse('FF${h.replaceFirst('#', '')}', radix: 16));

  static double _wave(double t, double period) => (1 - math.cos(2 * math.pi * t / period)) / 2; // 0→1→0

  Widget _layer(String? svg) => svg == null ? const SizedBox.shrink() : Positioned.fill(child: RepaintBoundary(child: SvgPicture.string(svg, fit: BoxFit.fill)));

  Widget _rotating(String? svg, double px, double py, double Function(double t) deg) {
    if (svg == null) return const SizedBox.shrink();
    final pic = RepaintBoundary(child: SvgPicture.string(svg, fit: BoxFit.fill));
    return Positioned.fill(
      child: ValueListenableBuilder<double>(
        valueListenable: _t,
        child: pic,
        builder: (_, t, child) => Transform.rotate(angle: deg(t) * math.pi / 180, alignment: Alignment(px / 100 - 1, py / 100 - 1), child: child),
      ),
    );
  }

  /// The pet cut out of its photo, standing on the backdrop like a sticker: thin white edge, soft
  /// shadow, and the same slow breathing as the cartoon.
  Widget _cutout(BuildContext context, String path) {
    final s = widget.size;
    final img = ResizeImage(FileImage(File(path)), width: (s * MediaQuery.devicePixelRatioOf(context)).round(), policy: ResizeImagePolicy.fit, allowUpscaling: false);
    Widget pic({Color? tint, Offset at = Offset.zero}) => Transform.translate(
          offset: at,
          child: Image(
            image: img,
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            gaplessPlayback: true,
            color: tint,
            colorBlendMode: tint == null ? null : BlendMode.srcIn,
          ),
        );
    final edge = math.max(1.2, s * .011);
    final sticker = Stack(fit: StackFit.expand, children: [
      // soft shadow on the backdrop
      Transform.translate(
        offset: Offset(0, s * .02),
        child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: s * .025, sigmaY: s * .025), child: pic(tint: const Color(0x38000000))),
      ),
      // white edge: the cut-out drawn white a little to each side
      for (var i = 0; i < 8; i++) pic(tint: Colors.white, at: Offset.fromDirection(i * math.pi / 4, edge)),
      pic(),
    ]);
    return Container(
      width: s,
      height: s,
      decoration: BoxDecoration(shape: BoxShape.circle, color: widget.background == null ? null : _hex(widget.background!)),
      clipBehavior: widget.background == null ? Clip.none : Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(s * .08, s * .1, s * .08, 0),
        child: ValueListenableBuilder<double>(
          valueListenable: _t,
          child: RepaintBoundary(child: sticker),
          // breathe: a little taller, anchored at the feet
          builder: (_, t, child) => Transform.scale(scaleY: 1 + .018 * _wave(t, 3.6), scaleX: 1 + .006 * _wave(t, 3.6), alignment: Alignment.bottomCenter, child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    if (isAppPicture(photo)) {
      _syncTicker(false);
      final s = widget.size;
      // design: the cut-out sits on the circle tint, 112/120 wide, resting on the bottom edge
      return Semantics(
        image: true,
        label: widget.label,
        child: Container(
          width: s,
          height: s,
          decoration: BoxDecoration(shape: BoxShape.circle, color: widget.background == null ? null : _hex(widget.background!)),
          clipBehavior: widget.background == null ? Clip.none : Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.fromLTRB(s * 4 / 120, s * 9 / 120, s * 4 / 120, 0),
            child: appPicture(photo!, fit: BoxFit.contain, alignment: Alignment.bottomCenter, cacheWidth: (s * MediaQuery.devicePixelRatioOf(context)).round()),
          ),
        ),
      );
    }
    if (isCutout(photo) && File(photo!).existsSync()) {
      _syncTicker(_shouldAnimate(context));
      return Semantics(image: true, label: widget.label, child: _cutout(context, photo));
    }
    if (photo != null && File(photo).existsSync()) {
      _syncTicker(false);
      final s = widget.size;
      return Semantics(
        image: true,
        label: widget.label,
        child: Container(
          width: s,
          height: s,
          decoration: BoxDecoration(shape: BoxShape.circle, color: widget.background == null ? null : _hex(widget.background!)),
          clipBehavior: Clip.antiAlias,
          child: Image.file(File(photo), fit: BoxFit.cover, cacheWidth: (s * MediaQuery.devicePixelRatioOf(context)).round(), gaplessPlayback: true),
        ),
      );
    }
    _syncTicker(_shouldAnimate(context));
    final L = _layers, s = widget.size, k = s / 200;

    final headGroup = Stack(children: [
      _layer(L.earsBack),
      _rotating(L.tallLeft, 78, 70, (t) => -4 * _wave(t, 2.8)),
      _layer(L.head),
      _rotating(L.floppyLeft, 64, 64, (t) => 5 * _wave(t, 3.2)),
      _rotating(L.floppyRight, 136, 64, (t) => -5 * _wave(t, 3.2)),
      _layer(L.faceOpen),
      if (L.eyesOpen != null)
        Positioned.fill(
          child: ValueListenableBuilder<double>(
            valueListenable: _t,
            builder: (_, t, _) {
              final phase = (t % 4.2) / 4.2;
              final closed = t > 0 && phase > .93 && phase < .99;
              return Transform.translate(
                offset: _eye * k,
                child: Stack(children: [
                  Positioned.fill(child: Opacity(opacity: closed ? 0 : 1, child: SvgPicture.string(L.eyesOpen!, fit: BoxFit.fill))),
                  Positioned.fill(child: Opacity(opacity: closed ? 1 : 0, child: SvgPicture.string(L.eyesClosed!, fit: BoxFit.fill))),
                ]),
              );
            },
          ),
        ),
      _layer(L.glasses),
      if (L.sleepy)
        ValueListenableBuilder<double>(
          valueListenable: _t,
          builder: (_, t, _) {
            final w = _wave(t, 3); // y 62→46→62, opacity 0→.8→0
            return Positioned(
              left: 146 * k,
              top: (62 - 16 * w - 16) * k,
              child: Opacity(opacity: t == 0 ? .6 : .8 * w, child: Text('z', style: PPText.text(18 * k, weight: 800, color: const Color(0xFF1F3A2E)))),
            );
          },
        ),
    ]);

    return Semantics(
      image: true,
      label: widget.label,
      child: SizedBox(
        width: s,
        height: s,
        child: ClipOval(
          child: Stack(children: [
            _layer(L.background),
            _layer(L.body),
            Positioned.fill(
              child: ValueListenableBuilder<double>(
                valueListenable: _t,
                child: headGroup,
                builder: (_, t, child) => Transform.translate(offset: Offset(0, -2.5 * _wave(t, 3.6) * k), child: child),
              ),
            ),
            _layer(L.bottomAcc),
            _rotating(L.tag, 100, 172, (t) => -8 + 16 * _wave(t, 2.4)),
          ]),
        ),
      ),
    );
  }
}
