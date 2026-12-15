import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/avatar/avatar_catalog.dart';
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
    if (isAppPicture(photo)) {
      return appPicture(photo!, fit: BoxFit.contain, alignment: Alignment.bottomRight, height: height, cacheHeight: (height * dpr).round());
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

/// Brings the hero pet to life. It pops up into the card when shown, then breathes and sways, and
/// every few seconds does a little trick with its whole body: a happy double bounce, an excited
/// wiggle with sparkles, a curious peek toward the speech bubble, a jelly wobble, a love squish with
/// floating hearts, a little dance, a big stretch and shake, a sniff, or a surprised jump. A soft
/// shadow under its feet shrinks when it is in the air. A tap ([hops] goes up) makes it hop high and
/// wiggle. Everything stays still with Reduce Motion.
class LivelyPet extends StatefulWidget {
  const LivelyPet({super.key, required this.child, this.hops = 0});
  final Widget child;

  /// Increase to make the pet hop once (then wiggle).
  final int hops;

  @override
  State<LivelyPet> createState() => _LivelyPetState();
}

enum _Trick { bounce, wiggle, peek, jelly, love, dance, stretch, sniff, surprise }

class _LivelyPetState extends State<LivelyPet> with TickerProviderStateMixin {
  static const _order = [
    _Trick.bounce, _Trick.love, _Trick.peek, _Trick.dance, _Trick.wiggle,
    _Trick.stretch, _Trick.sniff, _Trick.jelly, _Trick.surprise,
  ];
  static const _lengths = {
    _Trick.bounce: 1300,
    _Trick.wiggle: 1200,
    _Trick.peek: 1900,
    _Trick.jelly: 1000,
    _Trick.love: 1900,
    _Trick.dance: 1600,
    _Trick.stretch: 1700,
    _Trick.sniff: 1400,
    _Trick.surprise: 900,
  };

  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  late final _idle = AnimationController(vsync: this, duration: const Duration(seconds: 11))..repeat();
  late final _trick = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  final _rand = math.Random();
  _Trick? _current;
  int _played = 0;
  Timer? _next;
  bool _started = false, _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _still = PPMotion.reduced(context);
    if (_still) {
      _enter.value = 1;
      _idle.stop();
    } else {
      _enter.forward().whenComplete(() => _schedule(900));
    }
  }

  /// The next trick in a few seconds (a little random, so it never feels mechanical).
  void _schedule([int? ms]) {
    _next?.cancel();
    if (_still || !mounted) return;
    _next = Timer(Duration(milliseconds: ms ?? 3200 + _rand.nextInt(2800)), () => _play(_order[_played++ % _order.length]));
  }

  void _play(_Trick t) {
    if (!mounted || _still) return;
    _next?.cancel();
    setState(() => _current = t);
    _trick.duration = Duration(milliseconds: _lengths[t]!);
    _trick.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() => _current = null);
      _schedule();
    });
  }

  @override
  void didUpdateWidget(LivelyPet old) {
    super.didUpdateWidget(old);
    if (widget.hops > old.hops && !_still) {
      _next?.cancel();
      _trick.stop();
      _current = null;
      _hop.forward(from: 0).whenComplete(() => _play(_Trick.wiggle));
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _enter.dispose();
    _hop.dispose();
    _idle.dispose();
    _trick.dispose();
    super.dispose();
  }

  static double _bump(double p, double a, double b) => p <= a || p >= b ? 0 : math.sin(math.pi * (p - a) / (b - a));

  /// 0 → 1 → hold → 0, for moves that lean somewhere and come back.
  static double _holdEnvelope(double p) {
    if (p < .25) return Curves.easeOutCubic.transform(p / .25);
    if (p > .75) return Curves.easeInOutCubic.transform((1 - p) / .25);
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_enter, _hop, _idle, _trick]),
      builder: (context, child) {
        // pop up from below the card's edge, with a little overshoot
        final e = _enter.value;
        final rise = (1 - Curves.easeOutBack.transform(e)) * 90;

        // idle: breathing (3.67 s) and a gentle sway (5.5 s), both repeat inside the 11 s loop
        final t = _idle.value * 11;
        final breathe = math.sin(2 * math.pi * t / (11 / 3));
        var rot = math.sin(2 * math.pi * t / 5.5) * .02;
        var sx = 1 + .008 * breathe, sy = 1 + .018 * breathe;
        var dx = 0.0, air = 0.0, skew = 0.0, sparkle = 0.0, hearts = 0.0;

        // tap: squash, stretch high into the air, land with a small squash
        final h = _hop.value;
        if (_hop.isAnimating) {
          final up = _bump(h, .15, .85);
          final squash = h <= .15 ? math.sin(math.pi * h / .15) : (h >= .85 ? math.sin(math.pi * (h - .85) / .15) * .6 : 0.0);
          air += 34 * up;
          sx += .09 * squash - .05 * up;
          sy += -.1 * squash + .08 * up;
          rot *= 1 - up;
        }

        final p = _trick.value;
        switch (_current) {
          case _Trick.bounce: // two happy hops, the second smaller
            final q = p < .55 ? p / .55 : (p - .55) / .45;
            final big = p < .55 ? 1.0 : .55;
            final up = _bump(q, .18, .82);
            final squash = q <= .18 ? math.sin(math.pi * q / .18) : (q >= .82 ? math.sin(math.pi * (q - .82) / .18) : 0.0);
            air += 20 * big * up;
            sx += (.08 * squash - .04 * up) * big;
            sy += (-.09 * squash + .07 * up) * big;
          case _Trick.wiggle: // excited side-to-side shake from the feet, fading out
            final fade = 1 - Curves.easeIn.transform(p);
            rot += math.sin(p * math.pi * 8) * .14 * fade;
            sy += .03 * math.sin(p * math.pi * 4).abs() * fade;
            sparkle = _bump(p, 0, 1);
          case _Trick.peek: // leans toward the speech bubble, curious, with a little nod
            final env = _holdEnvelope(p);
            dx -= 12 * env;
            rot -= .12 * env + math.sin(p * math.pi * 6) * .025 * env;
            sy += .02 * env;
          case _Trick.jelly: // wobbles like jelly, settling down
            final fade = 1 - p;
            skew = math.sin(p * math.pi * 6) * .16 * fade;
            sx += math.sin(p * math.pi * 6 + math.pi / 2) * .04 * fade;
            sy -= math.sin(p * math.pi * 6 + math.pi / 2) * .04 * fade;
          case _Trick.love: // squishes happily with little hearts floating up
            final env = _holdEnvelope(p);
            sx += .06 * env;
            sy -= .04 * env;
            rot += math.sin(p * math.pi * 4) * .05 * env;
            hearts = p;
          case _Trick.dance: // rocks left and right, a tiny hop on every beat
            final env = _holdEnvelope(p);
            rot += math.sin(p * math.pi * 4) * .13 * env;
            dx += math.sin(p * math.pi * 4) * 8 * env;
            air += 9 * math.sin(p * math.pi * 8).abs() * env;
          case _Trick.stretch: // grows tall in a big stretch, then shakes it off
            final tall = _bump(p, 0, .55);
            sy += .13 * tall;
            sx -= .05 * tall;
            final shake = _bump(p, .55, 1);
            rot += math.sin((p - .55) * math.pi * 14) * .07 * shake;
            sx += .03 * shake * math.sin((p - .55) * math.pi * 14).abs();
          case _Trick.sniff: // leans forward and sniffs with quick little bobs
            final env = _holdEnvelope(p);
            dx -= 7 * env;
            rot -= .05 * env;
            sy += math.sin(p * math.pi * 14) * .018 * env;
            sx -= math.sin(p * math.pi * 14) * .01 * env;
          case _Trick.surprise: // a startled jump, tall and stiff, then a soft landing
            final up = _bump(p, .08, .6);
            final land = _bump(p, .6, .85);
            air += 28 * up;
            sy += .14 * up - .07 * land;
            sx += -.07 * up + .07 * land;
            sparkle = _bump(p, .05, .7);
          case null:
            break;
        }

        final shadowScale = (1 - air / 60).clamp(.45, 1.0);

        return Opacity(
          opacity: Curves.easeOut.transform((e * 2.5).clamp(0, 1)),
          child: Stack(clipBehavior: Clip.none, children: [
            // soft ground shadow
            Positioned(
              left: 0,
              right: 0,
              bottom: 2,
              child: Center(
                child: Transform.scale(
                  scaleX: shadowScale,
                  scaleY: shadowScale,
                  child: Container(
                    width: 96,
                    height: 12,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .16 * shadowScale), blurRadius: 10, spreadRadius: 1)],
                    ),
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(dx, rise - air),
              child: Transform.rotate(
                angle: rot,
                alignment: Alignment.bottomCenter,
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.diagonal3Values(sx, sy, 1)..setEntry(0, 1, skew),
                  child: child,
                ),
              ),
            ),
            if (sparkle > 0) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _SparklePainter(sparkle)))),
            if (hearts > 0) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _HeartPainter(hearts)))),
          ]),
        );
      },
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// Little four-point stars that pop around the pet's head during a wiggle or a spin.
class _SparklePainter extends CustomPainter {
  const _SparklePainter(this.t);
  final double t; // 0..1..0

  static const _spots = [(.18, .18, 9.0), (.84, .12, 7.0), (.08, .48, 6.0), (.92, .42, 8.0)];

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _spots.length; i++) {
      final (x, y, r) = _spots[i];
      final k = (t * 1.3 - i * .1).clamp(0.0, 1.0);
      if (k <= 0) continue;
      final c = Offset(size.width * x, size.height * y - 6 * k);
      final s = r * math.sin(math.pi * k).abs();
      final path = Path()
        ..moveTo(c.dx, c.dy - s)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + s, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + s)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - s, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - s);
      canvas.drawPath(path, Paint()..color = (i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFF5C443)).withValues(alpha: .95));
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.t != t;
}

/// Small pink hearts that float up from the pet and fade, one after another.
class _HeartPainter extends CustomPainter {
  const _HeartPainter(this.t);
  final double t;

  static const _hearts = [(.30, 9.0, 0.0), (.62, 12.0, .18), (.45, 8.0, .34), (.75, 7.0, .48)];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, r, delay) in _hearts) {
      final k = ((t - delay) / .52).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      final c = Offset(size.width * x + math.sin(k * math.pi * 3) * 6, size.height * (.42 - .38 * k));
      final s = r * (k < .2 ? k / .2 : 1);
      final path = Path()
        ..moveTo(c.dx, c.dy + s)
        ..cubicTo(c.dx - s * 1.6, c.dy - s * .2, c.dx - s * .7, c.dy - s * 1.3, c.dx, c.dy - s * .45)
        ..cubicTo(c.dx + s * .7, c.dy - s * 1.3, c.dx + s * 1.6, c.dy - s * .2, c.dx, c.dy + s);
      canvas.drawPath(path, Paint()..color = const Color(0xFFF0607E).withValues(alpha: (1 - k) * .95));
    }
  }

  @override
  bool shouldRepaint(_HeartPainter old) => old.t != t;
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
