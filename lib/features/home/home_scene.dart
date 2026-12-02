import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/motion.dart';

/// Hero backdrop from the design: day = slowly spinning sun, drifting cloud and green hills;
/// night = moon, twinkling stars and a dark hill. Static when Reduce Motion is on.
class HomeScene extends StatefulWidget {
  const HomeScene({super.key, required this.night, this.dark = false});
  final bool night;
  final bool dark;
  @override
  State<HomeScene> createState() => _HomeSceneState();
}

class _HomeSceneState extends State<HomeScene> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = PPMotion.reduced(context);
    if (reduced) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(painter: _ScenePainter(t: reduced ? 0 : _c.value * 60, night: widget.night, dark: widget.dark)),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({required this.t, required this.night, required this.dark});
  final double t; // seconds
  final bool night, dark;

  static const _stars = [(40.0, 40.0), (90.0, 80.0), (150.0, 30.0), (220.0, 70.0), (260.0, 120.0), (30.0, 130.0), (330.0, 150.0)];

  @override
  void paint(Canvas canvas, Size size) {
    // Design grid is 350 wide; hills sit at the bottom of a 300-tall scene.
    final k = size.width / 350;
    canvas.save();
    canvas.translate(0, size.height - 300 * k);
    canvas.scale(k);
    final p = Paint();
    if (night) {
      p.color = const Color(0xFFF5E6B8);
      canvas.drawCircle(const Offset(296, 56), 22, p);
      p.color = const Color(0xFF1F3A2E);
      canvas.drawCircle(const Offset(306, 48), 20, p);
      for (final (i, (x, y)) in _stars.indexed) {
        final period = 2 + i * .4;
        final o = .2 + .8 * (1 - math.cos(2 * math.pi * t / period)) / 2;
        p.color = Colors.white.withValues(alpha: t == 0 ? .7 : o);
        canvas.drawCircle(Offset(x, y), i.isOdd ? 1.6 : 2.2, p);
      }
      p.color = const Color(0xFF2A4A3B);
      canvas.drawPath(_hill(240, 210, 226, 236, 246, 228, 220), p);
    } else {
      // sun
      canvas.save();
      canvas.translate(296, 58);
      canvas.rotate(t / 30 * 2 * math.pi);
      p.color = const Color(0xFFFFC970);
      canvas.drawCircle(Offset.zero, 20, p);
      for (var i = 0; i < 8; i++) {
        canvas.save();
        canvas.rotate(i * math.pi / 4);
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-2, -36, 4, 10), const Radius.circular(2)), p);
        canvas.restore();
      }
      canvas.restore();
      // cloud drifting
      final dx = 14 * math.sin(2 * math.pi * t / 12);
      p.color = dark ? Colors.white.withValues(alpha: .25) : Colors.white;
      canvas.drawOval(Rect.fromCenter(center: Offset(60 + dx, 60), width: 52, height: 24), p);
      canvas.drawOval(Rect.fromCenter(center: Offset(80 + dx, 54), width: 36, height: 24), p);
      p.color = dark ? const Color(0xFF2A4536) : const Color(0xFFDDE7CF);
      canvas.drawPath(_hill(230, 196, 214, 226, 238, 218, 208), p);
      p.color = dark ? const Color(0xFF324F3F) : const Color(0xFFCBDAB9);
      canvas.drawPath(_hill(262, 240, 252, 262, 272, 258, 252, c1x: 90, c2x: 170, mx: 230, c3x: 290, c4x: 330), p);
    }
    canvas.restore();
  }

  /// "M0 y0 C c1x a, c2x b, mx m C c3x n, c4x o, 350 end L350 300 L0 300Z"
  Path _hill(double y0, double a, double b, double m, double n, double o, double end, {double c1x = 80, double c2x = 150, double mx = 210, double c3x = 270, double c4x = 320}) => Path()
    ..moveTo(0, y0)
    ..cubicTo(c1x, a, c2x, b, mx, m)
    ..cubicTo(c3x, n, c4x, o, 350, end)
    ..lineTo(350, 300)
    ..lineTo(0, 300)
    ..close();

  @override
  bool shouldRepaint(_ScenePainter o) => o.t != t || o.night != night || o.dark != dark;
}
