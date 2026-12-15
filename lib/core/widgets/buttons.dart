import 'package:material_ui/material_ui.dart';

import '../icons/icons.dart';
import '../theme/colors.dart';
import '../theme/text.dart';
import 'tappable.dart';

/// Button kinds (design v2 · "Buttons"):
///  - primary: ink pill (yolk in dark mode), the main action. Use [PPGoButton] for the signature "go" action.
///  - yolk: yolk pill, the brand accent
///  - ai: sky tint (asks the AI)
///  - secondary: soft surface2 pill
///  - strong: same as primary (ink)
///  - outline: "ghost": surface with a hairline
///  - danger: clear with SOS-red text and a hairline
///  - done: moss (a completed state)
///  - sos: solid SOS red (emergency calls)
enum PPButtonKind { primary, yolk, ai, secondary, strong, outline, danger, done, sos }

class PPButton extends StatelessWidget {
  const PPButton(this.label, {super.key, this.onTap, this.kind = PPButtonKind.primary, this.icon, this.trailingIcon, this.height = 56, this.radius = 999, this.expand = true, this.fontSize});

  final String label;
  final VoidCallback? onTap;
  final PPButtonKind kind;
  final String? icon; // PPIcons svg, shown before the label
  final String? trailingIcon; // e.g. PPIcons.arrow
  final double height;
  final double radius;
  final bool expand;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final (Color bg, Color fg, Color? border) = switch (kind) {
      PPButtonKind.primary || PPButtonKind.strong => (c.btn, c.btnFg, null),
      PPButtonKind.yolk => (PPColors.yolk, PPColors.onYolk, null),
      PPButtonKind.ai => (c.skyT, c.sky, null),
      PPButtonKind.secondary => (c.soft, c.ink, null),
      PPButtonKind.outline => (c.surface, c.ink, c.line2),
      PPButtonKind.danger => (Colors.transparent, c.sos, c.line2),
      PPButtonKind.done => (c.moss, Colors.white, null),
      PPButtonKind.sos => (c.sos, Colors.white, null),
    };
    final disabled = onTap == null;
    final style = PPText.headline.copyWith(color: fg, fontSize: fontSize ?? (height < 50 ? 14 : 16));
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[PPIcon(icon!, color: fg, size: 20), const SizedBox(width: 8)],
        Flexible(child: Text(label, style: style, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center)),
        if (trailingIcon != null) ...[const SizedBox(width: 8), PPIcon(trailingIcon!, color: fg, size: 20)],
      ],
    );
    return Opacity(
      opacity: disabled ? .35 : 1,
      child: PPTap(
        onTap: onTap,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: height,
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
            border: border == null ? null : Border.all(color: border, width: 1),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(child: content),
        ),
      ),
    );
  }
}

/// The signature "go" button (design v2): an ink pill with the label on the left and a round yolk cap
/// with an arrow on the right. Use for the one forward action of a screen ("Log in", "Next", "Go to Milo's home").
class PPGoButton extends StatelessWidget {
  const PPGoButton(this.label, {super.key, this.onTap, this.icon = PPIcons.arrow});
  final String label;
  final VoidCallback? onTap;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    // in dark mode the pill is light (oat) so it still reads as the main action
    final bg = c.isDark ? const Color(0xFFF4EFE6) : c.btn;
    final fg = c.isDark ? PPColors.onYolk : c.btnFg;
    return Opacity(
      opacity: onTap == null ? .35 : 1,
      child: PPTap(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: 60,
          padding: const EdgeInsets.fromLTRB(24, 0, 6, 0),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
          child: ExcludeSemantics(
            child: Row(children: [
              Expanded(child: Text(label, style: PPText.headline.copyWith(color: fg, fontSize: 16.5), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: PPColors.yolk, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: PPIcon(icon, size: 22, color: PPColors.onYolk),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Round (or rounded-square) 44 pt icon button with optional red dot badge.
class PPIconButton extends StatelessWidget {
  const PPIconButton(this.icon, {super.key, required this.label, this.onTap, this.square = false, this.background, this.color, this.badge = false, this.size = 42, this.iconSize = 20, this.child, this.border = true});
  final String icon;
  final String label; // accessibility label (required: icon-only)
  final VoidCallback? onTap;
  final bool square;
  final Color? background;
  final Color? color;
  final bool badge;
  final double size;
  final double iconSize;
  final Widget? child; // replaces the icon (e.g. a letter avatar)
  final bool border; // hairline ring (design "cbtn")

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: background ?? c.surface,
              borderRadius: BorderRadius.circular(square ? 14 : size / 2),
              border: border && background != Colors.transparent ? Border.all(color: c.line) : null,
            ),
            alignment: Alignment.center,
            child: child ?? PPIcon(icon, color: color ?? c.ink, size: iconSize),
          ),
          if (badge)
            Positioned(
              top: 9,
              right: 10,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: c.clay, shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Small pill text button (e.g. "Add", "View", "Edit").
class PPPillButton extends StatelessWidget {
  const PPPillButton(this.label, {super.key, this.onTap, this.background, this.color, this.icon, this.height = 36});
  final String label;
  final VoidCallback? onTap;
  final Color? background;
  final Color? color;
  final String? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final fg = color ?? c.ink;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: background ?? c.soft, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 14, color: fg), const SizedBox(width: 6)],
          Flexible(child: Text(label, style: PPText.text(13.5, weight: 600, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}
