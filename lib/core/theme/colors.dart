import 'package:material_ui/material_ui.dart';

/// Petlee colour tokens (design v2, "Petlee_Redesign.html" · tokens).
/// Warm oat paper, ink for actions, one yolk accent for "the one thing to do", soft tints for meaning:
///  - clay: notes, reminders · sage: calm info · moss: healthy / done · sky: AI and info
///  - amber: due soon / watch · sos: emergency only
/// Older names are kept and mapped onto the new palette (tan → yolk, leaf → moss, red → sos, soft → surface2).
/// Use them through `context.pp` (e.g. `context.pp.ink`) so dark mode works automatically.
@immutable
class PPColors extends ThemeExtension<PPColors> {
  const PPColors({
    required this.ground,
    required this.surface,
    required this.soft,
    required this.surface3,
    required this.line,
    required this.line2,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.onInk,
    required this.btn,
    required this.btnFg,
    required this.clay,
    required this.clayT,
    required this.sage,
    required this.sageT,
    required this.moss,
    required this.mossT,
    required this.sky,
    required this.skyT,
    required this.amber,
    required this.amberT,
    required this.sos,
    required this.sosT,
    required this.tab,
    required this.tabFg,
    required this.mapLand,
    required this.mapRoad,
    required this.mapPark,
    required this.mapWater,
    required this.isDark,
  });

  /// bg, surface, surface2, surface3
  final Color ground, surface, soft, surface3;
  final Color line, line2;

  /// ink, ink2, ink3 (muted)
  final Color ink, ink2, muted;

  /// Text on ink ("inv").
  final Color onInk;

  /// Main button background and its text (ink in light mode, yolk in dark mode).
  final Color btn, btnFg;
  final Color clay, clayT, sage, sageT, moss, mossT, sky, skyT, amber, amberT, sos, sosT;

  /// Floating tab bar capsule and its idle icon colour.
  final Color tab, tabFg;
  final Color mapLand, mapRoad, mapPark, mapWater;
  final bool isDark;

  /// The brand accent: the one thing to do on a screen.
  static const yolk = Color(0xFFF5C443);
  static const yolkDeep = Color(0xFFE9B020);

  /// Always-dark ink used on yolk.
  static const onYolk = Color(0xFF1F1B16);

  // ---- older names, mapped onto the new palette
  Color get surface2 => soft;
  Color get ink3 => muted;
  Color get tan => yolk;
  Color get tanSoft => clayT;
  Color get tanText => clay;
  Color get skySoft => skyT;
  Color get skyText => sky;
  Color get leaf => moss;
  Color get leafSoft => mossT;
  Color get amberSoft => amberT;
  Color get amberText => amber;
  Color get red => sos;
  Color get redSoft => sosT;
  Color get redText => sos;

  static const light = PPColors(
    ground: Color(0xFFF4EFE6),
    surface: Color(0xFFFBF8F3),
    soft: Color(0xFFECE5D9),
    surface3: Color(0xFFE3DACB),
    line: Color(0x171F1B16), // rgba(31,27,22,.09)
    line2: Color(0x291F1B16), // rgba(31,27,22,.16)
    ink: Color(0xFF1F1B16),
    ink2: Color(0xFF5C544B),
    muted: Color(0xFF8A8178),
    onInk: Color(0xFFFBF8F3),
    btn: Color(0xFF1F1B16),
    btnFg: Color(0xFFFBF8F3),
    clay: Color(0xFFC8643B),
    clayT: Color(0xFFF3DDD0),
    sage: Color(0xFF5E6B47),
    sageT: Color(0xFFDFE5D3),
    moss: Color(0xFF3F7350),
    mossT: Color(0xFFD9E8D9),
    sky: Color(0xFF3F6A86),
    skyT: Color(0xFFDCE5EC),
    amber: Color(0xFFA86B0C),
    amberT: Color(0xFFF8E9C8),
    sos: Color(0xFFC2372B),
    sosT: Color(0xFFF6DAD5),
    tab: Color(0xFF1F1B16),
    tabFg: Color(0xFFA69C8F),
    mapLand: Color(0xFFE8E1D3),
    mapRoad: Color(0xFFFBF8F3),
    mapPark: Color(0xFFD5DEC4),
    mapWater: Color(0xFFCFDCE3),
    isDark: false,
  );

  static const dark = PPColors(
    ground: Color(0xFF171411),
    surface: Color(0xFF221E1A),
    soft: Color(0xFF2C2722),
    surface3: Color(0xFF38312A),
    line: Color(0x14FFF0DC), // rgba(255,240,220,.08)
    line2: Color(0x26FFF0DC), // rgba(255,240,220,.15)
    ink: Color(0xFFF4EFE6),
    ink2: Color(0xFFBDB3A6),
    muted: Color(0xFF8C8277),
    onInk: Color(0xFF171411),
    btn: Color(0xFFF5C443),
    btnFg: Color(0xFF1F1B16),
    clay: Color(0xFFE8875C),
    clayT: Color(0xFF3A271D),
    sage: Color(0xFFAAB78F),
    sageT: Color(0xFF2A2F22),
    moss: Color(0xFF8CC49A),
    mossT: Color(0xFF1F2E23),
    sky: Color(0xFF93B9D4),
    skyT: Color(0xFF1D2830),
    amber: Color(0xFFEBB451),
    amberT: Color(0xFF382B14),
    sos: Color(0xFFF2654F),
    sosT: Color(0xFF3D1C17),
    tab: Color(0xFFF4EFE6),
    tabFg: Color(0xFF6E655B),
    mapLand: Color(0xFF25211C),
    mapRoad: Color(0xFF332D27),
    mapPark: Color(0xFF2A3124),
    mapWater: Color(0xFF1E2930),
    isDark: true,
  );

  /// Card shadow from the design (`--shadow`).
  List<BoxShadow> get shadow => isDark
      ? const [BoxShadow(color: Color(0xCC000000), blurRadius: 30, spreadRadius: -18, offset: Offset(0, 10))]
      : const [BoxShadow(color: Color(0x593C2814), blurRadius: 30, spreadRadius: -18, offset: Offset(0, 10))];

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
