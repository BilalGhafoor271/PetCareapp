import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../icons/icons.dart';
import '../theme/colors.dart';
import '../theme/motion.dart';
import '../theme/text.dart';
import 'tappable.dart';

/// Labelled text field (design v2 `.field`): 54 high, radius 14, surface with a hairline.
/// When focused the border turns ink with a soft yolk ring. Optional unit suffix ("kg").
class PPField extends StatefulWidget {
  const PPField({super.key, this.label, this.controller, this.hint, this.suffix, this.keyboardType, this.onChanged, this.helper, this.maxLines = 1, this.autofocus = false, this.inputFormatters, this.textInputAction, this.onSubmitted, this.obscure = false, this.trailing, this.autofillHints, this.error = false, this.optional, this.icon, this.password = false});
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
  final String? optional; // small grey note on the right of the label ("Optional")
  final String? icon; // leading icon
  // a password box: the keyboard never autocorrects or suggests words in it, even while the
  // password is shown (otherwise a shown password can be quietly "corrected" while typing)
  final bool password;

  @override
  State<PPField> createState() => _PPFieldState();
}

class _PPFieldState extends State<PPField> {
  final _focus = FocusNode();
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus != _on) setState(() => _on = _focus.hasFocus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final w = widget;
    final none = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none);
    final borderColor = w.error ? c.sos : (_on ? c.ink : c.line);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (w.label != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Row(children: [
            Expanded(child: Text(w.label!, style: PPText.label.copyWith(color: c.ink2))),
            if (w.optional != null) Text(w.optional!, style: PPText.text(13, color: c.muted)),
          ]),
        ),
      AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: BoxConstraints(minHeight: w.maxLines > 1 ? 104 : 54),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
          boxShadow: _on && !w.error ? [BoxShadow(color: PPColors.yolk.withValues(alpha: .35), spreadRadius: 4)] : null,
        ),
        alignment: w.maxLines > 1 ? Alignment.topLeft : Alignment.centerLeft,
        child: TextField(
          focusNode: _focus,
          controller: w.controller,
          onChanged: w.onChanged,
          keyboardType: w.password && !w.obscure ? TextInputType.visiblePassword : w.keyboardType,
          maxLines: w.maxLines,
          minLines: w.maxLines > 1 ? (w.maxLines < 3 ? w.maxLines : 3) : 1,
          autofocus: w.autofocus,
          obscureText: w.obscure,
          autofillHints: w.autofillHints,
          // emails, usernames and passwords must reach the server exactly as typed
          autocorrect: !(w.obscure || w.password || w.keyboardType == TextInputType.emailAddress),
          enableSuggestions: !(w.obscure || w.password || w.keyboardType == TextInputType.emailAddress),
          textCapitalization: TextCapitalization.none,
          inputFormatters: w.inputFormatters,
          textInputAction: w.textInputAction,
          onSubmitted: w.onSubmitted,
          cursorColor: c.ink,
          style: PPText.text(15.5, color: c.ink),
          decoration: InputDecoration(
            hintText: w.hint,
            hintStyle: PPText.text(15.5, color: c.muted),
            filled: false,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: w.maxLines > 1 ? 14 : 17),
            border: none,
            enabledBorder: none,
            focusedBorder: none,
            prefixIcon: w.icon == null ? null : Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: PPIcon(w.icon!, size: 20, color: c.muted)),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: w.trailing ?? (w.suffix == null ? null : Padding(padding: const EdgeInsets.only(right: 16), child: Center(widthFactor: 1, child: Text(w.suffix!, style: PPText.text(13, weight: 600, color: c.muted))))),
          ),
        ),
      ),
      if (w.helper != null) Padding(padding: const EdgeInsets.fromLTRB(2, 8, 2, 0), child: Text(w.helper!, style: PPText.xs.copyWith(color: w.error ? c.sos : c.muted))),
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
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: value ? c.moss : c.surface3, borderRadius: BorderRadius.circular(15)),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.34, 1.3, 0.64, 1),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))])),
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
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.line)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: PPText.bodyStrong.copyWith(color: c.ink)),
              if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: PPText.caption.copyWith(color: c.muted))),
            ]),
          ),
          PPSwitch(value: value, onChanged: onChanged),
        ]),
      ),
    );
  }
}

/// Selectable chip (design v2 `.chip`): 38 high pill, surface with a hairline; selected = ink.
class PPChip extends StatelessWidget {
  const PPChip(this.label, {super.key, required this.selected, required this.onTap, this.height = 38, this.danger = false, this.showCheck = false, this.expand = true, this.icon});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;
  final bool danger; // red style for emergency signs
  final bool showCheck;
  final bool expand;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final bg = selected ? (danger ? c.sos : c.btn) : (danger ? c.sosT : c.surface);
    final fg = selected ? (danger ? Colors.white : c.btnFg) : (danger ? c.sos : c.ink);
    return PPTap(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: PPMotion.spring,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: selected || danger ? Colors.transparent : c.line)),
        child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (showCheck && selected) ...[PPIcon(PPIcons.check, size: 16, color: fg), const SizedBox(width: 6)],
          if (icon != null && !(showCheck && selected)) ...[PPIcon(icon!, size: 16, color: fg), const SizedBox(width: 6)],
          if (expand)
            Flexible(child: Text(label, style: PPText.text(13.5, weight: 600, color: fg), overflow: TextOverflow.ellipsis, textAlign: TextAlign.center))
          else
            Flexible(child: Text(label, style: PPText.text(13.5, weight: 600, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}

/// Sliding segmented control (thumb springs between options).
class PPSegmented<T> extends StatelessWidget {
  const PPSegmented({super.key, required this.options, required this.value, required this.onChanged, this.fontSize = 13.5});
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
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(999)),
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
                color: c.isDark ? c.surface3 : c.surface,
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))],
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
                          style: PPText.text(fontSize, weight: 600, color: k == i ? c.ink : c.ink2),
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
            width: i == step ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == step ? c.ink : c.ink.withValues(alpha: .35), borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    );
  }
}
