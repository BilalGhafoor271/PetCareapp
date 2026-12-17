import '../../../core/icons/solid_icons.dart';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../core/icons/line_icons.dart';
import '../../../data/content.dart';

/// EXP_CATS from content.json. The stored key 'vet' is shown as "Health care" (kept so saved expenses still load).
Map<String, String> expCats() => ((AppContent.instance.raw['EXP_CATS'] as Map?) ?? const {
      'vet': 'Health care',
      'meds': 'Medication',
      'food': 'Food',
      'insurance': 'Insurance',
      'grooming': 'Grooming',
      'other': 'Other',
    })
    .map((k, v) => MapEntry('$k', '$v'));

String expCatLabel(String key) => expCats()[key] ?? 'Other';

/// Category order used everywhere in the design: Food, Health care, Medication, Grooming, Insurance, Other.
const kCatOrder = ['food', 'vet', 'meds', 'grooming', 'insurance', 'other'];

/// Category keys in design order (any extra keys from content.json at the end).
List<String> orderedCats() {
  final all = expCats().keys.toList();
  return [...kCatOrder.where(all.contains), ...all.where((k) => !kCatOrder.contains(k))];
}

/// Icon colour per category (design `.ibox clay / sos / sky / sage / moss`; Other is plain ink).
Color catColor(BuildContext context, String cat) {
  final c = context.pp;
  return switch (cat) {
    'food' => c.clay,
    'vet' => c.sos,
    'meds' => c.sky,
    'grooming' => c.sage,
    'insurance' => c.moss,
    _ => c.ink,
  };
}

/// Icon for an expense category.
String catIcon(String cat) => switch (cat) {
      'food' => PPLineIcons.bowl,
      'vet' => PPLineIcons.heart,
      'meds' => PPLineIcons.pill,
      'grooming' => PPLineIcons.scissors,
      'insurance' => PPLineIcons.shield,
      _ => PPLineIcons.receipt,
    };

/// Bold filled icon for an expense category (the "Add spending" tiles on the Money tab).
String catSolidIcon(String cat) => switch (cat) {
      'food' => PPSolidIcons.bowl,
      'vet' => PPSolidIcons.kit,
      'meds' => PPSolidIcons.pill,
      'grooming' => PPSolidIcons.scissors,
      'insurance' => PPSolidIcons.shield,
      _ => PPSolidIcons.receipt,
    };

/// Bare category icon (design `.ibox` without `.solid`).
class CatIcon extends StatelessWidget {
  const CatIcon(this.cat, {super.key, this.size = 24, this.box = 30});
  final String cat;
  final double size;
  final double box;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: box,
        height: box,
        child: Align(alignment: Alignment.centerLeft, child: PPIcon(catIcon(cat), size: size, color: catColor(context, cat))),
      );
}

/// Big money number with dimmed cents, like "$142.40" in the design (`$142<span style="opacity:.45">.40</span>`).
class BigMoney extends StatelessWidget {
  const BigMoney(this.text, {super.key, required this.color, this.centsColor, this.centsOpacity = .45, this.size = 58});
  final String text; // already formatted
  final Color color;
  final Color? centsColor;
  final double centsOpacity;
  final double size;
  @override
  Widget build(BuildContext context) {
    final dot = text.lastIndexOf('.');
    final main = dot < 0 ? text : text.substring(0, dot);
    final cents = dot < 0 ? '' : text.substring(dot);
    final style = PPText.number(size, color: color).copyWith(height: 1);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: main, style: style),
        if (cents.isNotEmpty) TextSpan(text: cents, style: style.copyWith(color: centsColor ?? color.withValues(alpha: centsOpacity))),
      ]),
      maxLines: 1,
    );
  }
}

/// Dashed rounded box (design `.empty-photo`).
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, this.radius = 22, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final double radius;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _DashPainter(color: context.pp.line2, radius: radius),
        child: Padding(padding: padding, child: child),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter({required this.color, required this.radius});
  final Color color;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(.75));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, (d + 5).clamp(0, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color || old.radius != radius;
}

/// Small spend ring (design `ring(pct, size, stroke, colour, track, label)`).
class MoneyRing extends StatelessWidget {
  const MoneyRing({super.key, required this.value, required this.color, required this.track, this.size = 48, this.stroke = 5, required this.child});
  final double value;
  final Color color, track;
  final double size, stroke;
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RingPainter(value.clamp(0, 1).toDouble(), color, track, stroke), child: Center(child: child)),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.track, this.stroke);
  final double v, stroke;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 6.2832, false, p..color = track);
    if (v > 0) canvas.drawArc(r, -1.5708, 6.2832 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}

/// Shows a local photo (receipt or bill) with a fallback when the file is gone.
class LocalPhoto extends StatelessWidget {
  const LocalPhoto(this.path, {super.key, this.height = 160, this.width = double.infinity, this.radius = 16});
  final String path;
  final double height;
  final double width;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: width,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: c.soft, alignment: Alignment.center, child: PPIcon(PPIcons.receipt, color: c.muted, size: 22)),
        ),
      ),
    );
  }
}

/// "Thu, Dec 3" for this year, "Nov 25, 2025" for older dates (the design's list subtitles).
String moneyDate(DateTime d) {
  final now = DateTime.now();
  if (d.year != now.year) return '${_mon(d)} ${d.day}, ${d.year}';
  return '${_wd(d)}, ${_mon(d)} ${d.day}';
}

String _mon(DateTime d) => const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1];
String _wd(DateTime d) => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];

/// Parses a typed amount ("1,250.50", "$40") or returns null.
double? parseAmount(String s) {
  final v = double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), ''));
  return (v == null || v.isNaN) ? null : v;
}

/// Shows an amount for a text field without trailing ".00".
String amountText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
