import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/avatar/pet_cutout.dart';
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
    if (isCutout(photo) && File(photo!).existsSync()) {
      // the pet cut out of the owner's photo stands on the yolk like the sample pets
      return Image.file(File(photo), fit: BoxFit.contain, alignment: Alignment.bottomRight, height: height, cacheHeight: (height * dpr).round(), gaplessPlayback: true);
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


/// Brings the hero pet to life: it pops up into the card when shown, breathes and sways a little while
/// idle, and does a squash-and-stretch hop each time [hops] goes up (a tap). Still with Reduce Motion.
class LivelyPet extends StatefulWidget {
  const LivelyPet({super.key, required this.child, this.hops = 0});
  final Widget child;

  /// Increase to make the pet hop once.
  final int hops;

  @override
  State<LivelyPet> createState() => _LivelyPetState();
}

class _LivelyPetState extends State<LivelyPet> with TickerProviderStateMixin {
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  late final _idle = AnimationController(vsync: this, duration: const Duration(seconds: 11))..repeat();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (PPMotion.reduced(context)) {
      _enter.value = 1;
      _idle.stop();
    } else {
      _enter.forward();
    }
  }

  @override
  void didUpdateWidget(LivelyPet old) {
    super.didUpdateWidget(old);
    if (widget.hops > old.hops && !PPMotion.reduced(context)) _hop.forward(from: 0);
  }

  @override
  void dispose() {
    _enter.dispose();
    _hop.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_enter, _hop, _idle]),
      builder: (context, child) {
        // pop up from below the card's edge, with a little overshoot
        final e = _enter.value;
        final rise = (1 - Curves.easeOutBack.transform(e)) * 90;

        // idle: slow breathing (3.67 s) and a gentle sway (5.5 s), both repeat inside the 11 s loop
        final t = _idle.value * 11;
        final breathe = math.sin(2 * math.pi * t / (11 / 3));
        final sway = math.sin(2 * math.pi * t / 5.5) * .018; // radians, about 1°

        // hop: squash, stretch up into the air, land with a small squash
        final p = _hop.value;
        final air = p > .15 && p < .85 ? math.sin(math.pi * (p - .15) / .7) : 0.0;
        final squash = p <= .15 ? math.sin(math.pi * p / .15) : (p >= .85 ? math.sin(math.pi * (p - .85) / .15) * .6 : 0.0);
        final sx = 1 + .006 * breathe + .07 * squash - .04 * air;
        final sy = 1 + .014 * breathe - .08 * squash + .06 * air;

        return Opacity(
          opacity: Curves.easeOut.transform((e * 2.5).clamp(0, 1)),
          child: Transform.translate(
            offset: Offset(0, rise - 26 * air),
            child: Transform.rotate(
              angle: sway * (1 - air),
              alignment: Alignment.bottomCenter,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.diagonal3Values(sx, sy, 1),
                child: child,
              ),
            ),
          ),
        );
      },
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// Clips to the card's rounded shape, but leaves the space above the card open, so the pet's head
/// can rise over the top edge while its body stays inside the card.
class OpenTopCardClipper extends CustomClipper<Path> {
  const OpenTopCardClipper({this.radius = 20, this.above = 200});
  final double radius, above;

  @override
  Path getClip(Size size) => Path.combine(
        PathOperation.union,
        Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius))),
        Path()..addRect(Rect.fromLTRB(0, -above, size.width, radius)),
      );

  @override
  bool shouldReclip(OpenTopCardClipper old) => old.radius != radius || old.above != above;
}
