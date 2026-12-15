import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../core/icons/line_icons.dart';

/// Small building blocks for the Health tab in the "unslopped" style:
/// corners by size (buttons 14, chips 10, tags 6, cards 20, inner tiles 12), no pills,
/// sentence case, quiet neutral surfaces and colour only for meaning.
class HR {
  HR._();
  static const card = 20.0, inner = 12.0, btn = 14.0, chip = 10.0, tag = 6.0;
}

/// Section header (mock `.sec`): 32 above, 12 below, Bricolage 600 20 and a quiet link on the right.
class HSec extends StatelessWidget {
  const HSec(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 32, 0, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(title, style: PPText.display(20, weight: 600, spacing: -.2, color: c.ink))),
        if (action != null)
          PPTap(
            onTap: onAction,
            semanticLabel: action,
            minSize: 0,
            child: Padding(padding: const EdgeInsets.only(left: 12, top: 4, bottom: 1), child: Text(action!, style: PPText.text(14, weight: 500, color: c.ink2))),
          ),
      ]),
    );
  }
}

/// Card (mock `.card`): surface, hairline, radius 20.
class HCard extends StatelessWidget {
  const HCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.onTap, this.semanticLabel});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(HR.card), border: Border.all(color: c.line)),
      child: child,
    );
    return onTap == null ? box : PPTap(onTap: onTap, semanticLabel: semanticLabel, child: box);
  }
}

/// List card (mock `.card.list`): rows separated by hairlines.
class HGroup extends StatelessWidget {
  const HGroup({super.key, required this.children, this.inset = 16});
  final List<Widget> children;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(HR.card), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Container(height: 1, color: c.line),
          Padding(padding: EdgeInsets.symmetric(horizontal: inset), child: children[i]),
        ],
      ]),
    );
  }
}

/// List row (mock `.li`): 20 pt muted icon, 15.5/500 title, 13 grey line, an end text and a chevron.
class HRow extends StatelessWidget {
  const HRow({super.key, required this.icon, required this.title, this.subtitle, this.end, this.endColor, this.onTap});
  final String icon;
  final String title;
  final String? subtitle;
  final String? end;
  final Color? endColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 62),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          PPIcon(icon, size: 20, color: c.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: PPText.text(15.5, weight: 500, color: c.ink)),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(13, weight: 400, color: c.muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ),
            ]),
          ),
          if (end != null) ...[
            const SizedBox(width: 8),
            Text(end!, style: PPText.text(14, weight: endColor == null ? 400 : 600, color: endColor ?? c.muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ],
          const SizedBox(width: 8),
          PPIcon(PPLineIcons.chev, size: 16, color: c.muted),
        ]),
      ),
    );
    return onTap == null ? row : PPTap(onTap: onTap, semanticLabel: title, child: row);
  }
}

/// Tag (mock `.tag`): radius 6, 12.5/600. [tone]: 'good' (moss), 'late' (clay), 'watch' (amber) or neutral.
class HTag extends StatelessWidget {
  const HTag(this.text, {super.key, this.tone});
  final String text;
  final String? tone;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final (bg, fg) = switch (tone) {
      'good' => (c.mossT, c.moss),
      'late' => (c.clayT, c.clay),
      'watch' => (c.amberT, c.amber),
      _ => (c.soft, c.ink2),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(HR.tag)),
      child: Text(text, maxLines: 1, style: PPText.text(12.5, weight: 600, color: fg).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

/// Chip (radius 10). Selected = ink fill.
class HChip extends StatelessWidget {
  const HChip(this.label, {super.key, required this.selected, required this.onTap, this.leading});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      minSize: 0,
      child: AnimatedContainer(
        duration: PPMotion.reduced(context) ? Duration.zero : PPMotion.select,
        height: 36,
        padding: EdgeInsets.fromLTRB(leading == null ? 12 : 4, 0, 12, 0),
        decoration: BoxDecoration(
          color: selected ? c.ink : c.surface,
          borderRadius: BorderRadius.circular(HR.chip),
          border: Border.all(color: selected ? c.ink : c.line2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Text(label, style: PPText.text(14.5, weight: 500, color: selected ? c.onInk : c.ink)),
        ]),
      ),
    );
  }
}

/// Pet chips (mock `.pets`): photo on its tint in a radius-8 square, name; the active pet is ink.
class HPetChips extends StatelessWidget {
  const HPetChips({super.key});

  @override
  Widget build(BuildContext context) {
    final pets = context.app.pets;
    if (pets.pets.length < 2) return const SizedBox.shrink();
    final active = pets.active?.id;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: [
        for (final p in pets.pets) ...[
          HChip(
            p.name,
            selected: p.id == active,
            onTap: () => context.appRead.pets.select(p.id),
            leading: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: hexColor(petTint(p.species, name: p.name, chosen: p.photoBg)), borderRadius: BorderRadius.circular(8)),
              clipBehavior: Clip.antiAlias,
              child: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 28, background: null, animate: false, label: p.name),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ]),
    );
  }
}

/// '#F8E6B8' → Color.
Color hexColor(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16) ?? 0xFFF8E6B8);
}

/// Segmented control (mock `.seg`): radius 14 outside, 10 inside, 40 tall segments.
class HSegmented<T> extends StatelessWidget {
  const HSegmented({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final i = options.indexWhere((o) => o.$1 == value).clamp(0, options.length - 1);
    final reduced = PPMotion.reduced(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(HR.btn)),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / options.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: reduced ? Duration.zero : PPMotion.slide,
            curve: PPMotion.slideCurve,
            left: i * w,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(
                color: c.isDark ? c.surface3 : c.surface,
                borderRadius: BorderRadius.circular(HR.chip),
                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
              ),
            ),
          ),
          Row(children: [
            for (var k = 0; k < options.length; k++)
              Expanded(
                child: PPTap(
                  onTap: () => onChanged(options[k].$1),
                  selected: k == i,
                  semanticLabel: options[k].$2,
                  minSize: 0,
                  child: Center(
                    child: ExcludeSemantics(
                      child: Text(options[k].$2, style: PPText.text(15, weight: k == i ? 600 : 500, color: k == i ? c.ink : c.ink2)),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Button (radius 14). [primary] = ink fill; otherwise surface with a hairline.
class HButton extends StatelessWidget {
  const HButton(this.label, {super.key, required this.onTap, this.icon, this.primary = false, this.height = 48});
  final String label;
  final String? icon;
  final VoidCallback onTap;
  final bool primary;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final fg = primary ? c.onInk : c.ink;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: primary ? c.ink : c.surface,
          borderRadius: BorderRadius.circular(HR.btn),
          border: primary ? null : Border.all(color: c.line2),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[PPIcon(icon!, size: 18, color: fg), const SizedBox(width: 8)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(15, weight: 600, color: fg))),
        ]),
      ),
    );
  }
}

/// Small inline button (radius 10, 32 tall) for list rows ("Give").
class HSmallButton extends StatelessWidget {
  const HSmallButton(this.label, {super.key, required this.onTap, this.icon});
  final String label;
  final String? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(HR.chip), border: Border.all(color: c.line2)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 14, color: c.ink), const SizedBox(width: 6)],
          Text(label, style: PPText.text(13.5, weight: 600, color: c.ink)),
        ]),
      ),
    );
  }
}

/// Text with a yolk highlighter under its lower third (mock `u` with `linear-gradient(transparent 70%, accent 70%)`).
class YolkUnderline extends StatelessWidget {
  const YolkUnderline({super.key, required this.text, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _YolkPainter(context.pp.isDark), child: Text(text, style: style));
}

class _YolkPainter extends CustomPainter {
  _YolkPainter(this.dark);
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height * .64;
    canvas.drawRect(Rect.fromLTRB(-1, top, size.width + 1, size.height * .94), Paint()..color = dark ? PPColors.yolk.withValues(alpha: .55) : PPColors.yolk);
  }

  @override
  bool shouldRepaint(_YolkPainter o) => o.dark != dark;
}

/// The weight line (mock `.chart`): healthy range band, a smooth ink line, a hairline floor and a yolk dot
/// on the latest weigh-in, with month labels under it. Values are in the user's unit.
class WeightTrend extends StatelessWidget {
  const WeightTrend({super.key, required this.points, required this.unit, this.target, this.height = 90});
  final List<(DateTime, double)> points;
  final String unit;
  final (double, double)? target;
  final double height;

  List<String> _months() {
    final a = points.first.$1, b = points.last.$1;
    final months = <DateTime>[];
    var m = DateTime(a.year, a.month);
    while (!m.isAfter(DateTime(b.year, b.month))) {
      months.add(m);
      m = DateTime(m.year, m.month + 1);
    }
    if (months.length < 2) return [Fmt.date(a), Fmt.date(b)];
    final step = (months.length / 5).ceil();
    final picked = [for (var i = 0; i < months.length; i += step) months[i]];
    if (picked.last != months.last) picked.add(months.last);
    return picked.map((d) => Fmt.monthName(d.month)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    if (points.length < 2) {
      return SizedBox(height: height * .6, child: Center(child: Text('Add two weights to see a trend', style: PPText.text(13, color: c.muted))));
    }
    final reduced = PPMotion.reduced(context);
    final label = 'Weight from ${points.first.$2.toStringAsFixed(1)} to ${points.last.$2.toStringAsFixed(1)} $unit between ${Fmt.date(points.first.$1)} and ${Fmt.date(points.last.$1)}';
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: reduced ? 1 : 0, end: 1),
            duration: PPMotion.draw,
            curve: PPMotion.drawCurve,
            builder: (_, v, _) => CustomPaint(
              size: Size(double.infinity, height),
              painter: _TrendPainter(points: points, target: target, progress: v, ink: c.ink, band: c.mossT, floor: c.line, ground: c.surface),
            ),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final m in _months()) Text(m, style: PPText.text(12, weight: 400, color: c.muted)),
          ]),
        ]),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.points, required this.target, required this.progress, required this.ink, required this.band, required this.floor, required this.ground});
  final List<(DateTime, double)> points;
  final (double, double)? target;
  final double progress;
  final Color ink, band, floor, ground;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    var lo = points.map((p) => p.$2).reduce(math.min);
    var hi = points.map((p) => p.$2).reduce(math.max);
    if (target != null) {
      lo = math.min(lo, target!.$1);
      hi = math.max(hi, target!.$2);
    }
    final pad = math.max((hi - lo) * .18, .2);
    lo -= pad;
    hi += pad;
    const top = 8.0, bottom = 4.0, left = 6.0, right = 8.0;
    double yOf(double v) => top + (hi - v) / (hi - lo) * (h - top - bottom);
    final x0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final x1 = math.max(points.last.$1.millisecondsSinceEpoch.toDouble(), x0 + 1);
    final pts = [for (final p in points) Offset(left + (p.$1.millisecondsSinceEpoch - x0) / (x1 - x0) * (w - left - right), yOf(p.$2))];

    // healthy range band
    if (target != null) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0, yOf(target!.$2), w, yOf(target!.$1)), const Radius.circular(4)), Paint()..color = band);
    }
    // floor
    canvas.drawLine(Offset(0, h - .5), Offset(w, h - .5), Paint()
      ..color = floor
      ..strokeWidth = 1);

    // smooth line through every weigh-in (Catmull-Rom as cubic Béziers, clamped so it never overshoots much)
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = i == 0 ? pts[i] : pts[i - 1];
      final p1 = pts[i], p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : p2;
      const k = 1 / 6;
      final c1 = Offset(p1.dx + (p2.dx - p0.dx) * k, p1.dy + (p2.dy - p0.dy) * k);
      final c2 = Offset(p2.dx - (p3.dx - p1.dx) * k, p2.dy - (p3.dy - p1.dy) * k);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    if (progress < 1) return;
    final last = pts.last;
    canvas.drawCircle(last, 5, Paint()..color = PPColors.yolk);
    canvas.drawCircle(
      last,
      5,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.progress != progress || o.points != points || o.ink != ink || o.band != band || o.target != target;
}
