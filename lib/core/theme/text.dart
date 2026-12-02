import 'package:material_ui/material_ui.dart';

/// Type scale from the design ("Type" card):
/// Bricolage Grotesque for titles and numbers, Figtree for everything else.
/// Both fonts are bundled (assets/fonts) and are variable fonts, so the weight is also set as a 'wght' variation.
class PPText {
  PPText._();

  static TextStyle _disp(double size, double height, {double weight = 800, double spacing = 0, Color? color}) => TextStyle(
        fontFamily: 'Bricolage',
        fontSize: size,
        height: height / size,
        letterSpacing: spacing,
        fontWeight: _fw(weight),
        fontVariations: [FontVariation('wght', weight)],
        color: color,
      );

  static TextStyle _body(double size, double height, {double weight = 500, Color? color}) => TextStyle(
        fontFamily: 'Figtree',
        fontSize: size,
        height: height / size,
        fontWeight: _fw(weight),
        fontVariations: [FontVariation('wght', weight)],
        color: color,
      );

  static FontWeight _fw(double w) => FontWeight.values[((w / 100).round() - 1).clamp(0, 8)];

  /// Large title · Bricolage 800 · 34/38
  static final largeTitle = _disp(34, 38, spacing: -0.8);

  /// Screen title · Bricolage 800 · 26/30
  static final screenTitle = _disp(26, 30, spacing: -0.5);

  /// Section · Bricolage 800 · 20/24
  static final section = _disp(20, 24);

  /// Headline and buttons · Figtree 800 · 17/22
  static final headline = _body(17, 22, weight: 800);

  /// Body text for advice · Figtree 500 · 16/23
  static final body = _body(16, 23);

  /// Strong list text · Figtree 700 · 16/21
  static final bodyStrong = _body(16, 21, weight: 700);

  /// Secondary and captions · Figtree 600 · 13/18 (apply muted colour)
  static final caption = _body(13, 18, weight: 600);

  /// Small labels above fields · Figtree 700 · 14
  static final label = _body(14, 19, weight: 700);

  /// Tab labels (minimum) · Figtree 700 · 11
  static final tab = _body(11, 14, weight: 700);

  /// Overline like "HOW URGENT" · Figtree 800 · 12 with tracking
  static final overline = _body(12, 16, weight: 800).copyWith(letterSpacing: 0.4);

  /// Numbers always use the display face.
  static TextStyle number(double size, {double weight = 800, Color? color}) =>
      _disp(size, size * 1.1, weight: weight, spacing: size >= 26 ? -0.8 : -0.3, color: color);

  /// Any display (Bricolage) size, e.g. hero titles.
  static TextStyle display(double size, {double? height, double weight = 800, double spacing = 0, Color? color}) =>
      _disp(size, height ?? size * 1.08, weight: weight, spacing: spacing, color: color);

  /// Any body (Figtree) size.
  static TextStyle text(double size, {double weight = 500, double? height, Color? color}) =>
      _body(size, height ?? size * 1.4, weight: weight, color: color);
}
