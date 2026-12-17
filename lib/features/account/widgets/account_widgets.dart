import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/email_typos.dart';
import '../../../core/widgets/widgets.dart';

/// Back to the first route. The root is AppGate, which picks Welcome / add a pet / tabs by itself.
void popToRoot(BuildContext context) => Navigator.of(context).popUntil((r) => r.isFirst);

/// Gentle up-and-down float (design `.bob1/2/3`: 3.4 s, 8 px). Off with Reduce Motion.
class Bob extends StatefulWidget {
  const Bob({super.key, required this.child, this.delay = 0, this.distance = 8});
  final Widget child;
  final double delay; // seconds
  final double distance;
  @override
  State<Bob> createState() => _BobState();
}

class _BobState extends State<Bob> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400));

  @override
  void initState() {
    super.initState();
    _a.value = 1 - (widget.delay / 3.4) % 1;
    _a.repeat();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (PPMotion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (_, child) => Transform.translate(offset: Offset(0, -widget.distance * (1 - math.cos(2 * math.pi * _a.value)) / 2), child: child),
    );
  }
}

/// Underlined text link (design `.link`): ink, weight 600, underline in line2.
class UnderlineLink extends StatelessWidget {
  const UnderlineLink(this.text, {super.key, this.onTap, this.size = 13, this.padding = EdgeInsets.zero, this.semanticLabel, this.minSize = 44});
  final String text;
  final double minSize; // tap target; smaller inside running text
  final VoidCallback? onTap;
  final double size;
  final EdgeInsets padding;
  final String? semanticLabel;

  static TextStyle style(BuildContext context, double size) => PPText.text(size, weight: 600, color: context.pp.ink).copyWith(
        decoration: TextDecoration.underline,
        decorationColor: context.pp.line2,
        decorationThickness: 1.5,
      );

  @override
  Widget build(BuildContext context) => PPTap(
        onTap: onTap,
        semanticLabel: semanticLabel ?? text,
        minSize: minSize,
        child: Center(widthFactor: 1, heightFactor: 1, child: Padding(padding: padding, child: Text(text, style: style(context, size)))),
      );
}

/// Settings list row with a coloured icon box, title, subtitle and chevron.
class SettingsRow extends StatelessWidget {
  const SettingsRow({super.key, required this.icon, required this.title, this.subtitle, required this.bg, required this.fg, this.onTap, this.divider = true, this.trailing});
  final String icon;
  final String title;
  final String? subtitle;
  final Color bg;
  final Color fg;
  final VoidCallback? onTap;
  final bool divider;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => PPListRow(
    leading: PPIconBox(icon, background: bg, color: fg, size: 36, radius: 11, iconSize: 18),
    title: title,
    subtitle: subtitle,
    onTap: onTap,
    divider: divider,
    minHeight: 64,
    trailing: trailing,
    chevron: onTap != null && trailing == null,
  );
}

/// A white card holding rows (padding only left/right so rows keep their dividers).
class RowsCard extends StatelessWidget {
  const RowsCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => PPCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Column(children: children),
  );
}

/// Round letter avatar for people.
class LetterAvatar extends StatelessWidget {
  const LetterAvatar(this.letter, {super.key, this.size = 40, this.background, this.color});
  final String letter;
  final double size;
  final Color? background;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: background ?? context.pp.ink, shape: BoxShape.circle),
    child: Text(letter.isEmpty ? '?' : letter[0].toUpperCase(), style: PPText.display(size * .42, color: color ?? context.pp.onInk)),
  );
}

/// Small explanatory text under a section.
class FootNote extends StatelessWidget {
  const FootNote(this.text, {super.key, this.center = true});
  final String text;
  final bool center;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: PPText.caption.copyWith(color: context.pp.muted),
    ),
  );
}

/// Email format check shared by Log in and Create account.
final kEmailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

/// Eye button inside a password field: shows or hides the password.
class ShowPasswordButton extends StatelessWidget {
  const ShowPasswordButton({super.key, required this.shown, required this.onTap});
  final bool shown;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: PPTap(
          onTap: onTap,
          semanticLabel: shown ? 'Hide password' : 'Show password',
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Text(shown ? 'Hide' : 'Show', style: PPText.text(13, weight: 600, color: context.pp.muted))),
          ),
        ),
      );
}

/// "Did you mean bilal@gmail.com?" under an email box when the address looks mistyped
/// ([emailTypoFix]); tapping it puts the fixed address in the box.
class EmailTypoHint extends StatelessWidget {
  const EmailTypoHint(this.controller, {super.key, this.onFixed});
  final TextEditingController controller;
  final VoidCallback? onFixed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final fix = emailTypoFix(controller.text);
          if (fix == null) return const SizedBox.shrink();
          final c = context.pp;
          return Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: PPTap(
              onTap: () {
                controller.value = TextEditingValue(text: fix, selection: TextSelection.collapsed(offset: fix.length));
                onFixed?.call();
              },
              semanticLabel: 'Did you mean $fix? Tap to use it',
              child: Text.rich(
                TextSpan(style: PPText.text(13.5, color: c.ink2), children: [
                  const TextSpan(text: 'Did you mean '),
                  TextSpan(text: fix, style: TextStyle(fontWeight: FontWeight.w700, color: c.ink)),
                  const TextSpan(text: '?  '),
                  TextSpan(text: 'Fix it', style: TextStyle(fontWeight: FontWeight.w700, color: c.moss, decoration: TextDecoration.underline)),
                ]),
              ),
            ),
          );
        },
      );
}
