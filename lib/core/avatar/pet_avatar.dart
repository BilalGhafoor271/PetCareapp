import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/motion.dart';
import '../theme/text.dart';
import 'avatar_spec.dart';
import 'avatar_svg.dart';

/// Animated pet avatar ("Always alive, never busy"): blinks every 4.2 s, breathes every 3.6 s, ears sway,
/// the collar tag swings and a sleepy "z" floats up. All motion stops with Reduce Motion or [animate] = false.
///
///   PetAvatar(spec: pet.avatar, size: 160, background: '#FFFFFF')
///   PetAvatar(spec: pet.avatar, size: 34, background: '#FFE6D3', animate: false)
class PetAvatar extends StatefulWidget {
  const PetAvatar({super.key, required this.spec, this.size = 96, this.background = '#DDE7CF', this.mood, this.animate, this.label = 'Pet avatar'});
  final AvatarSpec spec;
  final double size;

  /// Circle background colour ('#RRGGBB'), or null for no background.
  final String? background;

  /// Override the mood (e.g. Home shows "sleepy" at night, "happy" after petting).
  final String? mood;

  /// Defaults to true for avatars 80 pt or larger.
  final bool? animate;
  final String label;

  @override
  State<PetAvatar> createState() => _PetAvatarState();
}

class _PetAvatarState extends State<PetAvatar> with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  final _t = ValueNotifier<double>(0);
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
      _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6 + offset)..start();
    } else if (!on && _ticker != null) {
      _ticker!.dispose();
      _ticker = null;
      _t.value = 0;
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _t.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) {
    _syncTicker(_shouldAnimate(context));
    final L = _layers, s = widget.size, k = s / 200;

    final headGroup = Stack(children: [
      _layer(L.earsBack),
      _rotating(L.tallLeft, 78, 70, (t) => -4 * _wave(t, 2.8)),
      _layer(L.head),
      _rotating(L.floppyLeft, 64, 64, (t) => 5 * _wave(t, 3.2)),
      _rotating(L.floppyRight, 136, 64, (t) => -5 * _wave(t, 3.2)),
      Positioned.fill(
        child: ValueListenableBuilder<double>(
          valueListenable: _t,
          builder: (_, t, _) {
            final phase = (t % 4.2) / 4.2;
            final closed = L.canBlink && t > 0 && phase > .93 && phase < .99;
            return Stack(children: [
              Positioned.fill(child: Opacity(opacity: closed ? 0 : 1, child: SvgPicture.string(L.faceOpen, fit: BoxFit.fill))),
              if (L.canBlink) Positioned.fill(child: Opacity(opacity: closed ? 1 : 0, child: SvgPicture.string(L.faceClosed, fit: BoxFit.fill))),
            ]);
          },
        ),
      ),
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
