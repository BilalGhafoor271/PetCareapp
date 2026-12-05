import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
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

/// Colours per expense category: (solid, soft background, text), following the design's
/// "Where it went" and "Recent" rows.
(Color, Color, Color) catColors(BuildContext context, String cat) {
  final c = context.pp;
  return switch (cat) {
    'food' => (c.tan, c.tanSoft, c.tanText),
    'meds' => (c.sky, c.skySoft, c.skyText),
    'grooming' => (c.leaf, c.leafSoft, c.leaf),
    'vet' => (c.amberText, c.amberSoft, c.amberText),
    'insurance' => (c.ink2, c.soft, c.ink),
    _ => (c.isDark ? const Color(0xFF5E6B5A) : const Color(0xFFC3CDB7), c.ground, c.ink2),
  };
}

/// Icon for an expense category.
String catIcon(String cat) => switch (cat) {
      'food' => PPIcons.food,
      'vet' => PPIcons.heart,
      'meds' => PPIcons.pill,
      'grooming' => PPIcons.paw,
      'insurance' => PPIcons.shield,
      _ => PPIcons.receipt,
    };

/// Icon box for an expense category.
class CatBox extends StatelessWidget {
  const CatBox(this.cat, {super.key, this.size = 40});
  final String cat;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (_, bg, fg) = catColors(context, cat);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
      child: PPIcon(catIcon(cat), size: size * .5, color: fg),
    );
  }
}

/// Bar chart of monthly spending. Bars grow in (staggered) unless Reduce Motion is on.
class MonthBars extends StatefulWidget {
  const MonthBars({super.key, required this.values, required this.labels, this.height = 96, required this.semantics});
  final List<double> values;
  final List<String> labels;
  final double height;
  final String semantics;
  @override
  State<MonthBars> createState() => _MonthBarsState();
}

class _MonthBarsState extends State<MonthBars> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: PPMotion.draw);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (PPMotion.reduced(context)) {
      _a.value = 1;
    } else if (!_a.isAnimating && _a.value == 0) {
      _a.forward();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final n = widget.values.length;
    return Semantics(
      label: widget.semantics,
      child: ExcludeSemantics(
        child: Column(children: [
          SizedBox(
            height: widget.height - 22,
            child: AnimatedBuilder(
              animation: _a,
              builder: (_, _) => CustomPaint(
                size: Size.infinite,
                painter: _BarsPainter(
                  values: widget.values,
                  t: _a.value,
                  normal: Colors.white.withValues(alpha: .22),
                  current: c.tan,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < n; i++)
              Expanded(
                child: Text(widget.labels[i],
                    textAlign: TextAlign.center,
                    style: PPText.text(12, weight: i == n - 1 ? 800 : 600, color: i == n - 1 ? Colors.white : const Color(0xFFB9CCBF))),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.values, required this.t, required this.normal, required this.current});
  final List<double> values;
  final double t;
  final Color normal, current;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    final maxV = values.fold(0.0, (a, b) => a > b ? a : b);
    final slot = size.width / n;
    final w = (slot - 10).clamp(6.0, 34.0);
    for (var i = 0; i < n; i++) {
      // staggered grow: each bar starts 0.07 of the run after the previous
      final start = i * .07, span = 1 - (n - 1) * .07;
      final local = ((t - start) / span).clamp(0.0, 1.0);
      final eased = PPMotion.drawCurve.transform(local);
      final full = maxV <= 0 ? 0.0 : values[i] / maxV * size.height;
      final h = (values[i] > 0 ? full.clamp(4.0, size.height) : 0.0) * eased;
      final x = slot * i + (slot - w) / 2;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - h, w, h), const Radius.circular(8));
      canvas.drawRRect(r, Paint()..color = i == n - 1 ? current : normal);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.t != t || old.values != values;
}

/// Big money number with smaller cents, like "$142.40" in the design.
class BigMoney extends StatelessWidget {
  const BigMoney(this.text, {super.key, required this.color, required this.centsColor, this.size = 40});
  final String text; // already formatted
  final Color color, centsColor;
  final double size;
  @override
  Widget build(BuildContext context) {
    final dot = text.lastIndexOf('.');
    final main = dot < 0 ? text : text.substring(0, dot);
    final cents = dot < 0 ? '' : text.substring(dot);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: main, style: PPText.display(size, spacing: -1, color: color)),
        if (cents.isNotEmpty) TextSpan(text: cents, style: PPText.display(size / 2, color: centsColor)),
      ]),
    );
  }
}

/// Shows a local photo (receipt or bill) with a fallback when the file is gone.
class LocalPhoto extends StatelessWidget {
  const LocalPhoto(this.path, {super.key, this.height = 160});
  final String path;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: c.soft, alignment: Alignment.center, child: PPIcon(PPIcons.photo, color: c.muted, size: 28)),
        ),
      ),
    );
  }
}

/// Parses a typed amount ("1,250.50", "$40") or returns null.
double? parseAmount(String s) {
  final v = double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), ''));
  return (v == null || v.isNaN) ? null : v;
}

/// Shows an amount for a text field without trailing ".00".
String amountText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
