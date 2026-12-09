import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../widgets/ai_widgets.dart';

(Color, Color) _sevColors(BuildContext context, String sev) {
  final c = context.pp;
  return switch (sev) { 'Emergency' => (c.sosT, c.sos), 'Urgent' => (c.amberT, c.amber), _ => (c.mossT, c.moss) };
}

String _steps(int n) => '$n ${n == 1 ? 'step' : 'steps'}';

/// First-aid guides with a search box (design 52). Works offline.
class FirstAidScreen extends StatefulWidget {
  const FirstAidScreen({super.key});
  @override
  State<FirstAidScreen> createState() => _FirstAidScreenState();
}

class _FirstAidScreenState extends State<FirstAidScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final q = _q.trim().toLowerCase();
    final all = AppContent.instance.guides.where((g) => q.isEmpty || '${g['t']} ${(g['steps'] as List).join(' ')}'.toLowerCase().contains(q)).toList();
    final emergency = all.where((g) => g['sev'] == 'Emergency').toList();
    final other = all.where((g) => g['sev'] != 'Emergency').toList();
    PPListRow row(Map<String, dynamic> g, bool red) => PPListRow(
          leading: PPIconBox(PPIcons.aid, background: c.sosT, color: red ? c.sos : c.ink),
          title: g['t'] as String,
          subtitle: _steps((g['steps'] as List).length),
          chevron: true,
          onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id']),
        );
    return PPSubPage(
      title: 'First aid',
      subtitle: 'Works offline',
      gap: 0,
      children: [
        PPField(hint: 'Search: choking, bleeding, sting…', icon: PPIcons.search, onChanged: (v) => setState(() => _q = v)),
        const SizedBox(height: 12),
        PPCard(
          color: c.sosT,
          onTap: () => Navigator.pushNamed(context, Routes.sos),
          semanticLabel: 'Helplines. Poison control and 24/7 emergency help',
          child: Row(children: [
            SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(PPIcons.phone, size: 24, color: c.sos))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Helplines', style: PPText.h4.copyWith(color: c.sos)),
                const SizedBox(height: 4),
                Text('Poison control and 24/7 emergency help', style: PPText.xs.copyWith(color: c.ink2)),
              ]),
            ),
            PPIcon(PPIcons.chev, size: 18, color: c.ink),
          ]),
        ),
        if (emergency.isNotEmpty) ...[const AiEyebrow('Emergency'), PPGroup(children: [for (final g in emergency) row(g, true)])],
        if (other.isNotEmpty) ...[const AiEyebrow('Other'), PPGroup(children: [for (final g in other) row(g, false)])],
        if (all.isEmpty) ...[const SizedBox(height: 22), const PPCard(child: PPEmpty('No guide found. Try another word.'))],
      ],
    );
  }
}

/// One guide (design 53): big numbered steps, optional timer for steps that mention seconds or minutes.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, this.id});
  final String? id;

  static final _timeRe = RegExp(r'(\d+)\s*(seconds?|minutes?|mins?)\b', caseSensitive: false);

  /// "Do X. Then Y." → title "Do X", detail "Then Y." (the first sentence is the step's headline).
  static (String, String) _split(String step) {
    final m = RegExp(r'^(.+?[.!?])\s+(.+)$').firstMatch(step.trim());
    if (m == null) return (step.trim().replaceAll(RegExp(r'\.$'), ''), '');
    return (m.group(1)!.replaceAll(RegExp(r'\.$'), ''), m.group(2)!);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final gid = id ?? ModalRoute.of(context)?.settings.arguments as String?;
    final g = gid == null ? null : AppContent.instance.guide(gid);
    if (g == null) return const PPSubPage(title: 'First aid', children: [PPCard(child: PPEmpty('Guide not found.'))]);
    final steps = (g['steps'] as List).cast<String>();
    final dont = ((g['dont'] as List?) ?? const []).cast<String>();
    final sev = g['sev'] as String? ?? 'Watch';
    final (bg, fg) = _sevColors(context, sev);
    final urgent = sev != 'Watch';
    return PPSubPage(
      title: g['t'] as String,
      subtitle: 'First aid',
      gap: 0,
      bottom: PPButton('Call for help', kind: urgent ? PPButtonKind.sos : PPButtonKind.secondary, icon: PPIcons.phone, onTap: () => Navigator.pushNamed(context, Routes.sos)),
      children: [
        Row(children: [PPBadge(sev == 'Watch' ? 'Handle at home' : sev, background: bg, color: fg)]),
        const SizedBox(height: 12),
        Text(urgent ? 'Do these steps now.' : 'Follow these steps.', style: PPText.d2.copyWith(color: c.ink)),
        const SizedBox(height: 6),
        Text('Stay calm and keep your pet still.', style: PPText.p.copyWith(color: c.ink2)),
        const SizedBox(height: 16),
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          PPCard(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: _split(steps[i]).$2.isEmpty && _timer(steps[i]) == null ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: urgent ? c.sosT : c.surface2, borderRadius: BorderRadius.circular(12)),
                child: Text('${i + 1}', style: PPText.number(20, color: urgent ? c.sos : c.ink)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Builder(builder: (context) {
                  final (t, sub) = _split(steps[i]);
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: PPText.h4.copyWith(fontSize: 16, height: 1.3, color: c.ink)),
                    if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: PPText.sm.copyWith(color: c.ink2))),
                    ?_timer(steps[i]),
                  ]);
                }),
              ),
            ]),
          ),
        ],
        if (dont.isNotEmpty) ...[
          const SizedBox(height: 10),
          PPCard(
            color: c.amberT,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardTitle("Don't", icon: PPIcons.x, color: c.amber),
              const SizedBox(height: 4),
              BulletList([for (final d in dont) d.replaceAll(RegExp(r'\.$'), '')]),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        const AiDisclaimer(text: 'First-aid basics for pet owners. Not a diagnosis.'),
      ],
    );
  }

  Widget? _timer(String step) {
    final m = _timeRe.firstMatch(step);
    if (m == null) return null;
    final n = int.parse(m.group(1)!);
    final secs = m.group(2)!.toLowerCase().startsWith('s') ? n : n * 60;
    if (secs < 5 || secs > 3600) return null;
    return Padding(padding: const EdgeInsets.only(top: 10), child: _StepTimer(seconds: secs));
  }
}

class _StepTimer extends StatefulWidget {
  const _StepTimer({required this.seconds});
  final int seconds;
  @override
  State<_StepTimer> createState() => _StepTimerState();
}

class _StepTimerState extends State<_StepTimer> {
  Timer? _t;
  int _left = 0;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_t != null) {
      _t!.cancel();
      setState(() {
        _t = null;
        _left = 0;
      });
      return;
    }
    setState(() => _left = widget.seconds);
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        setState(() => _t = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    String fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    return Align(
      alignment: Alignment.centerLeft,
      child: PPPillButton(
        _t == null ? 'Start ${fmt(widget.seconds)} timer' : '${fmt(_left)} · stop',
        icon: PPIcons.clock,
        background: _t == null ? c.ground : c.ink,
        color: _t == null ? c.ink : c.onInk,
        onTap: _toggle,
      ),
    );
  }
}

/// SOS (design 54): "Stay calm." hero with a slide-to-call control, region poison helplines (tel:),
/// and quick first-aid guides. Numbers open the phone app; nothing is sent online.
class SosScreen extends StatelessWidget {
  const SosScreen({super.key});

  static Future<void> call(BuildContext context, String phone) async {
    final uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) toastPP(context, 'Could not open the phone app. Dial $phone.');
    } catch (_) {
      if (context.mounted) toastPP(context, 'Could not open the phone app. Dial $phone.');
    }
  }

  /// "24/7. A consultation fee may apply." → "24/7 · a consultation fee may apply"
  static String _note(String n) => n.split(RegExp(r'\.\s+')).map((p) => p.trim().replaceAll(RegExp(r'\.$'), '')).where((p) => p.isNotEmpty).toList().asMap().entries.map((e) => e.key == 0 ? e.value : lowerFirst(e.value)).join(' · ');

  /// Short name for the slider: "ASPCA Animal Poison Control Center" → "ASPCA".
  static String _short(String name) {
    final first = name.split(' ').first;
    return first.length > 1 && first == first.toUpperCase() && RegExp('[A-Z]').hasMatch(first) ? first : name;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final region = app.region;
    final pet = app.pets.active;
    const quick = ['cpr', 'choke', 'poison', 'bleed', 'heat', 'seizure'];
    final guides = [for (final id in quick) ?AppContent.instance.guide(id)];
    final lines = region.helplines;
    return PPSubPage(
      title: 'SOS',
      subtitle: 'Emergency help',
      gap: 0,
      children: [
        Container(
          decoration: BoxDecoration(color: c.sos, borderRadius: BorderRadius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            const Positioned(right: -30, top: -30, child: Opacity(opacity: .18, child: PPIcon(PPIcons.siren, size: 170, color: Colors.white))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Stay calm.', style: PPText.d2.copyWith(color: Colors.white)),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 250),
                    child: Text('Keep ${pet?.name ?? 'your pet'} warm and still. Start first aid, then call.', style: PPText.text(15, height: 21.75, color: Colors.white.withValues(alpha: .95))),
                  ),
                ),
                if (lines.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  SlideToCall(label: 'Slide to call ${_short('${lines.first[0]}')}', semanticLabel: 'Call ${lines.first[0]}', onCall: () => call(context, '${lines.first[1]}')),
                ],
              ]),
            ),
          ]),
        ),
        if (lines.isNotEmpty) ...[
          AiEyebrow('Poison helplines · ${region.name}'),
          PPGroup(inset: 14, children: [
            for (final h in lines)
              PPListRow(
                title: '${h[0]}',
                subtitle: [if (h.length > 1) '${h[1]}', if (h.length > 2 && '${h[2]}'.isNotEmpty) _note('${h[2]}')].join(' · '),
                trailing: PPIconButton(PPIcons.phone, label: 'Call ${h[0]}', background: c.sosT, color: c.sos, border: false, iconSize: 18, onTap: () => call(context, '${h[1]}')),
              ),
          ]),
        ],
        const AiEyebrow('Quick first aid'),
        for (var i = 0; i < guides.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final g in guides.skip(i).take(2)) ...[
                if (g != guides[i]) const SizedBox(width: 8),
                Expanded(
                  child: PPCard(
                    onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id']),
                    semanticLabel: g['t'] as String,
                    radius: 16,
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      PPIcon(PPIcons.aid, size: 18, color: c.sos),
                      const SizedBox(width: 8),
                      Expanded(child: Text(g['t'] as String, style: PPText.text(13.5, weight: 700, height: 17, color: c.ink), maxLines: 2, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
                ),
              ],
              if (guides.length - i == 1) ...[const SizedBox(width: 8), const Expanded(child: SizedBox())],
            ]),
          ),
        ],
        const SizedBox(height: 16),
        const AiDisclaimer(text: 'Numbers open your phone app. Nothing is sent online by Petlee.'),
      ],
    );
  }
}

/// Slide-to-act control (design `.slide`): drag the white knob all the way right to call.
/// A tap does nothing, so a pocket or a slip can't start a call. Screen readers get a plain button.
class SlideToCall extends StatefulWidget {
  const SlideToCall({super.key, required this.label, required this.onCall, required this.semanticLabel});
  final String label;
  final String semanticLabel;
  final VoidCallback onCall;
  @override
  State<SlideToCall> createState() => _SlideToCallState();
}

class _SlideToCallState extends State<SlideToCall> {
  double _d = 0; // knob offset
  bool _drag = false;
  bool _done = false;

  void _end(double max) {
    if (_d >= max * .85) {
      setState(() {
        _d = max;
        _drag = false;
        _done = true;
      });
      widget.onCall();
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) {
          setState(() {
            _d = 0;
            _done = false;
          });
        }
      });
    } else {
      setState(() {
        _d = 0;
        _drag = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      onTap: widget.onCall,
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, box) {
        final max = box.maxWidth - 64;
        final dur = _drag ? Duration.zero : const Duration(milliseconds: 250);
        return Container(
          height: 64,
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: .18), borderRadius: BorderRadius.circular(999)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            AnimatedPositioned(duration: dur, left: 0, top: 0, bottom: 0, width: _d <= 0 ? 0 : _d + 30, child: ColoredBox(color: Colors.black.withValues(alpha: .15))),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.only(left: 64, right: 16),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(child: Text(_done ? 'Calling…' : widget.label, style: PPText.text(15.5, weight: 700, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  Opacity(opacity: .6, child: Row(mainAxisSize: MainAxisSize.min, children: const [PPIcon(PPIcons.chev, size: 16, color: Colors.white), PPIcon(PPIcons.chev, size: 16, color: Colors.white)])),
                ]),
              ),
            ),
            AnimatedPositioned(
              duration: dur,
              curve: Curves.easeOut,
              left: 6 + _d,
              top: 6,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: _done ? null : (_) => setState(() => _drag = true),
                onHorizontalDragUpdate: _done ? null : (e) => setState(() => _d = (_d + e.delta.dx).clamp(0, max)),
                onHorizontalDragEnd: _done ? null : (_) => _end(max),
                onHorizontalDragCancel: _done ? null : () => _end(max),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: PPIcon(PPIcons.phone, size: 22, color: c.sos),
                ),
              ),
            ),
          ]),
        );
      }),
    );
  }
}
