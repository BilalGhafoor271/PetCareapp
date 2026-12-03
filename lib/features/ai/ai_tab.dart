import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/avatar/pet_avatar.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'ai_store.dart';
import 'widgets/ai_widgets.dart';

/// PawPilot AI tab: tools grid, "try asking", recent checks and a composer dock. All offline.
class AiTab extends StatelessWidget {
  const AiTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final name = pet?.name ?? 'your pet';
    final checks = pet == null ? <AiCheck>[] : app.ai.history(pet.id);

    final tools = [
      ('Symptom check', 'Type what you see', PPIcons.pulse, c.redSoft, c.redText, Routes.symptomCheck),
      ('Body map', 'Tap where it hurts', PPIcons.paw, c.tanSoft, c.tanText, Routes.bodyMap),
      ('First aid', 'Step-by-step guides', PPIcons.aid, c.redSoft, c.redText, Routes.firstAid),
      ('Food check', 'Can $name eat this?', PPIcons.food, c.tanSoft, c.tanText, Routes.food),
    ];

    return PPTabPage(
      title: 'PawPilot AI',
      actions: [PPIconButton(PPIcons.history, label: 'Check history', onTap: () => Navigator.pushNamed(context, Routes.aiHistory))],
      bottom: _Dock(name: name),
      children: [
        PPEnter(index: 1, child: _Heading(name: name, canSwitch: app.pets.pets.length > 1)),
        PPEnter(
          index: 2,
          child: LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (t, s, icon, bg, fg, route) in tools)
                SizedBox(
                  width: w,
                  child: PPCard(
                    onTap: () => Navigator.pushNamed(context, route),
                    semanticLabel: t,
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      height: 84,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        PPIconBox(icon, background: bg, color: fg, size: 42, radius: 14, iconSize: 22),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t, style: PPText.text(16, weight: 800, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(s, style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ]),
                      ]),
                    ),
                  ),
                ),
            ]);
          }),
        ),
        PPEnter(
          index: 2,
          child: PPCard(
            color: c.redSoft,
            onTap: () => Navigator.pushNamed(context, Routes.sos),
            semanticLabel: 'SOS emergency help',
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              PPIconBox(PPIcons.alarm, background: c.red, color: Colors.white, size: 42, radius: 14, iconSize: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('SOS', style: PPText.text(16, weight: 800, color: c.redText)),
                  Text('Helplines and first aid', style: PPText.caption.copyWith(color: c.redText)),
                ]),
              ),
              PPIcon(PPIcons.chev, size: 18, color: c.redText),
            ]),
          ),
        ),
        if (checks.isNotEmpty)
          PPEnter(
            index: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PPSectionHeader('Recent checks', action: 'See all', onAction: () => Navigator.pushNamed(context, Routes.aiHistory)),
              const SizedBox(height: 10),
              PPCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < checks.length && i < 3; i++)
                    PPListRow(
                      divider: i > 0,
                      leading: UrgencyDot(checks[i].urgency),
                      title: checks[i].title,
                      subtitle: '${checks[i].kindLabel} · ${checks[i].kind == 'symptom' ? urgencyLabel(checks[i].urgency) : checks[i].summary} · ${Fmt.dayLabel(checks[i].date)}',
                      chevron: true,
                      onTap: () => _openCheck(context, checks[i]),
                    ),
                ]),
              ),
            ]),
          ),
      ],
    );
  }

  static void _openCheck(BuildContext context, AiCheck c) {
    if (c.kind == 'food') {
      Navigator.pushNamed(context, Routes.food);
    } else if (context.appRead.ai.savedResult(c.id) != null) {
      Navigator.pushNamed(context, Routes.triage, arguments: c.id);
    } else {
      Navigator.pushNamed(context, Routes.aiHistory);
    }
  }
}

/// Composer dock above the floating tab bar: typing here opens the chat.
class _Dock extends StatefulWidget {
  const _Dock({required this.name});
  final String name;
  @override
  State<_Dock> createState() => _DockState();
}

class _DockState extends State<_Dock> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _send() {
    final t = _ctl.text.trim();
    _ctl.clear();
    FocusScope.of(context).unfocus();
    Navigator.pushNamed(context, Routes.chat, arguments: t.isEmpty ? null : t);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final bottom = 14 + 66 + 12 + MediaQuery.paddingOf(context).bottom * .6;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 18, 16, bottom),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.ground.withValues(alpha: 0), c.ground], stops: const [0, .25])),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.isDark ? c.skySoft : const Color(0xFFCFE0F3), width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x141F3A2E), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _ctl,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                style: PPText.text(16, color: c.ink),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Ask anything about ${widget.name}',
                  hintStyle: PPText.text(16, color: c.muted),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            PPIconButton(PPIcons.send, label: 'Send', background: c.sky, color: Colors.white, onTap: _send),
          ]),
        ),
        const SizedBox(height: 6),
        Text('General guidance, not a diagnosis. Works offline.', style: PPText.text(12, color: c.ink2)),
      ]),
    );
  }
}

/// "What's going on with Kongo?". With more than one pet, tap the name to choose which pet you mean.
class _Heading extends StatelessWidget {
  const _Heading({required this.name, required this.canSwitch});
  final String name;
  final bool canSwitch;

  void _pick(BuildContext context) {
    final app = context.appRead;
    showPPSheet(context, title: 'Which pet?', builder: (ctx) {
      final c = ctx.pp;
      return Column(children: [
        for (final (i, p) in app.pets.pets.indexed)
          PPListRow(
            divider: i > 0,
            leading: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 44, background: '#FFE6D3', animate: false, label: p.name),
            title: p.name,
            subtitle: '${p.breed.isEmpty ? p.speciesLabel : p.breed} · ${p.ageLabel}',
            trailing: p.id == app.pets.active?.id ? PPIcon(PPIcons.check, color: c.leaf) : null,
            onTap: () {
              app.pets.select(p.id);
              Navigator.pop(ctx);
            },
          ),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final style = PPText.display(30, height: 34, spacing: -.8, color: c.ink);
    if (!canSwitch) return Text("What's going on\nwith $name?", style: style);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text("What's going on with", style: style),
      PPTap(
        onTap: () => _pick(context),
        semanticLabel: 'Choose pet, now $name',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text('$name?', style: style.copyWith(decoration: TextDecoration.underline, decorationColor: c.line, decorationThickness: 2), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 6),
          PPIcon(PPIcons.down, size: 24, color: c.ink),
        ]),
      ),
    ]);
  }
}
