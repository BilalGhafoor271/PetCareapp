import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/avatar/pet_avatar.dart';
import '../../core/avatar/sample_photos.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../../data/pets_store.dart';
import '../../shell/main_shell.dart';
import 'ai_store.dart';
import 'widgets/ai_widgets.dart';
import '../../core/line_icons.dart';

/// Pop-up curve for the ask bar and the cards.
const _kEase = Cubic(0.22, 1, 0.36, 1);

/// Petlee AI tab ("Ask"): the pet's photo on a yolk card with "Start symptom check", four round
/// shortcuts (Body map, Food check, First aid, Emergency), recent checks, ready questions, and an
/// "Ask about Milo" bar fixed above the tab bar. Everything runs on the phone.
///
/// Each time the tab becomes visible (the shell keeps tabs alive in an IndexedStack) the ask bar
/// pops up and the cards fade in with a short stagger. No motion with Reduce Motion on.
class AiTab extends StatefulWidget {
  const AiTab({super.key});

  @override
  State<AiTab> createState() => _AiTabState();
}

class _AiTabState extends State<AiTab> with SingleTickerProviderStateMixin {
  // ask bar 380 ms, then up to 5 cards, 50 ms apart, 380 ms each
  static const _bar = 380, _step = 50, _card = 380, _items = 5;
  static const _total = (_items - 1) * _step + _card + 40;

  late final AnimationController _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: _total));
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ShellScope.of(context)?.current;
    final visible = current == null || current == AppTab.ai;
    if (visible && !_shown) {
      if (PPMotion.reduced(context)) {
        _ctl.value = 1;
      } else {
        _ctl.forward(from: 0);
      }
    } else if (!visible && _shown) {
      _ctl.stop();
      _ctl.value = PPMotion.reduced(context) ? 1 : 0;
    }
    _shown = visible;
  }

  Animation<double> _interval(int startMs, int lengthMs) => CurvedAnimation(
        parent: _ctl,
        curve: Interval(startMs / _total, ((startMs + lengthMs) / _total).clamp(0, 1), curve: _kEase),
      );

  // built once, so rebuilds don't add listeners to the controller
  late final Animation<double> _barIn = _interval(0, _bar);
  late final List<Animation<double>> _cardsIn = [for (var i = 0; i < _items; i++) _interval(40 + i * _step, _card)];

  Widget _rise(int i, Widget child) => _Rise(animation: _cardsIn[i], child: child);

  @override
  void dispose() {
    for (final a in [_barIn, ..._cardsIn]) {
      (a as CurvedAnimation).dispose();
    }
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final name = pet?.name ?? 'your pet';
    final checks = pet == null ? <AiCheck>[] : app.ai.history(pet.id);
    void go(String r) => Navigator.pushNamed(context, r);

    final he = pet?.sex == 'f' ? 'she' : 'he';
    final canSwitch = app.pets.pets.length > 1;

    return PPTabPage(
      title: 'Ask Petlee',
      gap: 0,
      titleWidget: Row(children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: PPColors.yolk, borderRadius: BorderRadius.circular(9)),
          child: const PPIcon(PPLineIcons.paw, size: 17, color: PPColors.onYolk),
        ),
        const SizedBox(width: 8),
        Flexible(child: Text('Ask Petlee', style: PPText.text(17, weight: 600, height: 22, color: c.ink), maxLines: 1)),
      ]),
      actions: [PPIconButton(PPLineIcons.history, label: 'Past checks', square: true, onTap: () => go(Routes.aiHistory))],
      bottom: _AskBar(name: name, animation: _barIn),
      children: [
        const SizedBox(height: 8),
        _rise(0, _PetHero(
            pet: pet,
            canSwitch: canSwitch,
            onStart: () => go(Routes.symptomCheck),
            onSymptom: (q) => Navigator.pushNamed(context, Routes.symptomCheck, arguments: [q]),
            onPet: canSwitch ? () => _pickPet(context) : null,
          )),
        const SizedBox(height: 18),
        _rise(
          1,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _Shortcut(icon: PPLineIcons.target, label: 'Body map', onTap: () => go(Routes.bodyMap))),
            Expanded(child: _Shortcut(icon: PPLineIcons.bowl, label: 'Food check', onTap: () => go(Routes.food))),
            Expanded(child: _Shortcut(icon: PPLineIcons.aid, label: 'First aid', onTap: () => go(Routes.firstAid))),
            Expanded(child: _Shortcut(icon: PPLineIcons.siren, label: 'Emergency', sos: true, onTap: () => go(Routes.sos))),
          ]),
        ),
        if (checks.isNotEmpty)
          _rise(
            2,
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Section('Recent checks', action: 'See all', onAction: () => go(Routes.aiHistory)),
              _ListCard(children: [
                for (final x in checks.take(2)) _CheckRow(check: x, onTap: () => openCheck(context, x, foodRoute: Routes.food, triageRoute: Routes.triage)),
              ]),
            ]),
          ),
        const SizedBox(height: 20),
        _rise(
          3,
          _QuickAsks(
            questions: ['Can $he eat grapes?', 'Threw up after dinner', 'Not eating', 'Scratching a lot'],
            onTap: (q) => Navigator.pushNamed(context, Routes.chat, arguments: q),
          ),
        ),
      ],
    );
  }

  void _pickPet(BuildContext context) {
    final app = context.appRead;
    showPPSheet(context, title: 'Which pet?', builder: (ctx) {
      final c = ctx.pp;
      return PPGroup(children: [
        for (final p in app.pets.pets)
          PPListRow(
            leading: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 40, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
            title: p.name,
            subtitle: '${p.breed.isEmpty ? p.speciesLabel : p.breed} · ${p.ageLabel}',
            trailing: p.id == app.pets.active?.id ? PPIcon(PPLineIcons.check, color: c.moss) : null,
            onTap: () {
              app.pets.select(p.id);
              Navigator.pop(ctx);
            },
          ),
      ]);
    });
  }
}

/// The one yolk moment ("Big question"): a small pet chip, "Is something wrong with Milo?",
/// three common symptoms to start from, and one ink "Start symptom check" button.
/// A soft glow and a large faint paw sit behind it. With more than one pet the chip switches pet.
class _PetHero extends StatelessWidget {
  const _PetHero({required this.pet, required this.canSwitch, required this.onStart, required this.onSymptom, this.onPet});
  final Pet? pet;
  final bool canSwitch;
  final VoidCallback onStart;
  final ValueChanged<String> onSymptom;
  final VoidCallback? onPet;

  static const _quick = ['Vomiting', 'Not eating', 'Limping'];

  @override
  Widget build(BuildContext context) {
    const ink = PPColors.onYolk;
    const paper = Color(0xFFFDFBF7);
    final p = pet;
    final name = p?.name ?? 'your pet';
    final title = PPText.display(28, height: 31, weight: 600, spacing: -0.56, color: ink);
    return Container(
      decoration: BoxDecoration(color: PPColors.yolk, borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        // soft light in the top corner and a big faint paw in the bottom corner
        Positioned(
          right: -70,
          top: -90,
          child: Container(
            width: 230,
            height: 230,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Colors.white.withValues(alpha: .38), Colors.white.withValues(alpha: 0)])),
          ),
        ),
        Positioned(right: -26, bottom: 34, child: Transform.rotate(angle: -.3, child: PPIcon(PPLineIcons.paw, size: 150, color: ink.withValues(alpha: .07)))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // pet chip
            PPTap(
              onTap: onPet,
              semanticLabel: canSwitch ? '$name. Choose pet' : name,
              haptic: false,
              child: Container(
                height: 36,
                padding: EdgeInsets.fromLTRB(4, 4, canSwitch ? 8 : 12, 4),
                decoration: BoxDecoration(color: paper.withValues(alpha: .6), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (p != null)
                    PetAvatar(spec: p.avatar, photo: p.photoPath, size: 28, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
                  const SizedBox(width: 8),
                  Text(name, style: PPText.text(14, weight: 600, color: ink)),
                  if (canSwitch) ...[const SizedBox(width: 4), const PPIcon(PPLineIcons.down, size: 14, color: ink)],
                ]),
              ),
            ),
            const SizedBox(height: 16),
            // the big question, the name highlighted like the rest of the app
            Text.rich(
              TextSpan(style: title, children: [
                const TextSpan(text: 'Is something wrong\nwith '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned(left: -2, right: -2, bottom: 1, child: Container(height: 10, decoration: BoxDecoration(color: paper.withValues(alpha: .75), borderRadius: BorderRadius.circular(3)))),
                    Text(name, style: title),
                  ]),
                ),
                const TextSpan(text: '?'),
              ]),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text('Tell me what you see and I’ll tell you how urgent it is', style: PPText.text(14.5, weight: 400, height: 20.3, color: const Color(0xFF4F4634))),
            ),
            const SizedBox(height: 14),
            // start from a common sign
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final q in _quick)
                PPTap(
                  onTap: () => onSymptom(q),
                  semanticLabel: 'Start with $q',
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(color: paper.withValues(alpha: .55), borderRadius: BorderRadius.circular(10), border: Border.all(color: ink.withValues(alpha: .08))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const PPIcon(PPLineIcons.plus, size: 12, color: ink),
                      const SizedBox(width: 4),
                      Text(q, style: PPText.text(13, weight: 500, color: ink)),
                    ]),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            PPTap(
              onTap: onStart,
              semanticLabel: 'Start symptom check',
              child: Container(
                height: 54,
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: ink.withValues(alpha: .18), blurRadius: 14, offset: const Offset(0, 6))],
                ),
                child: Row(children: [
                  const PPIcon(PPLineIcons.steth, size: 19, color: paper),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Start symptom check', style: PPText.text(15.5, weight: 600, color: paper))),
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: PPColors.yolk, borderRadius: BorderRadius.circular(12)),
                    child: const PPIcon(PPLineIcons.chev, size: 17, color: ink),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Round-square shortcut with a label under it. [sos] tints it red (Emergency).
class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.onTap, this.sos = false});
  final String icon, label;
  final VoidCallback onTap;
  final bool sos;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final fg = sos ? c.sos : c.ink;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sos ? c.sosT : c.surface,
            borderRadius: BorderRadius.circular(18),
            border: sos ? null : Border.all(color: c.line),
          ),
          child: PPIcon(icon, size: 23, color: fg),
        ),
        const SizedBox(height: 7),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(13, weight: 500, color: fg)),
      ]),
    );
  }
}

/// Ready questions in one side-scrolling row: tap one to start a chat with it.
class _QuickAsks extends StatelessWidget {
  const _QuickAsks({required this.questions, required this.onTap});
  final List<String> questions;
  final ValueChanged<String> onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return LayoutBuilder(builder: (context, box) {
      return SizedBox(
        height: 40,
        child: OverflowBox(
          maxWidth: box.maxWidth + 40,
          minWidth: box.maxWidth + 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: questions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) => PPTap(
              onTap: () => onTap(questions[i]),
              semanticLabel: 'Ask: ${questions[i]}',
              child: Container(
                height: 40,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line2)),
                child: Text(questions[i], style: PPText.text(14, weight: 400, color: c.ink)),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Fade and rise 12 pt (cards entering).
class _Rise extends AnimatedWidget {
  const _Rise({required Animation<double> animation, required this.child}) : super(listenable: animation);
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    if (t >= 1) return child;
    return Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.translate(offset: Offset(0, PPMotion.rise * (1 - t)), child: child));
  }
}

/// Card holding rows separated by full-width hairlines (mock `.card.list`).
class _ListCard extends StatelessWidget {
  const _ListCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Container(height: 1, color: c.line),
          children[i],
        ],
      ]),
    );
  }
}

/// Recent check row with a quiet radius-6 tag.
class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.check, required this.onTap});
  final AiCheck check;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final x = check;
    final tag = checkTag(context, x);
    return PPTap(
      onTap: onTap,
      semanticLabel: '${x.title}. ${tag.text}',
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(x.title, style: PPText.text(15.5, weight: 500, height: 20, color: c.ink), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text('${x.kindLabel} · ${Fmt.dayLabel(x.date)}', style: PPText.text(13, weight: 400, height: 17, color: c.muted)),
            ]),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: tag.background, borderRadius: BorderRadius.circular(6)),
            child: Text(tag.text, style: PPText.text(12.5, weight: 600, height: 17, color: tag.color)),
          ),
        ]),
      ),
    );
  }
}

/// Section title (Bricolage 600, 20) with a plain "See all" link, margins 32 / 12.
class _Section extends StatelessWidget {
  const _Section(this.title, {required this.action, required this.onAction});
  final String title, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Semantics(header: true, child: Text(title, style: PPText.display(20, height: 24, weight: 600, spacing: -0.2, color: c.ink)))),
        PPTap(
          onTap: onAction,
          semanticLabel: action,
          child: Align(alignment: Alignment.centerRight, widthFactor: 1, child: Text(action, style: PPText.text(14, weight: 500, color: c.ink2))),
        ),
      ]),
    );
  }
}

/// "Ask about Milo" bar, fixed above the floating tab bar: typing here opens the chat.
/// Each time the Ask tab opens ([animation] starts forward) it plays its own entrance:
/// springs up from behind the tab bar with a small overshoot, a yolk glow pulses around it,
/// the send button pops in, the hint types itself out, a soft shine sweeps across, and the
/// arrow nudges up once. Reduced motion shows it straight away.
class _AskBar extends StatefulWidget {
  const _AskBar({required this.name, required this.animation});
  final String name;
  final Animation<double> animation;
  @override
  State<_AskBar> createState() => _AskBarState();
}

class _AskBarState extends State<_AskBar> with TickerProviderStateMixin {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  late final AnimationController _fx = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  // the attention replay: glow, hint retypes, shine, arrow nudge (no rise)
  late final AnimationController _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  Timer? _idleTimer;
  static const _idleGap = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    _fx.addStatusListener((s) {
      if (s == AnimationStatus.completed) _scheduleIdle();
    });
    _idle.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _idle.value = 0;
        _scheduleIdle();
      }
    });
    _focus.addListener(_onUserChange);
    _ctl.addListener(_onUserChange);
    widget.animation.addStatusListener(_onParent);
    if (widget.animation.status == AnimationStatus.forward) _fx.forward(from: 0);
    if (widget.animation.status == AnimationStatus.completed) _fx.value = 1;
  }

  void _onParent(AnimationStatus s) {
    if (!mounted) return;
    if (s == AnimationStatus.forward) {
      _fx.forward(from: 0);
    } else if (s == AnimationStatus.dismissed) {
      _stopIdle();
      _fx.stop();
      _fx.value = 0;
    } else if (s == AnimationStatus.completed && !_fx.isAnimating && _fx.value == 0) {
      _fx.value = 1; // reduced motion: jumped straight to the end
    }
  }

  /// Quiet: the user hasn't typed and the field isn't focused, and the Ask tab is showing.
  bool get _quiet => mounted && !_focus.hasFocus && _ctl.text.isEmpty && widget.animation.value > 0 && !PPMotion.reduced(context);

  void _scheduleIdle() {
    _idleTimer?.cancel();
    if (!_quiet) return;
    _idleTimer = Timer(_idleGap, () {
      _idleTimer = null;
      if (_quiet && _fx.value >= 1) _idle.forward(from: 0);
    });
  }

  void _stopIdle() {
    _idleTimer?.cancel();
    _idleTimer = null;
    _idle.stop();
    _idle.value = 0;
  }

  void _onUserChange() {
    if (_focus.hasFocus || _ctl.text.isNotEmpty) {
      if (_idleTimer != null || _idle.value > 0) _stopIdle();
    } else if (_idleTimer == null && !_idle.isAnimating) {
      _scheduleIdle();
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    widget.animation.removeStatusListener(_onParent);
    _focus.dispose();
    _idle.dispose();
    _fx.dispose();
    _ctl.dispose();
    super.dispose();
  }

  void _send() {
    final t = _ctl.text.trim();
    _ctl.clear();
    FocusScope.of(context).unfocus();
    Navigator.pushNamed(context, Routes.chat, arguments: t.isEmpty ? null : t);
  }

  // 0..1 progress of [t] inside [a]..[b]
  static double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    // sits 92 pt above the bottom (tab bar 66 + margins)
    final bottom = 92 + MediaQuery.paddingOf(context).bottom * .6;
    final hint = 'Ask about ${widget.name}';
    return Container(
      padding: EdgeInsets.fromLTRB(16, 28, 16, bottom),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.ground.withValues(alpha: 0), c.ground], stops: const [0, .45])),
      child: AnimatedBuilder(
        animation: Listenable.merge([_fx, _idle]),
        builder: (context, _) {
          final t = _fx.value;
          final done = t >= 1;
          final i = _idle.value; // 0 unless the attention replay is running
          // 1. spring up with overshoot
          final rise = Curves.easeOutBack.transform(_seg(t, 0, .34));
          final fade = Curves.easeOut.transform(_seg(t, 0, .18));
          // 2. yolk glow: in and out once
          final g = _seg(t, .16, .72);
          final glow = done ? math.sin(math.pi * _seg(i, 0, .6)) : math.sin(math.pi * g);
          // 3. send button pop
          final pop = Curves.easeOutBack.transform(_seg(t, .22, .5));
          // 4. hint types out
          final typed = done ? (i > 0 && i < 1 ? (hint.length * _seg(i, .08, .5)).round() : hint.length) : (hint.length * _seg(t, .28, .66)).round();
          final typing = done ? (i > 0 && i < 1 && typed < hint.length) : typed < hint.length;
          // 5. shine sweep
          final shine = done ? _seg(i, .4, .8) : _seg(t, .5, .82);
          // 6. arrow nudge
          final n = _seg(t, .82, 1);
          final nudge = done ? -5 * math.sin(math.pi * _seg(i, .78, 1)) : -5 * math.sin(math.pi * n);

          final bar = Container(
            height: 56,
            padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Color.lerp(c.line2, PPColors.yolk, glow)!, width: 1 + glow),
              boxShadow: [
                ...c.shadow,
                if (glow > 0) BoxShadow(color: PPColors.yolk.withValues(alpha: .55 * glow), blurRadius: 26 * glow, spreadRadius: 3 * glow),
              ],
            ),
            child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    focusNode: _focus,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    cursorColor: c.ink,
                    style: PPText.text(15.5, color: c.ink),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: hint.substring(0, typed) + (typing && typed > 0 ? '|' : ''),
                      hintStyle: PPText.text(15.5, weight: 400, color: c.muted),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Transform.scale(
                  scale: done ? 1 : pop,
                  child: PPTap(
                    onTap: _send,
                    semanticLabel: 'Ask',
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.btn, borderRadius: BorderRadius.circular(10)),
                      child: Transform.translate(offset: Offset(0, nudge), child: PPIcon(PPLineIcons.up, size: 20, color: c.btnFg)),
                    ),
                  ),
                ),
              ]),
              if (shine > 0 && shine < 1)
                Positioned.fill(
                  left: -16,
                  right: -6,
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: LayoutBuilder(builder: (context, box) {
                        final w = box.maxWidth;
                        return Stack(children: [
                          Positioned(
                            top: 0,
                            bottom: 0,
                            left: -90 + (w + 90) * Curves.easeInOut.transform(shine),
                            width: 90,
                            child: Transform(
                              transform: Matrix4.skewX(-.3),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [
                                    PPColors.yolk.withValues(alpha: 0),
                                    PPColors.yolk.withValues(alpha: .28),
                                    PPColors.yolk.withValues(alpha: 0),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ]);
                      }),
                    ),
                  ),
                ),
            ]),
          );
          if (done) return bar;
          return Opacity(
            opacity: fade,
            child: Transform.translate(
              offset: Offset(0, 56 * (1 - rise)),
              child: Transform.scale(scale: .9 + .1 * rise, child: bar),
            ),
          );
        },
      ),
    );
  }
}
