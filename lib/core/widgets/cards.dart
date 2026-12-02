import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme/colors.dart';
import '../theme/motion.dart';
import '../theme/text.dart';
import 'tappable.dart';

/// White card, radius 22 (hero cards use 26–30).
class PPCard extends StatelessWidget {
  const PPCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 22, this.color, this.onTap, this.border, this.semanticLabel});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;
  final Color? border;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      width: double.infinity,
      decoration: BoxDecoration(
        color: color ?? context.pp.surface,
        borderRadius: BorderRadius.circular(radius),
        border: border == null ? null : Border.all(color: border!, width: 1.5),
      ),
      child: child,
    );
    return onTap == null ? box : PPTap(onTap: onTap, semanticLabel: semanticLabel, child: box);
  }
}

/// Rounded square icon holder (40x40, radius 13) with a soft background.
class PPIconBox extends StatelessWidget {
  const PPIconBox(this.icon, {super.key, required this.background, required this.color, this.size = 40, this.iconSize = 20, this.radius = 13, this.child});
  final String icon;
  final Color background;
  final Color color;
  final double size;
  final double iconSize;
  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(radius)),
        alignment: Alignment.center,
        child: child ?? PPIcon(icon, color: color, size: iconSize),
      );
}

/// Status pill: "Up to date" (leaf), "Monitor"/"Due soon" (amber), "Urgent" (red), "AI" (sky)...
class PPBadge extends StatelessWidget {
  const PPBadge(this.text, {super.key, required this.background, required this.color, this.icon, this.height = 28});
  final String text;
  final Color background;
  final Color color;
  final String? icon;
  final double height;

  factory PPBadge.ok(BuildContext c, String t) => PPBadge(t, background: c.pp.leafSoft, color: c.pp.leaf);
  factory PPBadge.warn(BuildContext c, String t) => PPBadge(t, background: c.pp.amberSoft, color: c.pp.amberText);
  factory PPBadge.urgent(BuildContext c, String t) => PPBadge(t, background: c.pp.redSoft, color: c.pp.redText);
  factory PPBadge.ai(BuildContext c, String t) => PPBadge(t, background: c.pp.skySoft, color: c.pp.skyText, icon: PPIcons.spark);
  factory PPBadge.next(BuildContext c, String t) => PPBadge(t, background: c.pp.tanSoft, color: c.pp.tanText);

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 12, color: color), const SizedBox(width: 4)],
          Flexible(child: Text(text, style: PPText.text(13, weight: 800, color: color), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      );
}

/// List row with optional leading widget, title, subtitle and trailing widget.
/// Rows after the first get a thin top divider ([divider] = true).
class PPListRow extends StatelessWidget {
  const PPListRow({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.divider = true, this.titleStyle, this.minHeight = 58, this.chevron = false});
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  final TextStyle? titleStyle;
  final double minHeight;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final row = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(border: divider ? Border(top: BorderSide(color: c.ground, width: 1)) : null),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: titleStyle ?? PPText.bodyStrong.copyWith(color: c.ink)),
            if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        if (chevron) ...[const SizedBox(width: 6), PPIcon(PPIcons.chev, size: 18, color: c.muted)],
      ]),
    );
    return onTap == null ? row : PPTap(onTap: onTap, semanticLabel: title, child: row);
  }
}

/// Section title row: "Coming up ........ All reminders"
class PPSectionHeader extends StatelessWidget {
  const PPSectionHeader(this.title, {super.key, this.action, this.onAction, this.padding = EdgeInsets.zero});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Text(title, style: PPText.section.copyWith(color: context.pp.ink))),
          if (action != null)
            PPTap(
              onTap: onAction,
              semanticLabel: action,
              child: Align(alignment: Alignment.centerRight, child: Text(action!, style: PPText.label.copyWith(color: context.pp.ink))),
            ),
        ]),
      );
}

/// Small caps group label like "YOUR PETS".
class PPGroupLabel extends StatelessWidget {
  const PPGroupLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(text.toUpperCase(), style: PPText.text(14, weight: 800, color: context.pp.ink2).copyWith(letterSpacing: .3)),
      );
}

/// Sky-blue AI note: always labelled as AI (design "AI rules").
class PPAiNote extends StatelessWidget {
  const PPAiNote({super.key, required this.child, this.onTap, this.title});
  final Widget child;
  final String? title; // e.g. "AI NOTICED"
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      color: c.skySoft,
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title == null) ...[PPIcon(PPIcons.spark, size: 18, color: c.skyText), const SizedBox(width: 10)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [PPIcon(PPIcons.spark, size: 14, color: c.skyText), const SizedBox(width: 6), Text(title!, style: PPText.overline.copyWith(color: c.skyText))]),
              ),
            DefaultTextStyle(style: PPText.text(14, height: 20, color: c.ink), child: child),
          ]),
        ),
      ]),
    );
  }
}

/// Rounded progress bar that grows in on first view (900 ms).
class PPProgressBar extends StatelessWidget {
  const PPProgressBar({super.key, required this.value, this.color, this.background, this.height = 10});
  final double value; // 0..1
  final Color? color;
  final Color? background;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final reduced = PPMotion.reduced(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: Container(
        height: height,
        color: background ?? c.ground,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduced ? value : 0, end: value.clamp(0, 1)),
          duration: const Duration(milliseconds: 900),
          curve: PPMotion.drawCurve,
          builder: (_, v, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: Container(decoration: BoxDecoration(color: color ?? c.ink, borderRadius: BorderRadius.circular(height / 2))),
          ),
        ),
      ),
    );
  }
}

/// Empty state text inside a card.
class PPEmpty extends StatelessWidget {
  const PPEmpty(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(text, style: PPText.caption.copyWith(color: context.pp.muted), textAlign: TextAlign.center),
      );
}
