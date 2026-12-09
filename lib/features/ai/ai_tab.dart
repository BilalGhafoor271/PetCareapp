import 'package:material_ui/material_ui.dart';

import '../../core/avatar/pet_avatar.dart';
import '../../core/avatar/sample_photos.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'ai_store.dart';
import 'widgets/ai_widgets.dart';

/// Petlee AI tab (design 45): symptom check, body map, food check, first aid, emergency,
/// recent checks and an "ask anything" bar above the tab bar. Everything runs on the phone.
class AiTab extends StatelessWidget {
  const AiTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final name = pet?.name ?? 'your pet';
    final checks = pet == null ? <AiCheck>[] : app.ai.history(pet.id);
    void go(String r) => Navigator.pushNamed(context, r);

    return PPTabPage(
      title: 'Petlee AI',
      gap: 0,
      titleWidget: Row(children: [
        const PetleeMark(size: 30),
        const SizedBox(width: 8),
        Flexible(child: Text('Petlee AI', style: PPText.h3.copyWith(fontSize: 21, color: c.ink), maxLines: 1)),
      ]),
      actions: [PPIconButton(PPIcons.history, label: 'Past checks', onTap: () => go(Routes.aiHistory))],
      bottom: _AskBar(name: name),
      children: [
        const SizedBox(height: 8),
        _Heading(name: name, canSwitch: app.pets.pets.length > 1),
        const SizedBox(height: 20),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              flex: 115,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 220),
                child: PPCard(
                  color: PPColors.yolk,
                  radius: 26,
                  padding: const EdgeInsets.all(18),
                  onTap: () => go(Routes.symptomCheck),
                  semanticLabel: 'Symptom check. Describe what you see. Get how urgent it is.',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const PPIcon(PPIcons.pulse, size: 24, color: PPColors.onYolk),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Symptom check', style: PPText.h3.copyWith(color: PPColors.onYolk)),
                      const SizedBox(height: 4),
                      Text('Describe what you see. Get how urgent it is.', style: PPText.sm.copyWith(color: const Color(0xFF4A4036))),
                      const SizedBox(height: 12),
                      Row(children: [
                        Text('Start', style: PPText.text(14, weight: 700, color: PPColors.onYolk)),
                        const SizedBox(width: 6),
                        const PPIcon(PPIcons.arrow, size: 16, color: PPColors.onYolk),
                      ]),
                    ]),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 100,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Tool(icon: PPIcons.target, color: c.clay, title: 'Body map', sub: 'Tap where it hurts', onTap: () => go(Routes.bodyMap)),
                const SizedBox(height: 10),
                _Tool(icon: PPIcons.bowl, color: c.sage, title: 'Food check', sub: 'Can $name eat this?', onTap: () => go(Routes.food)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        _RowCard(icon: PPIcons.aid, iconColor: c.sky, title: 'First aid', sub: 'Step-by-step guides · offline', onTap: () => go(Routes.firstAid)),
        const SizedBox(height: 10),
        _RowCard(icon: PPIcons.siren, iconColor: c.sos, titleColor: c.sos, color: c.sosT, title: 'Emergency', sub: 'Helplines and first aid, right now', onTap: () => go(Routes.sos)),
        if (checks.isNotEmpty) ...[
          AiSect('Recent checks', action: 'See all', onAction: () => go(Routes.aiHistory)),
          PPGroup(inset: 14, children: [
            for (final x in checks.take(3)) checkRow(context, x, onTap: () => openCheck(context, x, foodRoute: Routes.food, triageRoute: Routes.triage)),
          ]),
        ],
      ],
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.color, required this.title, required this.sub, required this.onTap});
  final String icon, title, sub;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      onTap: onTap,
      semanticLabel: '$title. $sub',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PPIcon(icon, size: 24, color: color),
        const SizedBox(height: 12),
        Text(title, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        Text(sub, style: PPText.xs.copyWith(color: c.ink3), maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.icon, required this.iconColor, required this.title, required this.sub, required this.onTap, this.color, this.titleColor});
  final String icon, title, sub;
  final Color iconColor;
  final Color? color, titleColor;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      color: color,
      onTap: onTap,
      semanticLabel: '$title. $sub',
      child: Row(children: [
        SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(icon, size: 24, color: iconColor))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PPText.h4.copyWith(color: titleColor ?? c.ink)),
            const SizedBox(height: 4),
            Text(sub, style: PPText.xs.copyWith(color: color == null ? c.ink3 : c.ink2)),
          ]),
        ),
        const SizedBox(width: 12),
        PPIcon(PPIcons.chev, size: 18, color: c.ink),
      ]),
    );
  }
}

/// "Ask anything about Milo" bar above the floating tab bar: typing here opens the chat.
class _AskBar extends StatefulWidget {
  const _AskBar({required this.name});
  final String name;
  @override
  State<_AskBar> createState() => _AskBarState();
}

class _AskBarState extends State<_AskBar> {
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
    // sits 92 pt above the bottom, like the design (tab bar 66 + margins)
    final bottom = 92 + MediaQuery.paddingOf(context).bottom * .6;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 28, 16, bottom),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.ground.withValues(alpha: 0), c.ground], stops: const [0, .45])),
      child: Container(
        height: 54,
        padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line), boxShadow: c.shadow),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _ctl,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              cursorColor: c.ink,
              style: PPText.text(15.5, color: c.ink),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Ask anything about ${widget.name}',
                hintStyle: PPText.text(15.5, color: c.ink3),
              ),
            ),
          ),
          PPIconButton(PPIcons.up, label: 'Ask', background: c.btn, color: c.btnFg, border: false, onTap: _send),
        ]),
      ),
    );
  }
}

/// "What's going on with Milo?" with the name underlined in yolk. With more than one pet,
/// tap the name to choose which pet you mean.
class _Heading extends StatelessWidget {
  const _Heading({required this.name, required this.canSwitch});
  final String name;
  final bool canSwitch;

  void _pick(BuildContext context) {
    final app = context.appRead;
    showPPSheet(context, title: 'Which pet?', builder: (ctx) {
      final c = ctx.pp;
      return PPGroup(children: [
        for (final p in app.pets.pets)
          PPListRow(
            leading: PetAvatar(spec: p.avatar, photo: p.photoPath, size: 40, background: petTint(p.species, name: p.name, chosen: p.photoBg), animate: false, label: p.name),
            title: p.name,
            subtitle: '${p.breed.isEmpty ? p.speciesLabel : p.breed} · ${p.ageLabel}',
            trailing: p.id == app.pets.active?.id ? PPIcon(PPIcons.check, color: c.moss) : null,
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
    final style = PPText.d2.copyWith(color: c.ink);
    final nameW = Stack(clipBehavior: Clip.none, children: [
      Text(name, style: style),
      Positioned(left: 0, right: 0, bottom: -3, child: Container(height: 3, color: PPColors.yolk)),
    ]);
    final text = Text.rich(
      TextSpan(style: style, children: [
        const TextSpan(text: "What's going on\nwith "),
        WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: nameW),
        const TextSpan(text: '?'),
        if (canSwitch) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(left: 6), child: PPIcon(PPIcons.down, size: 22, color: c.ink3))),
      ]),
    );
    if (!canSwitch) return Semantics(header: true, child: text);
    return PPTap(onTap: () => _pick(context), semanticLabel: "What's going on with $name? Choose pet", haptic: true, child: Align(alignment: Alignment.centerLeft, child: text));
  }
}
