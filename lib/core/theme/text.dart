import 'package:material_ui/material_ui.dart';

/// Type scale from the design ("Type" card):
/// Bricolage Grotesque for titles and numbers, Figtree for everything else.
/// Both fonts are bundled (assets/fonts) and are variable fonts, so the weight is also set as a 'wght' variation.
class PPText {
  PPText._();

  static TextStyle _disp(double size, double height, {double weight = 700, double spacing = 0, Color? color}) => TextStyle(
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

  // ---- design v2 scale (Petlee_Redesign.html · Typography)
  /// d1 · Bricolage 700 · 40, tight (hero words like "Meet Milo.")
  static final d1 = _disp(40, 39.2, weight: 700, spacing: -1.4);

  /// d2 · Bricolage 700 · 32 (tab titles, big screen titles)
  static final d2 = _disp(32, 32.6, weight: 700, spacing: -0.96);

  /// d3 · Bricolage 700 · 24 (sub-screen headlines, big numbers)
  static final d3 = _disp(24, 25.9, weight: 700, spacing: -0.6);

  /// h3 · Bricolage 600 · 19 (section titles)
  static final h3 = _disp(19, 21.9, weight: 600, spacing: -0.38);

  /// h4 · Figtree 700 · 15.5 (card titles, list titles)
  static final h4 = _body(15.5, 20, weight: 700).copyWith(letterSpacing: -0.15);

  /// p · Figtree 500 · 14.5/1.5 (body text; use ink2)
  static final p = _body(14.5, 21.75);

  /// sm · Figtree 500 · 13/1.45 (secondary text; use ink2)
  static final sm = _body(13, 18.85);

  /// xs · Figtree 500 · 12/1.4 (captions; use ink3)
  static final xs = _body(12, 16.8);

  /// eyebrow · Figtree 700 · 12 (small overlines like "PROFILE READY")
  static final eyebrow = _body(12, 16, weight: 700).copyWith(letterSpacing: .24);

  // ---- older names, mapped onto the new scale
  /// Large title (tab screens) = d2
  static final largeTitle = d2;

  /// Screen title = d3
  static final screenTitle = d3;

  /// Section = h3
  static final section = h3;

  /// Headline and buttons · Figtree 700 · 16
  static final headline = _body(16, 21, weight: 700).copyWith(letterSpacing: -0.16);

  /// Body text = p
  static final body = p;

  /// Strong list text · Figtree 600 · 15 (list row titles)
  static final bodyStrong = _body(15, 19.5, weight: 600).copyWith(letterSpacing: -0.15);

  /// Secondary and captions · Figtree 500 · 12.5 (apply muted colour)
  static final caption = _body(12.5, 17, weight: 500);

  /// Small labels above fields · Figtree 600 · 13 (ink2)
  static final label = _body(13, 18, weight: 600);

  /// Tab labels · Figtree 700 · 13.5
  static final tab = _body(13.5, 17, weight: 700);

  /// Overline like "HOW URGENT" · Figtree 700 · 12 with tracking
  static final overline = eyebrow;

  /// Numbers always use the display face.
  static TextStyle number(double size, {double weight = 600, Color? color}) =>
      _disp(size, size * 1.1, weight: weight, spacing: -0.03 * size, color: color).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Any display (Bricolage) size, e.g. hero titles.
  static TextStyle display(double size, {double? height, double weight = 700, double spacing = 0, Color? color}) =>
      _disp(size, height ?? size * 1.08, weight: weight, spacing: spacing, color: color);

  /// Any body (Figtree) size.
  static TextStyle text(double size, {double weight = 500, double? height, Color? color}) =>
      _body(size, height ?? size * 1.4, weight: weight, color: color);
}
