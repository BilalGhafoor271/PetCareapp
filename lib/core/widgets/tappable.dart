import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../avatar/roaming_pet.dart';
import '../theme/motion.dart';

/// Wraps any child with the design's tap feedback (150 ms, scale 0.96) and a light haptic.
/// Use for cards, tiles and custom buttons. Keeps the 44 pt minimum target via [minSize].
class PPTap extends StatefulWidget {
  const PPTap({super.key, required this.child, this.onTap, this.onLongPress, this.semanticLabel, this.minSize = 44, this.haptic = true, this.selected});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final double minSize;
  final bool haptic;
  final bool? selected;

  @override
  State<PPTap> createState() => _PPTapState();
}

class _PPTapState extends State<PPTap> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = PPMotion.reduced(context);
    // the roaming pet can climb onto anything tappable
    return PetPerch(child: Semantics(
      button: widget.onTap != null,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onLongPress: widget.onLongPress,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: widget.minSize, minHeight: widget.minSize),
          child: AnimatedScale(
            scale: _down && !reduced ? PPMotion.tapScale : 1,
            duration: PPMotion.tap,
            curve: Curves.easeOut,
            child: widget.child,
          ),
        ),
      ),
    ));
  }
}
