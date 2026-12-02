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
  return switch (sev) { 'Emergency' => (c.redSoft, c.redText), 'Urgent' => (c.amberSoft, c.amberText), _ => (c.leafSoft, c.leaf) };
}

/// List of first-aid guides with a search box.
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
    const order = ['Emergency', 'Urgent', 'Watch'];
    return PPSubPage(
      title: 'First aid',
      subtitle: 'Works offline',
      children: [
        PPField(hint: 'Search: choking, bleeding, sting…', onChanged: (v) => setState(() => _q = v)),
        PPCard(
          color: c.redSoft,
          onTap: () => Navigator.pushNamed(context, Routes.sos),
          semanticLabel: 'SOS emergency numbers',
          child: Row(children: [
            PPIcon(PPIcons.phone, size: 20, color: c.redText),
            const SizedBox(width: 10),
            Expanded(child: Text('Helplines and first aid', style: PPText.text(15, weight: 800, color: c.redText))),
            PPIcon(PPIcons.chev, size: 18, color: c.redText),
          ]),
        ),
        for (final sev in order)
          if (all.any((g) => g['sev'] == sev))
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PPGroupLabel(sev == 'Watch' ? 'Handle at home' : sev),
              const SizedBox(height: 8),
              PPCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  for (final (i, g) in all.where((g) => g['sev'] == sev).indexed)
                    PPListRow(
                      divider: i > 0,
                      leading: PPIconBox(PPIcons.aid, background: _sevColors(context, sev).$1, color: _sevColors(context, sev).$2, size: 36, iconSize: 18, radius: 12),
                      title: g['t'] as String,
                      subtitle: '${(g['steps'] as List).length} steps',
                      chevron: true,
                      onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id']),
                    ),
                ]),
              ),
            ]),
        if (all.isEmpty) const PPCard(child: PPEmpty('No guide found. Try another word.')),
      ],
    );
  }
}

/// One guide: big numbered steps, optional timer for steps that mention seconds or minutes.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, this.id});
  final String? id;

  static final _timeRe = RegExp(r'(\d+)\s*(seconds?|minutes?|mins?)\b', caseSensitive: false);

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
    return PPSubPage(
      title: g['t'] as String,
      subtitle: 'First aid',
      bottom: sev == 'Emergency' ? PPButton('Call for help', icon: PPIcons.phone, onTap: () => Navigator.pushNamed(context, Routes.sos)) : null,
      children: [
        Row(children: [PPBadge(sev == 'Watch' ? 'Handle at home' : sev, background: bg, color: fg)]),
        if (sev == 'Emergency')
          PPCard(color: c.redSoft, child: Text('Do these steps now. Stay calm and keep your pet still.', style: PPText.text(15, weight: 700, color: c.redText))),
        for (var i = 0; i < steps.length; i++)
          PPEnter(
            index: i,
            child: PPCard(
              child: NumberedStep(i + 1, steps[i], big: true, trailing: _timer(steps[i])),
            ),
          ),
        if (dont.isNotEmpty)
          PPCard(
            color: c.amberSoft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("Don't", style: PPText.headline.copyWith(color: c.amberText, fontSize: 16)),
              BulletList(dont, color: c.amberText, dot: c.amberText),
            ]),
          ),
        const AiDisclaimer(text: 'First-aid basics for pet owners.'),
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

/// SOS: region helplines (tel:) and quick first-aid guides. Works offline.
class SosScreen extends StatelessWidget {
  const SosScreen({super.key});

  static Future<void> _open(BuildContext context, Uri uri, {Uri? fallback}) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && fallback != null) await launchUrl(fallback, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (fallback != null) {
        try {
          await launchUrl(fallback, mode: LaunchMode.externalApplication);
          return;
        } catch (_) {}
      }
      if (context.mounted) toastPP(context, 'Could not open this on your device.');
    }
  }

  static String _digits(String phone) => phone.replaceAll(RegExp(r'[^0-9+]'), '');

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final region = app.region;
    final pet = app.pets.active;
    const quick = ['cpr', 'choke', 'poison', 'bleed', 'heat', 'seizure'];
    final guides = [for (final id in quick) ?AppContent.instance.guide(id)];
    return PPSubPage(
      title: 'SOS',
      subtitle: 'Emergency help',
      children: [
        PPCard(
          color: c.redSoft,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PPIconBox(PPIcons.alarm, background: c.red, color: Colors.white, size: 44, radius: 14),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Stay calm', style: PPText.section.copyWith(color: c.redText)),
                const SizedBox(height: 4),
                Text('Keep ${pet?.name ?? 'your pet'} warm and still. Start first aid, then call.', style: PPText.text(15, height: 21, color: c.redText)),
              ]),
            ),
          ]),
        ),
        if (region.helplines.isNotEmpty)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PPGroupLabel('Poison helplines · ${region.name}'),
            const SizedBox(height: 8),
            PPCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                for (final (i, h) in region.helplines.indexed)
                  PPListRow(
                    divider: i > 0,
                    title: '${h[0]}',
                    subtitle: [if (h.length > 1) '${h[1]}', if (h.length > 2 && '${h[2]}'.isNotEmpty) '${h[2]}'].join(' · '),
                    trailing: PPIconButton(PPIcons.phone, label: 'Call ${h[0]}', background: c.redSoft, color: c.redText, onTap: () => _open(context, Uri(scheme: 'tel', path: _digits('${h[1]}')))),
                    onTap: () => _open(context, Uri(scheme: 'tel', path: _digits('${h[1]}'))),
                  ),
              ]),
            ),
          ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const PPGroupLabel('Quick first aid'),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final g in guides)
                SizedBox(
                  width: w,
                  child: PPCard(
                    onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id']),
                    semanticLabel: g['t'] as String,
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      PPIcon(PPIcons.aid, size: 18, color: c.redText),
                      const SizedBox(width: 8),
                      Expanded(child: Text(g['t'] as String, style: PPText.text(14, weight: 800, color: c.ink), maxLines: 2, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
                ),
            ]);
          }),
        ]),
        PPButton('All first-aid guides', kind: PPButtonKind.secondary, onTap: () => Navigator.pushNamed(context, Routes.firstAid)),
        const AiDisclaimer(text: 'Numbers open your phone app. Nothing is sent online by PawPilot.'),
      ],
    );
  }
}
