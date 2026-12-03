import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../health_store.dart';

/// The pet the Health screens are showing (the app's active pet).
Pet? healthPet(BuildContext context) => context.app.pets.active;

/// Date picker in the app theme. Returns null when cancelled.
Future<DateTime?> pickDate(BuildContext context, DateTime initial, {DateTime? first, DateTime? last}) => showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first ?? DateTime(2000),
      lastDate: last ?? DateTime.now().add(const Duration(days: 365 * 5)),
    );

/// Time picker returning 'HH:mm'.
Future<String?> pickTime(BuildContext context, String? hhmm) async {
  final p = (hhmm ?? '08:00').split(':');
  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 8, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0));
  if (t == null) return null;
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// '19:00' → '7:00 PM'
String fmtHm(String? hhmm) {
  if (hhmm == null || !hhmm.contains(':')) return '';
  final p = hhmm.split(':');
  return Fmt.time(DateTime(2000, 1, 1, int.tryParse(p[0]) ?? 0, int.tryParse(p[1]) ?? 0));
}

/// "In 3 days", "Due today", "2 days overdue"
String dueLabel(int days) => days < 0
    ? '${-days} ${days == -1 ? 'day' : 'days'} overdue'
    : days == 0
        ? 'Due today'
        : days == 1
            ? 'Tomorrow'
            : 'In $days days';

/// Badge colours for a due date.
PPBadge dueBadge(BuildContext context, int days, {String? text}) {
  final t = text ?? (days < 0 ? 'Overdue' : days == 0 ? 'Today' : '$days ${days == 1 ? 'day' : 'days'}');
  if (days < 0) return PPBadge.urgent(context, t);
  if (days <= 7) return PPBadge.warn(context, t);
  return PPBadge(t, background: context.pp.ground, color: context.pp.ink2);
}

/// Pet chips shown when the family has more than one pet.
class HealthPetSwitcher extends StatelessWidget {
  const HealthPetSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final pets = context.app.pets;
    if (pets.pets.length < 2) return const SizedBox.shrink();
    final c = context.pp;
    final active = pets.active?.id;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: [
        for (final p in pets.pets) ...[
          PPTap(
            onTap: () => context.appRead.pets.select(p.id),
            selected: p.id == active,
            semanticLabel: p.name,
            child: AnimatedContainer(
              duration: PPMotion.select,
              height: 44,
              padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
              decoration: BoxDecoration(color: p.id == active ? c.ink : c.surface, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                PetAvatar(spec: p.avatar, photo: p.photoPath, size: 34, background: '#EEF2E6', animate: false, label: p.name),
                const SizedBox(width: 8),
                Text(p.name, style: PPText.text(15, weight: 800, color: p.id == active ? c.onInk : c.ink)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ]),
    );
  }
}

/// Round 44 pt toggle used for care tasks (leaf when done).
class CareToggle extends StatelessWidget {
  const CareToggle({super.key, required this.done, required this.onTap, required this.label});
  final bool done;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      selected: done,
      semanticLabel: '${done ? 'Mark not done' : 'Mark done'}: $label',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: PPMotion.spring,
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: done ? c.leaf : Colors.transparent,
              shape: BoxShape.circle,
              border: done ? null : Border.all(color: c.isDark ? c.line : const Color(0xFFC3CDB7), width: 2),
            ),
            child: done ? Center(child: PPIcon(PPIcons.check, size: 18, color: Colors.white)) : null,
          ),
        ),
      ),
    );
  }
}

/// Wellness score ring (draws in once, 1.6 s).
class WellnessRing extends StatelessWidget {
  const WellnessRing({super.key, required this.score, this.size = 84});
  final int score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final reduced = PPMotion.reduced(context);
    final color = score >= 75 ? c.leaf : score >= 55 ? c.amberText : c.red;
    return Semantics(
      label: 'Wellness score $score out of 100',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduced ? score / 100 : 0, end: score / 100),
        duration: PPMotion.draw,
        curve: PPMotion.drawCurve,
        builder: (_, v, _) => SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(v, color, c.ground),
            child: Center(child: Text('${(v * 100).round()}', style: PPText.number(size * .32, color: c.ink))),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.track);
  final double v;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * .11;
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (v > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}

/// Weight line chart drawn with CustomPaint. Values are in the user's unit already.
/// With [interactive] the user can drag across to read each point.
class WeightChart extends StatefulWidget {
  const WeightChart({super.key, required this.points, required this.unit, this.target, this.height = 120, this.interactive = false});
  final List<(DateTime, double)> points;
  final String unit;
  final (double, double)? target;
  final double height;
  final bool interactive;

  @override
  State<WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<WeightChart> {
  int? _sel;

  void _pick(Offset pos, double width) {
    final n = widget.points.length;
    if (n == 0) return;
    final x0 = widget.points.first.$1.millisecondsSinceEpoch.toDouble();
    final x1 = widget.points.last.$1.millisecondsSinceEpoch.toDouble();
    final t = ((pos.dx - 8) / (width - 16)).clamp(0.0, 1.0) * (x1 - x0) + x0;
    var best = 0;
    for (var i = 1; i < n; i++) {
      if ((widget.points[i].$1.millisecondsSinceEpoch - t).abs() < (widget.points[best].$1.millisecondsSinceEpoch - t).abs()) best = i;
    }
    if (best != _sel) setState(() => _sel = best);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pts = widget.points;
    if (pts.length < 2) {
      return SizedBox(height: widget.height, child: Center(child: Text('Add two weights to see a trend.', style: PPText.caption.copyWith(color: c.muted))));
    }
    final first = pts.first.$2, last = pts.last.$2;
    final label = 'Weight from ${first.toStringAsFixed(1)} to ${last.toStringAsFixed(1)} ${widget.unit} between ${Fmt.date(pts.first.$1)} and ${Fmt.date(pts.last.$1)}.';
    final reduced = PPMotion.reduced(context);
    final sel = _sel ?? (widget.interactive ? pts.length - 1 : null);
    return Semantics(
      label: label,
      child: LayoutBuilder(builder: (context, box) {
        final chart = TweenAnimationBuilder<double>(
          tween: Tween(begin: reduced ? 1 : 0, end: 1),
          duration: PPMotion.draw,
          curve: PPMotion.drawCurve,
          builder: (_, v, _) => CustomPaint(
            size: Size(box.maxWidth, widget.height),
            painter: _WeightPainter(
              points: pts,
              target: widget.target,
              progress: v,
              selected: sel,
              line: c.leaf,
              band: c.soft,
              ink: c.ink,
              dot: c.surface,
              muted: c.muted,
              unit: widget.unit,
            ),
          ),
        );
        if (!widget.interactive) return chart;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (sel != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(8)),
                child: Text('${pts[sel].$2.toStringAsFixed(2)} ${widget.unit} · ${Fmt.dayLabel(pts[sel].$1)}', style: PPText.text(12, weight: 800, color: c.onInk)),
              ),
            ),
          GestureDetector(
            onHorizontalDragStart: (d) => _pick(d.localPosition, box.maxWidth),
            onHorizontalDragUpdate: (d) => _pick(d.localPosition, box.maxWidth),
            onTapDown: (d) => _pick(d.localPosition, box.maxWidth),
            child: chart,
          ),
        ]);
      }),
    );
  }
}

class _WeightPainter extends CustomPainter {
  _WeightPainter({required this.points, required this.target, required this.progress, required this.selected, required this.line, required this.band, required this.ink, required this.dot, required this.muted, required this.unit});
  final List<(DateTime, double)> points;
  final (double, double)? target;
  final double progress;
  final int? selected;
  final Color line, band, ink, dot, muted;
  final String unit;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 8.0, top = 22.0, bottom = 6.0;
    var lo = points.map((p) => p.$2).reduce(math.min);
    var hi = points.map((p) => p.$2).reduce(math.max);
    if (target != null) {
      lo = math.min(lo, target!.$1);
      hi = math.max(hi, target!.$2);
    }
    final span = math.max(hi - lo, .5);
    lo -= span * .12;
    hi += span * .12;
    final x0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final x1 = math.max(points.last.$1.millisecondsSinceEpoch.toDouble(), x0 + 1);
    final h = size.height - top - bottom;
    Offset at(int i) => Offset(padX + (points[i].$1.millisecondsSinceEpoch - x0) / (x1 - x0) * (size.width - padX * 2), top + (1 - (points[i].$2 - lo) / (hi - lo)) * h);
    double yOf(double v) => top + (1 - (v - lo) / (hi - lo)) * h;

    if (target != null) {
      final r = RRect.fromRectAndRadius(Rect.fromLTRB(0, yOf(target!.$2), size.width, yOf(target!.$1)), const Radius.circular(8));
      canvas.drawRRect(r, Paint()..color = band);
      final tp = TextPainter(
        text: TextSpan(text: 'Target ${_n(target!.$1)}–${_n(target!.$2)} $unit', style: PPText.text(11, weight: 700, color: muted)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(6, math.max(0, yOf(target!.$2) - tp.height - 2)));
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      final a = at(i - 1), b = at(i);
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress);
    if (progress >= 1) {
      final fill = Path.from(path)
        ..lineTo(at(points.length - 1).dx, size.height)
        ..lineTo(at(0).dx, size.height)
        ..close();
      canvas.drawPath(fill, Paint()..color = line.withValues(alpha: .08));
    }
    canvas.drawPath(
      drawn,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    final si = selected ?? points.length - 1;
    if (progress >= 1) {
      final p = at(si);
      if (selected != null) {
        final dash = Paint()
          ..color = ink
          ..strokeWidth = 1.5;
        for (var y = top - 4; y < size.height; y += 6) {
          canvas.drawLine(Offset(p.dx, y), Offset(p.dx, math.min(y + 3, size.height)), dash);
        }
      }
      canvas.drawCircle(p, 6, Paint()..color = dot);
      canvas.drawCircle(
        p,
        6,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  bool shouldRepaint(_WeightPainter o) => o.progress != progress || o.selected != selected || o.points != points || o.line != line;
}

/// Weight entries converted to the user's unit for [WeightChart].
List<(DateTime, double)> weightPoints(HealthStore h, String petId, String unit, {int? days}) {
  final since = days == null ? null : DateTime.now().subtract(Duration(days: days));
  return h.weights(petId).where((w) => since == null || w.date.isAfter(since)).map((w) => (w.date, Fmt.fromKg(w.kg, unit))).toList();
}

(double, double)? targetInUnit(HealthStore h, String petId, String unit) {
  final t = h.target(petId);
  return t == null ? null : (Fmt.fromKg(t.$1, unit), Fmt.fromKg(t.$2, unit));
}

/// "Healthy range" / "Above target" / "Below target" badge, or null without a target.
Widget? weightBadge(BuildContext context, HealthStore h, String petId) {
  final kg = h.latestWeight(petId), t = h.target(petId);
  if (kg == null || t == null) return null;
  if (kg < t.$1) return PPBadge.warn(context, 'Below target');
  if (kg > t.$2) return PPBadge.warn(context, 'Above target');
  return PPBadge.ok(context, 'Healthy range');
}

/// A card section title with an optional small pill action on the right.
class CardTitle extends StatelessWidget {
  const CardTitle(this.title, {super.key, this.action, this.onAction, this.trailing});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Expanded(child: Text(title, style: PPText.section.copyWith(color: context.pp.ink))),
          ?trailing,
          if (action != null) ...[const SizedBox(width: 8), PPPillButton(action!, onTap: onAction)],
        ]),
      );
}
