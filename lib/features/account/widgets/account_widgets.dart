import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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

/// Onboarding top bar: back · step dots · optional trailing (e.g. "Skip").
class OnboardingBar extends StatelessWidget {
  const OnboardingBar({super.key, required this.step, this.onBack, this.trailing});
  final int step;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 72,
        child: Align(
          alignment: Alignment.centerLeft,
          child: PPIconButton(PPIcons.back, label: 'Back', square: true, onTap: onBack ?? () => Navigator.of(context).maybePop()),
        ),
      ),
      Expanded(
        child: Center(child: PPStepDots(step: step)),
      ),
      SizedBox(
        width: 72,
        child: Align(alignment: Alignment.centerRight, child: trailing ?? const SizedBox(width: 44)),
      ),
    ],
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
        padding: const EdgeInsets.only(right: 6),
        child: PPTap(
          onTap: onTap,
          semanticLabel: shown ? 'Hide password' : 'Show password',
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Text(shown ? 'Hide' : 'Show', style: PPText.label.copyWith(color: context.pp.ink2))),
          ),
        ),
      );
}
