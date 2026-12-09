import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/avatar/pet_avatar.dart';
import '../../core/theme/motion.dart';
import '../../data/pets_store.dart';

/// Home-only drawing pieces from the design: the wellness ring (`ring()`), the weight sparkline
/// (`spark()`) and the hero's big pet photo.

/// Ring progress (design `ring(pct, size, stroke, fg, track, inner)`). Draws in over 1.2 s once.
class WellnessRing extends StatelessWidget {
  const WellnessRing({super.key, required this.value, this.size = 58, this.stroke = 6, required this.color, required this.track, this.child});
  final double value; // 0..1
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final reduced = PPMotion.reduced(context);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduced ? value : 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 1200),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => CustomPaint(painter: _RingPainter(value: v, stroke: stroke, color: color, track: track), child: child),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.stroke, required this.color, required this.track});
  final double value, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.width - stroke) / 2;
    final center = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, r, p..color = track);
    canvas.drawArc(Rect.fromCircle(center: center, radius: r), -math.pi / 2, 2 * math.pi * value, false, p
      ..color = color
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.value != value || o.color != color || o.track != track || o.stroke != stroke;
}

/// Sparkline with an end dot (design `spark(values, color, w, h)`).
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color, this.width = 120, this.height = 30});
  final List<double> values;
  final Color color;
  final double width, height;

  @override
  Widget build(BuildContext context) => SizedBox(width: width, height: height, child: CustomPaint(painter: _SparkPainter(values, color)));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    Offset pt(int i) => Offset(size.width * i / (values.length - 1), 3 + (size.height - 6) * (1 - (values[i] - lo) / span));
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color);
    canvas.drawCircle(pt(values.length - 1), 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.color != color || o.values.join(',') != values.join(',');
}

/// The pet's big photo in the yolk hero: the bundled cut-out photo with no circle (it sits on the
/// card's yolk), the owner's own photo in a soft rounded frame, or the cartoon when there is no photo.
class HeroPetPhoto extends StatelessWidget {
  const HeroPetPhoto({super.key, required this.pet, this.height = 220, this.mood});
  final Pet pet;
  final double height;
  final String? mood;

  @override
  Widget build(BuildContext context) {
    final photo = pet.photoPath;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (photo != null && photo.startsWith('asset:')) {
      return Image.asset(photo.substring(6), fit: BoxFit.contain, alignment: Alignment.bottomRight, height: height, cacheHeight: (height * dpr).round(), gaplessPlayback: true);
    }
    if (photo != null && File(photo).existsSync()) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 16, 42),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Image.file(File(photo), fit: BoxFit.cover, cacheHeight: (height * dpr).round(), gaplessPlayback: true),
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomRight,
      child: PetAvatar(spec: pet.avatar, size: math.min(height, 200), background: null, mood: mood, label: pet.name),
    );
  }
}

