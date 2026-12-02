import 'package:material_ui/material_ui.dart';

import '../../core/avatar/pet_avatar.dart';
import '../../core/format.dart';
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
    final he = pet?.sex == 'f' ? 'she' : 'he';
    final his = pet?.sex == 'f' ? 'her' : 'his';
    final checks = pet == null ? <AiCheck>[] : app.ai.history(pet.id);
    final noticed = pet == null ? null : app.ai.noticed(pet.id);

    final tools = [
      ('Symptom check', 'Type what you see', PPIcons.pulse, c.redSoft, c.redText, Routes.symptomCheck),
      ('Body map', 'Tap where it hurts', PPIcons.paw, c.tanSoft, c.tanText, Routes.bodyMap),
      ('First aid', 'Step-by-step guides', PPIcons.aid, c.redSoft, c.redText, Routes.firstAid),
      ('Food check', 'Can $name eat this?', PPIcons.food, c.tanSoft, c.tanText, Routes.food),
      ('Photo check', 'Skin, eyes, ears, poop', PPIcons.camera, c.skySoft, c.skyText, Routes.photoScan),
      ('Care plan', 'Routine for $name', PPIcons.plan, c.skySoft, c.skyText, Routes.carePlan),
    ];
    final asks = ['Can $name eat grapes?', 'Why does $he scratch $his ears?', if (pet?.ageLabel.isNotEmpty == true) 'How much exercise at ${pet!.ageLabel}?' else 'How much exercise?'];

    return PPTabPage(
      title: 'PawPilot AI',
      titleWidget: Row(children: [
        const AiOrb(),
        const SizedBox(width: 10),
        Flexible(child: Text('PawPilot AI', style: PPText.display(28, spacing: -.6, color: c.ink), overflow: TextOverflow.ellipsis)),
      ]),
      actions: [PPIconButton(PPIcons.history, label: 'Check history', onTap: () => Navigator.pushNamed(context, Routes.aiHistory))],
      bottom: _Dock(name: name),
      children: [
        if (pet != null)
          PPEnter(
            child: PPCard(
              radius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                PetAvatar(spec: pet.avatar, size: 40, background: '#EEF2E6'),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Answers tailored to ${pet.name}', style: PPText.text(13, weight: 800, color: c.skyText)),
                    Text(
                      [
                        if (pet.breed.isNotEmpty) pet.breed else pet.speciesLabel,
                        if (pet.ageLabel.isNotEmpty) pet.ageLabel,
                        if (pet.weightKg != null) Fmt.weight(pet.weightKg!, app.account.weightUnit),
                        if (pet.allergies.isNotEmpty) '${pet.allergies.toLowerCase()} allergy',
                      ].join(' · '),
                      style: PPText.text(13, color: c.ink2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        PPEnter(index: 1, child: Text("What's going on\nwith $name?", style: PPText.display(30, height: 34, spacing: -.8, color: c.ink))),
        if (noticed != null)
          PPEnter(index: 1, child: PPAiNote(title: 'AI NOTICED', onTap: checks.isEmpty ? null : () => _openCheck(context, checks.first), child: Text(noticed))),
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
        PPEnter(
          index: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Try asking', style: PPText.text(15, weight: 800, color: c.ink2)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final q in asks) SkyChip(q, onTap: () => Navigator.pushNamed(context, Routes.chat, arguments: q))]),
          ]),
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
            PPIconButton(PPIcons.camera, label: 'Photo check', background: c.ground, onTap: () => Navigator.pushNamed(context, Routes.photoScan)),
            const SizedBox(width: 6),
            PPIconButton(PPIcons.send, label: 'Send', background: c.sky, color: Colors.white, onTap: _send),
          ]),
        ),
        const SizedBox(height: 6),
        Text('AI guidance, not a diagnosis. Works offline.', style: PPText.text(12, color: c.ink2)),
      ]),
    );
  }
}
