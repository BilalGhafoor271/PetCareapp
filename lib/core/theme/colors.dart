import 'package:material_ui/material_ui.dart';

/// PawPilot colour tokens. One meaning per colour (see design/PawPilot-Design.html, "Color · one meaning each"):
///  - tan (Tangerine): the ONE next action on a screen (use at most once per screen)
///  - sky: AI only
///  - leaf: healthy / done
///  - red (Alarm): emergency only
/// Use them through `context.pp` (e.g. `context.pp.ink`) so dark mode works automatically.
@immutable
class PPColors extends ThemeExtension<PPColors> {
  const PPColors({
    required this.ground,
    required this.surface,
    required this.soft,
    required this.line,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.tan,
    required this.tanSoft,
    required this.tanText,
    required this.sky,
    required this.skySoft,
    required this.skyText,
    required this.leaf,
    required this.leafSoft,
    required this.amberSoft,
    required this.amberText,
    required this.red,
    required this.redSoft,
    required this.redText,
    required this.onInk,
    required this.isDark,
  });

  final Color ground, surface, soft, line, ink, ink2, muted;
  final Color tan, tanSoft, tanText;
  final Color sky, skySoft, skyText;
  final Color leaf, leafSoft;
  final Color amberSoft, amberText;
  final Color red, redSoft, redText;

  /// Text/icon colour to use on top of [ink] backgrounds.
  final Color onInk;
  final bool isDark;

  static const light = PPColors(
    ground: Color(0xFFEEF2E6),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFF1F5EA),
    line: Color(0xFFDCE3D2),
    ink: Color(0xFF1F3A2E),
    ink2: Color(0xFF4C5C51),
    muted: Color(0xFF5B6B60),
    tan: Color(0xFFFF8A3D),
    tanSoft: Color(0xFFFFE6D3),
    tanText: Color(0xFFA54B14),
    sky: Color(0xFF2C6FBF),
    skySoft: Color(0xFFDCEAF8),
    skyText: Color(0xFF1F4F8A),
    leaf: Color(0xFF2F7A4F),
    leafSoft: Color(0xFFE3EAD8),
    amberSoft: Color(0xFFFCEFD2),
    amberText: Color(0xFF7A4E00),
    red: Color(0xFFB42318),
    redSoft: Color(0xFFFDE4E1),
    redText: Color(0xFF9B1C12),
    onInk: Color(0xFFFFFFFF),
    isDark: false,
  );

  /// "Dark appearance" values from the design system.
  static const dark = PPColors(
    ground: Color(0xFF111A15),
    surface: Color(0xFF1A2620),
    soft: Color(0xFF22302A),
    line: Color(0xFF2C3B33),
    ink: Color(0xFFE8EFE6),
    ink2: Color(0xFFB9C8BE),
    muted: Color(0xFF9DB0A3),
    tan: Color(0xFFFF9A57),
    tanSoft: Color(0xFF3A2A1E),
    tanText: Color(0xFFFFB98A),
    sky: Color(0xFF7FB3EE),
    skySoft: Color(0xFF1C2B3D),
    skyText: Color(0xFFA9CBF3),
    leaf: Color(0xFF6FBF8E),
    leafSoft: Color(0xFF1E3127),
    amberSoft: Color(0xFF3A2F17),
    amberText: Color(0xFFF2C46B),
    red: Color(0xFFFF8A80),
    redSoft: Color(0xFF3A1F1D),
    redText: Color(0xFFFFB4AB),
    onInk: Color(0xFF111A15),
    isDark: true,
  );

  @override
  PPColors copyWith() => this;

  @override
  PPColors lerp(ThemeExtension<PPColors>? other, double t) => t < 0.5 ? this : (other as PPColors? ?? this);
}

extension PPColorsX on BuildContext {
  PPColors get pp => Theme.of(this).extension<PPColors>() ?? PPColors.light;
}

/// Lighten (amt > 0) or darken (amt < 0) a colour, same maths as the design's `shade()`.
Color shade(Color c, double amt) {
  final to = amt < 0 ? 0 : 255, t = amt.abs();
  int ch(double v) => (v + (to - v) * t).round().clamp(0, 255);
  return Color.fromARGB(255, ch(c.r * 255), ch(c.g * 255), ch(c.b * 255));
}

/// '#RRGGBB' helpers used by the avatar (stored as strings so they serialise easily).
Color hexColor(String hex) {
  var h = hex.replaceAll('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  return Color(int.parse('FF$h', radix: 16));
}

String colorHex(Color c) =>
    '#${[c.r, c.g, c.b].map((v) => (v * 255).round().toRadixString(16).padLeft(2, '0')).join()}';
