import 'package:material_ui/material_ui.dart';

import '../avatar/roaming_pet.dart';
import '../icons/icons.dart';
import '../theme/colors.dart';
import '../theme/motion.dart';
import '../theme/text.dart';
import 'tappable.dart';

/// Card (design v2 `.card`): surface, radius 22, hairline border. Tinted cards ([color] set to a tint
/// such as `c.clayT`, `c.mossT` or `PPColors.yolk`) have no border, like the design's `.card.t-*`.
class PPCard extends StatelessWidget {
  const PPCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 22, this.color, this.onTap, this.border, this.semanticLabel, this.shadow = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;
  final Color? border;
  final String? semanticLabel;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final plain = color == null || color == c.surface;
    final box = Container(
      padding: padding,
      width: double.infinity,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: border != null ? Border.all(color: border!, width: 1.5) : (plain ? Border.all(color: c.line) : null),
        boxShadow: shadow ? c.shadow : null,
      ),
      child: child,
    );
    return onTap == null ? PetPerch(child: box) : PPTap(onTap: onTap, semanticLabel: semanticLabel, child: box);
  }
}

/// Icon holder (design v2 `.ibox`). By default the icon is drawn bare at 24 pt in [color], the way the
/// design shows list icons. With [solid] it sits in a 38 pt rounded box filled with [background].
class PPIconBox extends StatelessWidget {
  const PPIconBox(this.icon, {super.key, required this.background, required this.color, this.size = 38, this.iconSize = 20, this.radius = 12, this.child, this.solid = false});
  final String icon;
  final Color background;
  final Color color;
  final double size;
  final double iconSize;
  final double radius;
  final Widget? child;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    if (!solid && child == null) {
      return SizedBox(width: 30, height: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(icon, color: color, size: 24)));
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(radius)),
      alignment: Alignment.center,
      child: child ?? PPIcon(icon, color: color, size: iconSize),
    );
  }
}

/// Status pill: "Up to date" (leaf), "Monitor"/"Due soon" (amber), "Urgent" (red), "AI" (sky)...
class PPBadge extends StatelessWidget {
  const PPBadge(this.text, {super.key, required this.background, required this.color, this.icon, this.height = 24});
  final String text;
  final Color background;
  final Color color;
  final String? icon;
  final double height;

  factory PPBadge.ok(BuildContext c, String t) => PPBadge(t, background: c.pp.leafSoft, color: c.pp.leaf);
  factory PPBadge.warn(BuildContext c, String t) => PPBadge(t, background: c.pp.amberSoft, color: c.pp.amberText);
  factory PPBadge.urgent(BuildContext c, String t) => PPBadge(t, background: c.pp.redSoft, color: c.pp.redText);
  factory PPBadge.ai(BuildContext c, String t) => PPBadge(t, background: c.pp.skySoft, color: c.pp.skyText);
  factory PPBadge.plain(BuildContext c, String t) => PPBadge(t, background: c.pp.soft, color: c.pp.ink2);
  factory PPBadge.yolk(BuildContext c, String t) => PPBadge(t, background: PPColors.yolk, color: PPColors.onYolk);
  factory PPBadge.ink(BuildContext c, String t) => PPBadge(t, background: c.pp.btn, color: c.pp.btnFg);
  factory PPBadge.next(BuildContext c, String t) => PPBadge(t, background: c.pp.tanSoft, color: c.pp.tanText);

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 13, color: color), const SizedBox(width: 5)],
          Flexible(child: Text(text, style: PPText.text(11.5, weight: 700, height: 14, color: color), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      );
}

/// List row with optional leading widget, title, subtitle and trailing widget.
/// Rows after the first get a thin top divider ([divider] = true).
class PPListRow extends StatelessWidget {
  const PPListRow({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.divider = true, this.titleStyle, this.minHeight = 60, this.chevron = false});
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  final TextStyle? titleStyle;
  final double minHeight;
  final bool chevron;

  PPListRow withoutDivider() => PPListRow(leading: leading, title: title, subtitle: subtitle, trailing: trailing, onTap: onTap, divider: false, titleStyle: titleStyle, minHeight: minHeight, chevron: chevron);

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final row = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(border: divider ? Border(top: BorderSide(color: c.line, width: 1)) : null),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: titleStyle ?? PPText.bodyStrong.copyWith(color: c.ink)),
            if (subtitle != null && subtitle!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: PPText.caption.copyWith(color: c.muted))),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), DefaultTextStyle(style: PPText.text(13, color: c.muted), child: trailing!)],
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
        // the roaming pet can stand on a section heading too
        child: PetPerch(child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Text(title, style: PPText.h3.copyWith(color: context.pp.ink))),
          if (action != null)
            PPTap(
              onTap: onAction,
              semanticLabel: action,
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(action!, style: PPText.text(13, weight: 600, color: context.pp.ink2).copyWith(decoration: TextDecoration.underline, decorationColor: context.pp.line2)),
              ),
            ),
        ])),
      );
}

/// Small caps group label like "YOUR PETS".
class PPGroupLabel extends StatelessWidget {
  const PPGroupLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(text.toUpperCase(), style: PPText.text(11.5, weight: 700, color: context.pp.muted).copyWith(letterSpacing: .7)),
      );
}

/// Sky info note for anything the AI says (design v2 `.notice.sky`).
class PPAiNote extends StatelessWidget {
  const PPAiNote({super.key, required this.child, this.onTap, this.title});
  final Widget child;
  final String? title; // e.g. "AI NOTICED"
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final box = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: c.skyT, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PPIcon(PPIcons.ask, size: 18, color: c.sky),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(title!, style: PPText.eyebrow.copyWith(color: c.sky))),
            DefaultTextStyle(style: PPText.text(13, height: 18.8, color: c.ink), child: child),
          ]),
        ),
      ]),
    );
    return onTap == null ? box : PPTap(onTap: onTap, child: box);
  }
}

/// Coloured note (design v2 `.notice`): amber (warning), moss (good), sky (info), clay, plain.
enum PPNoticeKind { amber, moss, sky, clay, plain, sos }

class PPNotice extends StatelessWidget {
  const PPNotice(this.text, {super.key, this.kind = PPNoticeKind.amber, this.icon, this.child});
  final String text;
  final PPNoticeKind kind;
  final String? icon;
  final Widget? child; // replaces the text

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final (bg, fg) = switch (kind) {
      PPNoticeKind.amber => (c.amberT, c.amber),
      PPNoticeKind.moss => (c.mossT, c.moss),
      PPNoticeKind.sky => (c.skyT, c.sky),
      PPNoticeKind.clay => (c.clayT, c.clay),
      PPNoticeKind.sos => (c.sosT, c.sos),
      PPNoticeKind.plain => (c.soft, c.ink2),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PPIcon(icon ?? PPIcons.info, size: 18, color: fg),
        const SizedBox(width: 10),
        Expanded(child: child ?? Text(text, style: PPText.text(12.5, height: 18.1, color: fg))),
      ]),
    );
  }
}

/// Grouped list (design v2 `.group`): one card holding rows separated by inset hairlines.
/// Pass [PPListRow]s (their own dividers are replaced).
class PPGroup extends StatelessWidget {
  const PPGroup({super.key, required this.children, this.inset = 56});
  final List<Widget> children;
  final double inset; // where the divider starts (56 when rows have icons, 14 without)

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Padding(padding: EdgeInsets.only(left: inset, right: 14), child: Container(height: 1, color: c.line)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: children[i] is PPListRow ? (children[i] as PPListRow).withoutDivider() : children[i],
          ),
        ],
      ]),
    );
  }
}

/// Rounded progress bar that grows in on first view (900 ms).
class PPProgressBar extends StatelessWidget {
  const PPProgressBar({super.key, required this.value, this.color, this.background, this.height = 8});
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
        color: background ?? c.soft,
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
