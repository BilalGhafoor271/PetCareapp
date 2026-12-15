import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import 'avatar_catalog.dart';
import 'sticker_rig.dart';

/// A walking companion ([PetSticker.rig]) on its own, facing right: standing, or walking on the
/// spot while the ground passes under it (Settings > Walking companion). Downloads its pieces the
/// first time; shows a soft paw until then. Stands still with Reduce Motion.
class CompanionPreview extends StatefulWidget {
  const CompanionPreview(this.sticker, {super.key, this.size = 120, this.walking = false, this.ground});
  final PetSticker sticker;
  final double size;
  final bool walking;

  /// The colour of the dashes along the ground that pass under it while it walks (none if null).
  final Color? ground;

  @override
  State<CompanionPreview> createState() => _CompanionPreviewState();
}

class _CompanionPreviewState extends State<CompanionPreview> with SingleTickerProviderStateMixin {
  // the same pace as the roaming pet (64 pt tall): 50 pt a second, 26 pt a stride
  static const _petSize = 64.0, _speed = 50.0, _stride = 26.0;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _t = 0, _gait = 0, _legs = 0, _ground = 0;
  bool _moving = false;
  ui.Image? _art;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(CompanionPreview old) {
    super.didUpdateWidget(old);
    if (old.sticker.id != widget.sticker.id || old.sticker.rig?.atlas != widget.sticker.rig?.atlas) _find();
  }

  void _find() {
    final s = widget.sticker;
    _art = RigArt.of(s);
    if (_art != null) return;
    RigArt.load(s).then((art) {
      if (art != null && mounted && identical(widget.sticker, s)) setState(() => _art = art);
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : ((now - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = now;
    setState(() {
      _t += dt;
      _legs += ((_moving ? 1.0 : 0.0) - _legs) * math.min(1.0, dt * 5);
      _gait += dt * _speed / _stride * _legs;
      _ground += dt * _speed * (widget.size / _petSize) * _legs;
    });
    if (!_moving && _legs < .01) {
      _ticker.stop();
      _last = Duration.zero;
      _legs = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sticker, rig = s.rig, art = _art;
    _moving = widget.walking && !PPMotion.reduced(context) && art != null;
    if ((_moving || _legs > 0) && !_ticker.isActive) _ticker.start();
    final size = widget.size;
    if (rig == null || art == null) {
      return SizedBox.square(dimension: size, child: Center(child: Icon(Icons.pets_rounded, size: size * .3, color: const Color(0x33000000))));
    }
    final Widget pet = CustomPaint(
      size: Size.square(size),
      painter: RigPainter(
        rig: rig,
        image: art,
        facing: rig.facing,
        gait: _gait,
        stride: _stride / (_petSize / rig.size),
        step: _legs,
        wag: math.sin(_t * math.pi * 4) * (.1 + .08 * (1 - _legs)),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: Stack(clipBehavior: Clip.none, children: [
        if (widget.ground != null) Positioned.fill(child: CustomPaint(painter: _GroundPainter(widget.ground!, _ground))),
        rig.facing < 0 ? Transform.scale(scaleX: -1, child: pet) : pet,
      ]),
    );
  }
}

/// A soft shadow under the pet and dashes along the ground, moved back by [offset] points.
class _GroundPainter extends CustomPainter {
  _GroundPainter(this.color, this.offset);
  final Color color;
  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * .985;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width * .5, y), width: size.width * .7, height: size.height * .06),
      Paint()..color = const Color(0x22000000),
    );
    final dash = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final gap = size.width * .22, len = size.width * .09;
    final from = -size.width * .9, to = size.width * 1.9;
    for (var x = from - offset % gap; x < to; x += gap) {
      canvas.drawLine(Offset(x, y + 8), Offset(x + len, y + 8), dash);
    }
  }

  @override
  bool shouldRepaint(_GroundPainter old) => old.offset != offset || old.color != color;
}
