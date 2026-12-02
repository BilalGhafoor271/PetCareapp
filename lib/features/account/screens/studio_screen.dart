import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../widgets/account_widgets.dart';

/// Argument used by onboarding / "add a pet": after the studio comes the reveal.
/// Other features open the studio with a plain String petId (edit, then back).
class StudioFlow {
  const StudioFlow(this.petId);
  final String petId;
}

/// 04 · Avatar studio: live animated preview, six option tabs, "Surprise me" dice.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});
  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _bounce = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  late final CurvedAnimation _bounceCurve = CurvedAnimation(parent: _bounce, curve: PPMotion.spring);
  Pet? _pet;
  bool _flow = false;
  bool _init = false;
  AvatarSpec _spec = const AvatarSpec();
  String _tab = 'fur';

  static const _tabs = [('species', 'Species'), ('fur', 'Fur'), ('ears', 'Ears'), ('pattern', 'Markings'), ('mood', 'Mood'), ('acc', 'Extras')];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final pets = context.appRead.pets;
    if (arg is StudioFlow) {
      _flow = true;
      _pet = pets.byId(arg.petId);
    } else {
      _pet = arg is String ? pets.byId(arg) : pets.active;
    }
    _spec = _pet?.avatar ?? const AvatarSpec();
  }

  @override
  void dispose() {
    _bounceCurve.dispose();
    _bounce.dispose();
    super.dispose();
  }

  String get _name => _pet?.name ?? 'your pet';

  void _set(AvatarSpec s) {
    HapticFeedback.selectionClick();
    setState(() => _spec = s);
    if (!PPMotion.reduced(context)) _bounce.forward(from: 0);
  }

  void _random() {
    final r = math.Random();
    T pick<T>(List<T> l) => l[r.nextInt(l.length)];
    _set(
      AvatarSpec(
        species: pick(['dog', 'dog', 'cat', 'rabbit']),
        ears: 'auto',
        fur: pick(AvatarSpec.furs).$1,
        pattern: pick(AvatarSpec.patternOptions).$1,
        mood: pick(AvatarSpec.moodOptions).$1,
        acc: pick(AvatarSpec.accOptions).$1,
        accColor: pick(AvatarSpec.accColors).$1,
      ),
    );
  }

  void _done() {
    final p = _pet;
    final nav = Navigator.of(context);
    if (p != null) {
      p.avatar = _spec;
      context.appRead.pets.update(p);
    }
    if (_flow && p != null) {
      nav.pushReplacementNamed(Routes.reveal, arguments: p.id);
    } else {
      toastPP(context, "$_name's new look is saved");
      nav.pop();
    }
  }

  // ---------------------------------------------------------------- preview
  Widget _preview(double size) {
    final c = context.pp;
    final t = _bounceCurve;
    return AnimatedBuilder(
      animation: _bounce,
      builder: (_, child) {
        // keyframes: none → up 16 & squash → settle → none
        final v = _bounce.isAnimating ? t.value : 1.0;
        double dy = 0, sx = 1, sy = 1;
        if (v < .33) {
          final k = v / .33;
          dy = -16 * k;
          sx = 1 + .05 * k;
          sy = 1 - .05 * k;
        } else if (v < .66) {
          final k = (v - .33) / .33;
          dy = -16 * (1 - k);
          sx = 1.05 - .08 * k;
          sy = .95 + .08 * k;
        } else if (v < 1) {
          final k = ((v - .66) / .34).clamp(0.0, 1.0);
          sx = .97 + .03 * k;
          sy = 1.03 - .03 * k;
        }
        return Transform.translate(
          offset: Offset(0, dy),
          child: Transform(alignment: Alignment.bottomCenter, transform: Matrix4.diagonal3Values(sx, sy, 1), child: child),
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned(
            left: size * .2,
            right: size * .2,
            bottom: -14,
            child: Container(
              height: 18,
              decoration: BoxDecoration(color: c.ink.withValues(alpha: .18), borderRadius: const BorderRadius.all(Radius.elliptical(100, 9))),
            ),
          ),
          PetAvatar(spec: _spec, size: size, background: '#FFFFFF', animate: true, label: "$_name's avatar preview"),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- option panels
  Widget _optionTile(String label, AvatarSpec s, bool on, double h, double avatarSize, int i) {
    final c = context.pp;
    return PPEnter(
      key: ValueKey('$_tab-$label'),
      index: i,
      child: PPTap(
        onTap: () => _set(s),
        selected: on,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: PPMotion.select,
          height: h,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? c.ink : c.line, width: on ? 2.5 : 1.5),
            boxShadow: on ? const [BoxShadow(color: Color(0x241F3A2E), blurRadius: 16, offset: Offset(0, 6))] : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PetAvatar(spec: s, size: avatarSize, background: '#EEF2E6', animate: false, label: label),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PPText.text(12, weight: 700, color: c.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swatch(String hex, String label, bool on, double size, VoidCallback onTap) {
    final c = context.pp;
    final light = ['#EFD9B4', '#F4F1EC', '#A9AFB5', '#F5C04A'].contains(hex.toUpperCase());
    return PPTap(
      onTap: onTap,
      selected: on,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: PPMotion.select,
        curve: PPMotion.spring,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: hexColor(hex),
          shape: BoxShape.circle,
          border: Border.all(color: on ? Colors.white : c.ink.withValues(alpha: .15), width: on ? 3 : 1.5),
          boxShadow: on ? [BoxShadow(color: c.ink, spreadRadius: 2.5)] : null,
        ),
        child: on ? PPIcon(PPIcons.check, size: 20, color: light ? const Color(0xFF1F3A2E) : Colors.white) : null,
      ),
    );
  }

  Widget _panel() {
    final c = context.pp;
    final m = _spec;
    if (_tab == 'fur') {
      final furs = AvatarSpec.furs;
      final label = furs.where((f) => f.$1 == m.fur).firstOrNull?.$2 ?? 'Custom';
      Widget row(int from) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [for (final (hex, l) in furs.sublist(from, from + 4)) _swatch(hex, l, m.fur == hex, 56, () => _set(m.copyWith(fur: hex)))],
      );
      return Column(
        key: const ValueKey('fur'),
        children: [
          row(0),
          const SizedBox(height: 14),
          row(4),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Fur: '),
                TextSpan(
                  text: label,
                  style: TextStyle(color: c.ink, fontWeight: FontWeight.w800),
                ),
                const TextSpan(text: '. Ears and markings shade to match.'),
              ],
            ),
            textAlign: TextAlign.center,
            style: PPText.text(14, color: c.muted),
          ),
        ],
      );
    }

    final opts = switch (_tab) {
      'species' => AvatarSpec.speciesOptions,
      'ears' => AvatarSpec.earOptions,
      'pattern' => AvatarSpec.patternOptions,
      'mood' => AvatarSpec.moodOptions,
      _ => AvatarSpec.accOptions,
    };
    final five = _tab == 'acc';
    final cur = switch (_tab) {
      'species' => m.species,
      'ears' => m.effectiveEars,
      'pattern' => m.pattern,
      'mood' => m.mood,
      _ => m.acc,
    };
    AvatarSpec withOpt(String k) => switch (_tab) {
      'species' => m.copyWith(species: k, ears: 'auto'),
      'ears' => m.copyWith(ears: k),
      'pattern' => m.copyWith(pattern: k),
      'mood' => m.copyWith(mood: k),
      _ => m.copyWith(acc: k),
    };
    final cols = five ? 5 : 4;
    final gap = five ? 8.0 : 10.0;
    return Column(
      key: ValueKey(_tab),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < cols; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(child: i < opts.length ? _optionTile(opts[i].$2, withOpt(opts[i].$1), cur == opts[i].$1, five ? 82 : 92, five ? 46 : 58, i) : const SizedBox()),
            ],
          ],
        ),
        if (five && m.acc != 'none') ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Color', style: PPText.text(13, weight: 700, color: c.muted)),
              const SizedBox(width: 6),
              for (final (hex, l) in AvatarSpec.accColors) ...[const SizedBox(width: 6), _swatch(hex, l, m.accColor == hex, 40, () => _set(m.copyWith(accColor: hex)))],
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final bg =
        '<svg viewBox="0 0 390 480" xmlns="http://www.w3.org/2000/svg" preserveAspectRatio="xMidYMid slice">'
        '<circle cx="195" cy="250" r="170" fill="${c.isDark ? colorHex(c.soft) : '#E4EBD9'}"/>'
        '<circle cx="195" cy="250" r="120" fill="${c.isDark ? colorHex(c.line) : '#DDE7CF'}"/>'
        '<path d="M0 400 C90 372 160 384 220 394 C290 406 340 392 390 380 L390 480 L0 480Z" fill="${c.isDark ? colorHex(c.surface) : '#CBDAB9'}"/></svg>';

    final header = _flow
        ? OnboardingBar(
            step: 3,
            trailing: PPTap(
              onTap: () => popToRoot(context),
              semanticLabel: 'Skip',
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text('Skip', style: PPText.text(16, weight: 700, color: c.ink)),
                ),
              ),
            ),
          )
        : Row(
            children: [
              PPIconButton(PPIcons.back, label: 'Back', square: true, onTap: () => Navigator.of(context).maybePop()),
              Expanded(
                child: Center(
                  child: Text('Edit avatar', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
                ),
              ),
              const SizedBox(width: 44),
            ],
          );

    return Scaffold(
      backgroundColor: c.ground,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: SvgPicture.string(bg, fit: BoxFit.cover)),
                Padding(
                  padding: EdgeInsets.fromLTRB(24, top + 12, 24, 14),
                  child: Column(
                    children: [
                      header,
                      const SizedBox(height: 10),
                      PPEnter(
                        child: Text(
                          'Make it look like $_name',
                          textAlign: TextAlign.center,
                          style: PPText.screenTitle.copyWith(color: c.ink),
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final size = math.min(232.0, math.max(120.0, box.maxHeight - 70));
                            return Stack(
                              alignment: Alignment.center,
                              children: [
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _preview(size),
                                    const SizedBox(height: 22),
                                    Container(
                                      height: 34,
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(999)),
                                      alignment: Alignment.center,
                                      child: Text(_name, style: PPText.display(16, color: c.onInk)),
                                    ),
                                  ],
                                ),
                                Positioned(
                                  right: 4,
                                  bottom: 50,
                                  child: PPIconButton(PPIcons.dice, label: 'Surprise me', square: true, size: 48, iconSize: 24, onTap: _random),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: const [BoxShadow(color: Color(0x141F3A2E), blurRadius: 30, offset: Offset(0, -8))],
            ),
            padding: EdgeInsets.only(top: 10, bottom: 16 + bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(color: c.line, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                SizedBox(
                  height: 60,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    children: [
                      for (final (k, l) in _tabs) ...[
                        PPTap(
                          onTap: () => setState(() => _tab = k),
                          selected: _tab == k,
                          semanticLabel: l,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: _tab == k ? c.ink : c.ground, borderRadius: BorderRadius.circular(999)),
                            child: Text(
                              l,
                              style: PPText.text(15, weight: _tab == k ? 800 : 600, color: _tab == k ? c.onInk : c.ink),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: AnimatedSize(duration: const Duration(milliseconds: 250), curve: PPMotion.standard, alignment: Alignment.topCenter, child: _panel()),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: PPButton(_flow ? "That's $_name!" : 'Save look', trailingIcon: PPIcons.check, onTap: _done),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
