import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme/colors.dart';
import '../theme/text.dart';
import 'tappable.dart';

/// Button kinds from the design ("Components" card):
///  - primary: Tangerine, the ONE next action on a screen
///  - ai: Sky soft, anything that asks the AI
///  - secondary: quiet ground-coloured button
///  - strong: ink background (strong neutral)
///  - outline: white with a line
///  - danger: white with red text (sign out, delete)
///  - done: leaf green (a completed state, e.g. "Check-in set")
enum PPButtonKind { primary, ai, secondary, strong, outline, danger, done }

class PPButton extends StatelessWidget {
  const PPButton(this.label, {super.key, this.onTap, this.kind = PPButtonKind.primary, this.icon, this.trailingIcon, this.height = 56, this.radius = 18, this.expand = true, this.fontSize});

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
      PPButtonKind.primary => (c.tan, c.isDark ? const Color(0xFF1F1408) : c.ink, null),
      PPButtonKind.ai => (c.skySoft, c.skyText, null),
      PPButtonKind.secondary => (c.ground, c.ink, null),
      PPButtonKind.strong => (c.ink, c.onInk, null),
      PPButtonKind.outline => (c.surface, c.ink, c.line),
      PPButtonKind.danger => (c.surface, c.red, null),
      PPButtonKind.done => (c.leaf, Colors.white, null),
    };
    final disabled = onTap == null;
    final style = PPText.headline.copyWith(color: fg, fontSize: fontSize ?? (height < 50 ? 15 : 17));
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[PPIcon(icon!, color: fg, size: 18), const SizedBox(width: 8)],
        Flexible(child: Text(label, style: style, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center)),
        if (trailingIcon != null) ...[const SizedBox(width: 8), PPIcon(trailingIcon!, color: fg, size: 18)],
      ],
    );
    return Opacity(
      opacity: disabled ? .5 : 1,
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
            border: border == null ? null : Border.all(color: border, width: 1.5),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(child: content),
        ),
      ),
    );
  }
}

/// Round (or rounded-square) 44 pt icon button with optional red dot badge.
class PPIconButton extends StatelessWidget {
  const PPIconButton(this.icon, {super.key, required this.label, this.onTap, this.square = false, this.background, this.color, this.badge = false, this.size = 44, this.iconSize = 20, this.child});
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
                decoration: BoxDecoration(color: const Color(0xFFD93A2B), shape: BoxShape.circle, border: Border.all(color: c.surface, width: 2)),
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
        decoration: BoxDecoration(color: background ?? c.ground, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 14, color: fg), const SizedBox(width: 6)],
          Flexible(child: Text(label, style: PPText.label.copyWith(color: fg, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}
