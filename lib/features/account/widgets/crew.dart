import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';

/// "Cartoon crew" (log in and sign up, design option C): Petlee yellow, a soft glow, the cartoon
/// cat, dog and rabbit peeking over a white card that holds the form. [logo] shows the Petlee
/// logo at the top (log in), otherwise a back button (sign up). The card sits at the bottom and
/// is as tall as its form; spare room goes above the pets. [shy]: the pets duck behind the card
/// (while a password is typed).
class CrewPage extends StatelessWidget {
  const CrewPage({super.key, required this.child, this.logo = false, this.onBack, this.shy = false, this.compact = false});
  final Widget child;
  final bool logo;
  final VoidCallback? onBack;
  final bool shy;

  /// Smaller pets and top row, so a long form (sign up) fits on the screen without scrolling.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark, // dark status bar icons on yellow, in both modes
      child: Scaffold(
        backgroundColor: PPColors.yolk,
        body: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom + 18),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - pad.top - pad.bottom - 18),
              // on a tall phone the spare room goes between the top row and the pets; on a short
              // one the page scrolls
              child: IntrinsicHeight(child: Column(children: [
                // top row: logo (log in) or back (sign up)
                SizedBox(
                  height: compact ? 40 : 52,
                  child: logo
                      ? const Center(
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            PetleeMark(size: 28, fill: PPColors.onYolk, ink: PPColors.yolk),
                            SizedBox(width: 7),
                            PetleeWordmark(size: 25, color: PPColors.onYolk),
                          ]),
                        )
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 14),
                            child: PPIconButton(PPIcons.back, label: 'Back', background: Colors.transparent, color: PPColors.onYolk, onTap: onBack ?? () => Navigator.maybePop(context)),
                          ),
                        ),
                ),
                const Spacer(),
                SizedBox(height: compact ? 0 : 6),
                // shorter phones get smaller pets so the form still fits
                CrewStickers(shy: shy, scale: !compact ? 1 : ((box.maxHeight - 680) / 300).clamp(.44, .78)),
                // the card paints after the stickers, so their paws tuck behind it
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  padding: EdgeInsets.fromLTRB(20, compact ? 18 : 26, 20, compact ? 16 : 22),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: const [BoxShadow(color: Color(0x553C2800), blurRadius: 40, offset: Offset(0, 24), spreadRadius: -24)],
                  ),
                  child: child,
                ),
              ])),
            ),
          ),
        ),
      ),
    );
  }
}

/// The cat, dog and rabbit cartoons, the dog in front, with a soft white glow behind them.
/// They pop up from behind the card one after another, then gently bob and sway (each to its
/// own beat). Tap one and it hops. [shy]: they duck down behind the card.
class CrewStickers extends StatefulWidget {
  const CrewStickers({super.key, this.shy = false, this.scale = 1});
  final bool shy;
  final double scale; // 1: the design's size
  @override
  State<CrewStickers> createState() => _CrewStickersState();
}

class _CrewStickersState extends State<CrewStickers> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  late final _shy = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: widget.shy ? 1 : 0);
  late final _hops = [for (var i = 0; i < 3; i++) AnimationController(vsync: this, duration: const Duration(milliseconds: 520))];
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still && (_intro.isAnimating || _intro.isCompleted)) return;
    _still = still;
    if (still) {
      _intro.value = 1;
      _idle.stop();
    } else {
      if (!_intro.isCompleted) _intro.forward();
      _idle.repeat();
    }
  }

  @override
  void didUpdateWidget(CrewStickers old) {
    super.didUpdateWidget(old);
    if (old.shy != widget.shy) widget.shy ? _shy.forward() : _shy.reverse();
  }

  @override
  void dispose() {
    _intro.dispose();
    _idle.dispose();
    _shy.dispose();
    for (final h in _hops) {
      h.dispose();
    }
    super.dispose();
  }

  void _hop(int i) {
    HapticFeedback.lightImpact();
    _hops[i].forward(from: 0);
  }

  static Widget _svg(String name, double size) => SvgPicture.asset('assets/brand/crew_$name.svg', width: size, height: size);

  /// One pet: [i] its place in the pop-up order, [phase] its beat, [sway] how much it tilts.
  Widget _pet(int i, String name, double size, {required double phase, double sway = .035, double bob = 3.5}) {
    final intro = CurvedAnimation(parent: _intro, curve: Interval(i * .16, .62 + i * .16, curve: Curves.elasticOut));
    return GestureDetector(
      onTap: () => _hop(i),
      child: AnimatedBuilder(
        animation: Listenable.merge([_intro, _idle, _shy, _hops[i]]),
        builder: (context, child) {
          final t = _idle.value * 2 * math.pi + phase;
          final hop = math.sin(_hops[i].value * math.pi); // 0 → 1 → 0
          final rise = (1 - intro.value) * (size * .55); // starts tucked behind the card
          final duck = Curves.easeInOut.transform(_shy.value) * size * (i == 1 ? .30 : .34);
          final dy = rise + duck + math.sin(t) * bob - hop * 22;
          final angle = math.sin(t * .5 + phase) * sway + hop * (i == 2 ? -.12 : .12) * (1 - _hops[i].value);
          final squash = 1 + math.sin(t) * .012 + hop * .04;
          return Transform.translate(
            offset: Offset(0, dy),
            child: Transform.rotate(
              angle: angle,
              alignment: Alignment.bottomCenter,
              child: Transform.scale(scaleY: squash, scaleX: 2 - squash, alignment: Alignment.bottomCenter, child: child),
            ),
          );
        },
        child: _svg(name, size),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    return ExcludeSemantics(
      child: SizedBox(
        height: 150 * widget.scale,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
          Positioned(
            bottom: -150,
            child: FadeTransition(
              opacity: _intro,
              child: Container(
                width: 360,
                height: 360,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x8CFFFFFF), Color(0x00FFFFFF)], stops: [0, .68])),
              ),
            ),
          ),
          // sizes follow the design's 340 pt wide phone
          Positioned(bottom: -26 * k, left: 0, right: 0, child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Padding(padding: EdgeInsets.only(left: 14 + 10 * (1 - k)), child: _pet(0, 'cat', 118 * k, phase: 0)),
            Padding(padding: EdgeInsets.only(right: 14 + 10 * (1 - k), bottom: 8 * k), child: _pet(2, 'rabbit', 118 * k, phase: 2.1, sway: .045)),
          ])),
          Positioned(bottom: -24 * k, child: _pet(1, 'dog', 176 * k, phase: 4.2, sway: .025, bob: 2.5)),
        ]),
      ),
    );
  }
}

/// How strong a new password is: 0 (too short) to 4 (strong), with a word.
(int, String) passwordStrength(String p) {
  if (p.length < 8) return (0, p.isEmpty ? '' : 'Too short');
  var s = 1;
  if (RegExp(r'[A-Za-z]').hasMatch(p) && RegExp(r'\d').hasMatch(p)) s++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p) || p.length >= 12) s++;
  if (p.length >= 14 && RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p)) s++;
  return (s, const ['', 'Weak password', 'Okay password', 'Good password', 'Strong password'][s]);
}

/// Four little bars under the password, and the word.
class StrengthBar extends StatelessWidget {
  const StrengthBar(this.password, {super.key});
  final String password;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final (n, word) = passwordStrength(password);
    if (password.isEmpty) return const SizedBox.shrink();
    final color = n <= 1 ? c.clay : (n == 2 ? c.amber : c.moss);
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 2, right: 2),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 4,
                decoration: BoxDecoration(color: i < n ? color : c.soft, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Text(word, style: PPText.text(12, weight: 600, color: color)),
        ],
      ),
    );
  }
}
