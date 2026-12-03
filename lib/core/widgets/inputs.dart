import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../icons.dart';
import '../theme/colors.dart';
import '../theme/motion.dart';
import '../theme/text.dart';
import 'tappable.dart';

/// Labelled text field (54 high, radius 16) with optional unit suffix ("kg").
class PPField extends StatelessWidget {
  const PPField({super.key, this.label, this.controller, this.hint, this.suffix, this.keyboardType, this.onChanged, this.helper, this.maxLines = 1, this.autofocus = false, this.inputFormatters, this.textInputAction, this.onSubmitted, this.obscure = false, this.trailing, this.autofillHints, this.error = false});
  final String? label;
  final TextEditingController? controller;
  final String? hint;
  final String? suffix;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? helper;
  final int maxLines;
  final bool autofocus;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool obscure;
  final Widget? trailing; // e.g. a show/hide password button (replaces [suffix])
  final Iterable<String>? autofillHints;
  final bool error; // red helper text and border

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: error ? c.red : c.line, width: 1.5));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (label != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(label!, style: PPText.label.copyWith(color: c.ink))),
      TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: keyboardType,
        maxLines: maxLines,
        autofocus: autofocus,
        obscureText: obscure,
        autofillHints: autofillHints,
        autocorrect: !obscure,
        enableSuggestions: !obscure,
        inputFormatters: inputFormatters,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        style: PPText.text(17, weight: 600, color: c.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: PPText.text(17, weight: 500, color: c.muted),
          filled: true,
          fillColor: c.surface,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: maxLines > 1 ? 14 : 16),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(borderSide: BorderSide(color: c.ink, width: 1.5)),
          suffixIcon: trailing ?? (suffix == null ? null : Padding(padding: const EdgeInsets.only(right: 14), child: Center(widthFactor: 1, child: Text(suffix!, style: PPText.label.copyWith(color: c.muted))))),
        ),
      ),
      if (helper != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(helper!, style: PPText.caption.copyWith(color: error ? c.redText : c.muted))),
    ]);
  }
}

/// iOS-style switch (51x31) in leaf green.
class PPSwitch extends StatelessWidget {
  const PPSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!value);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 51,
          height: 31,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: value ? c.leaf : c.line, borderRadius: BorderRadius.circular(16)),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.34, 1.3, 0.64, 1),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(width: 27, height: 27, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2))])),
          ),
        ),
      ),
    );
  }
}

/// White row with a label and a switch ("Spayed or neutered").
class PPSwitchRow extends StatelessWidget {
  const PPSwitchRow({super.key, required this.label, required this.value, required this.onChanged, this.subtitle});
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: () => onChanged(!value),
      semanticLabel: label,
      haptic: false,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: PPText.bodyStrong.copyWith(color: c.ink)),
              if (subtitle != null) Text(subtitle!, style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
          PPSwitch(value: value, onChanged: onChanged),
        ]),
      ),
    );
  }
}

/// Selectable chip (42 high, radius 12). Selected = ink background, white text.
class PPChip extends StatelessWidget {
  const PPChip(this.label, {super.key, required this.selected, required this.onTap, this.height = 42, this.danger = false, this.showCheck = false, this.expand = true});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;
  final bool danger; // red style for emergency signs
  final bool showCheck;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final bg = selected ? (danger ? c.red : c.ink) : (danger ? c.redSoft : c.soft);
    final fg = selected ? (danger ? Colors.white : c.onInk) : (danger ? c.redText : c.ink);
    return PPTap(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: PPMotion.spring,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (showCheck && selected) ...[PPIcon(PPIcons.check, size: 14, color: fg), const SizedBox(width: 6)],
          if (expand)
            Flexible(child: Text(label, style: PPText.text(15, weight: selected ? 800 : 600, color: fg), overflow: TextOverflow.ellipsis, textAlign: TextAlign.center))
          else
            Flexible(child: Text(label, style: PPText.text(15, weight: selected ? 800 : 600, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}

/// Sliding segmented control (thumb springs between options).
class PPSegmented<T> extends StatelessWidget {
  const PPSegmented({super.key, required this.options, required this.value, required this.onChanged, this.fontSize = 15});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final i = options.indexWhere((o) => o.$1 == value).clamp(0, options.length - 1);
    final reduced = PPMotion.reduced(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.isDark ? c.soft : const Color(0xFFE1E8D6), borderRadius: BorderRadius.circular(14)),
      child: LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - (options.length - 1) * 4) / options.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: reduced ? Duration.zero : PPMotion.slide,
            curve: PPMotion.slideCurve,
            left: i * (w + 4),
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(11),
                boxShadow: const [BoxShadow(color: Color(0x241F3A2E), blurRadius: 3, offset: Offset(0, 1)), BoxShadow(color: Color(0x0F1F3A2E), blurRadius: 10, offset: Offset(0, 4))],
              ),
            ),
          ),
          Row(children: [
            for (var k = 0; k < options.length; k++) ...[
              if (k > 0) const SizedBox(width: 4),
              Expanded(
                child: Semantics(
                  selected: k == i,
                  button: true,
                  label: options[k].$2,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(options[k].$1);
                    },
                    child: Center(
                      child: ExcludeSemantics(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 250),
                          style: PPText.text(fontSize, weight: k == i ? 800 : 600, color: k == i ? c.ink : c.ink2),
                          child: Text(options[k].$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ]),
        ]);
      }),
    );
  }
}

/// Onboarding step dots (current step is wide).
class PPStepDots extends StatelessWidget {
  const PPStepDots({super.key, required this.step, this.total = 3});
  final int step; // 1-based
  final int total;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Semantics(
      label: 'Step $step of $total',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= total; i++)
          AnimatedContainer(
            duration: PPMotion.select,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == step ? 28 : 14,
            height: 6,
            decoration: BoxDecoration(color: i <= step ? c.ink : c.line, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    );
  }
}
