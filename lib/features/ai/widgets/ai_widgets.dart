import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../../data/pets_store.dart';
import '../ai_brain.dart';
import '../ai_store.dart';

/// Helpers shared by the AI screens.
AiPetInfo petInfo(Pet p) => AiPetInfo(name: p.name, species: p.species, ageYears: p.ageYears, weightKg: p.weightKg, allergies: p.allergies, male: p.sex != 'f', breed: p.breed);

AiRegion regionOf(AppServices app) {
  final r = app.region;
  return AiRegion(code: r.code, factor: r.factor, step: r.step);
}

/// "Treat at home", "Watch closely", "Urgent", "Emergency" (content URGENCY labels).
String urgencyLabel(String u) => ((AppContent.instance.raw['URGENCY'] as Map?)?[u] as Map?)?['label'] as String? ?? u;
String urgencyAction(String u) => ((AppContent.instance.raw['URGENCY'] as Map?)?[u] as Map?)?['action'] as String? ?? '';

/// Short names on the urgency meter and history tags (design: Home · Soon · Today · Emergency).
const kUrgencySteps = ['monitor', 'soon', 'today', 'emergency'];
const kUrgencyShort = ['Home', 'Soon', 'Today', 'Emergency'];
String urgencyShort(String u) => kUrgencyShort[kUrgencySteps.indexOf(u).clamp(0, 3)];

/// (tint, colour) per urgency level: moss → amber → clay → sos, like the design's meter.
(Color, Color) urgencyColors(BuildContext context, String u) {
  final c = context.pp;
  return switch (u) {
    'emergency' => (c.sosT, c.sos),
    'today' => (c.clayT, c.clay),
    'soon' => (c.amberT, c.amber),
    _ => (c.mossT, c.moss),
  };
}

PPBadge urgencyBadge(BuildContext context, String u, {String? text}) {
  final (bg, fg) = urgencyColors(context, u);
  return PPBadge(text ?? urgencyLabel(u), background: bg, color: fg);
}

/// Tag at the end of a past-check row: "Home"/"Soon"/"Today"/"Emergency", or "Safe"/"Limit"/"Toxic" for food.
PPBadge checkTag(BuildContext context, AiCheck x) {
  final text = x.kind == 'food' ? switch (x.urgency) { 'emergency' => 'Toxic', 'monitor' => 'Safe', _ => 'Limit' } : urgencyShort(x.urgency);
  return urgencyBadge(context, x.urgency, text: text);
}

/// Past-check row (AI tab "Recent checks" and "Past checks").
PPListRow checkRow(BuildContext context, AiCheck x, {VoidCallback? onTap}) =>
    PPListRow(divider: false, title: x.title, subtitle: '${x.kindLabel} · ${Fmt.dayLabel(x.date)}', trailing: checkTag(context, x), onTap: onTap);

/// Opens a saved check: a food question → asks it again in the chat, symptom → its saved result.
void openCheck(BuildContext context, AiCheck c, {required String triageRoute}) {
  if (c.kind == 'food') {
    Navigator.pushNamed(context, Routes.chat, arguments: c.title);
  } else if (context.appRead.ai.savedResult(c.id) != null) {
    Navigator.pushNamed(context, triageRoute, arguments: c.id);
  } else {
    toastPP(context, 'Details for this check were not saved.');
  }
}

/// Four-step urgency meter (design `urgency(lvl)`): Home · Soon · Today · Emergency.
class UrgencyMeter extends StatelessWidget {
  const UrgencyMeter(this.urgency, {super.key});
  final String urgency;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final i = kUrgencySteps.indexOf(urgency).clamp(0, 3);
    final (_, strong) = urgencyColors(context, urgency);
    return Semantics(
      label: 'How urgent: ${kUrgencyShort[i]}, ${i + 1} of 4',
      child: ExcludeSemantics(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var k = 0; k < 4; k++) ...[
            if (k > 0) const SizedBox(width: 4),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(height: 8, decoration: BoxDecoration(color: k <= i ? strong : c.surface2, borderRadius: BorderRadius.circular(4))),
                const SizedBox(height: 6),
                Text(kUrgencyShort[k], style: PPText.xs.copyWith(fontWeight: k == i ? FontWeight.w700 : FontWeight.w500, color: k == i ? c.ink : c.ink3), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Numbered step (design `.ol li`): 24 pt rounded number on surface2, text in ink2.
class NumberedStep extends StatelessWidget {
  const NumberedStep(this.index, this.text, {super.key, this.trailing});
  final int index;
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(8)),
          child: Text('$index', style: PPText.text(12, weight: 700, color: c.ink)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text, style: PPText.text(14, height: 21, color: c.ink2)),
              ?trailing,
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Bullet list (design `.ul`): 14 px ink2 text, small ink3 dots.
class BulletList extends StatelessWidget {
  const BulletList(this.items, {super.key, this.color, this.dot});
  final List<String> items;
  final Color? color;
  final Color? dot;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final t in items)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 8, left: 2, right: 9), child: Container(width: 5, height: 5, decoration: BoxDecoration(color: dot ?? c.ink3, shape: BoxShape.circle))),
            Expanded(child: Text(t, style: PPText.text(14, height: 21, color: color ?? c.ink2))),
          ]),
        ),
    ]);
  }
}

/// Card title row: 18 pt icon + h4 (design `.row.g8.h4`).
class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.icon, this.color});
  final String text;
  final String? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final fg = color ?? context.pp.ink;
    return Row(children: [
      if (icon != null) ...[PPIcon(icon!, size: 18, color: fg), const SizedBox(width: 8)],
      Expanded(child: Text(text, style: PPText.h4.copyWith(color: fg))),
    ]);
  }
}

/// Underlined text link (design `.link`).
class UnderLink extends StatelessWidget {
  const UnderLink(this.text, {super.key, required this.onTap, this.size = 12});
  final String text;
  final VoidCallback onTap;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: text,
      minSize: 32,
      child: Align(
        widthFactor: 1,
        heightFactor: 1,
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.only(bottom: 1),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line2))),
          child: Text(text, style: PPText.text(size, weight: 600, color: c.ink)),
        ),
      ),
    );
  }
}

/// Card with a title and a list that shows [initial] items, then "Show all N".
class CollapsibleList extends StatefulWidget {
  const CollapsibleList({super.key, required this.title, required this.items, this.initial = 3, this.icon, this.iconColor, this.color, this.textColor, this.numbered = false, this.footer});
  final String title;
  final List<String> items;
  final int initial;
  final String? icon;
  final Color? iconColor;
  final Color? color;
  final Color? textColor;
  final bool numbered;
  final Widget? footer;

  @override
  State<CollapsibleList> createState() => _CollapsibleListState();
}

class _CollapsibleListState extends State<CollapsibleList> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final more = widget.items.length > widget.initial;
    final shown = _open || !more ? widget.items : widget.items.take(widget.initial).toList();
    return PPCard(
      color: widget.color,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(widget.title, icon: widget.icon, color: widget.iconColor ?? widget.textColor),
        const SizedBox(height: 4),
        if (widget.numbered)
          for (var i = 0; i < shown.length; i++) NumberedStep(i + 1, shown[i])
        else
          BulletList(shown, color: widget.textColor),
        if (more)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: UnderLink(_open ? 'Show less' : 'Show all ${widget.items.length}', onTap: () => setState(() => _open = !_open)),
          ),
        if (widget.footer != null) ...[const SizedBox(height: 10), widget.footer!],
      ]),
    );
  }
}

/// Medicine names you can buy without a prescription (generic names, no doses).
class MedicineList extends StatelessWidget {
  const MedicineList({super.key, required this.title, required this.names, this.note});
  final String title;
  final List<String> names;
  final String? note;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(title, icon: PPIcons.pill),
        const SizedBox(height: 4),
        for (final n in names)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 3, right: 8), child: PPIcon(PPIcons.check, size: 14, color: c.moss)),
              Expanded(child: Text(n, style: PPText.text(14, weight: 600, height: 21, color: c.ink))),
            ]),
          ),
        if (note != null && note!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note!, style: PPText.xs.copyWith(color: c.ink3))),
      ]),
    );
  }
}

/// Small grey centred line ("General guidance, not a diagnosis.").
class AiDisclaimer extends StatelessWidget {
  const AiDisclaimer({super.key, this.text = 'General guidance, not a diagnosis.'});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, textAlign: TextAlign.center, style: PPText.xs.copyWith(color: context.pp.ink3));
}

/// Section title with the design's `.sect` margins (26 above, 12 below).
class AiSect extends StatelessWidget {
  const AiSect(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 12),
        child: PPSectionHeader(title, action: action, onAction: onAction, padding: const EdgeInsets.symmetric(horizontal: 2)),
      );
}

/// Eyebrow above a group ("EMERGENCY", "NEVER"...), margins 22/10 like the design.
class AiEyebrow extends StatelessWidget {
  const AiEyebrow(this.text, {super.key, this.color, this.top = 22});
  final String text;
  final Color? color;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(2, top, 2, 10),
        child: Text(text.toUpperCase(), style: PPText.eyebrow.copyWith(color: color ?? context.pp.ink3)),
      );
}

/// Small chip (design `.chip.sm`): 30 pt pill, optional leading icon.
class SmallChip extends StatelessWidget {
  const SmallChip(this.label, {super.key, required this.onTap, this.icon, this.selected = false, this.color, this.trailingIcon});
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final String? trailingIcon;
  final bool selected;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final fg = selected ? c.btnFg : (color ?? c.ink);
    final chip = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(color: selected ? c.btn : c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: selected ? Colors.transparent : c.line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[PPIcon(icon!, size: 14, color: fg), const SizedBox(width: 6)],
        Flexible(child: Text(label, style: PPText.text(12.5, weight: 600, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (trailingIcon != null) ...[const SizedBox(width: 6), PPIcon(trailingIcon!, size: 14, color: fg)],
      ]),
    );
    return onTap == null ? chip : PPTap(onTap: onTap, semanticLabel: label, minSize: 36, child: chip);
  }
}

/// Same-sentence lists: "a, b or c".
String joinOr(List<String> items) {
  if (items.isEmpty) return '';
  if (items.length == 1) return items.first;
  return '${items.sublist(0, items.length - 1).join(', ')} or ${items.last}';
}

String lowerFirst(String s) => s.isEmpty || (s.length > 1 && s[1].toUpperCase() == s[1] && s[1].toLowerCase() != s[1]) ? s : s[0].toLowerCase() + s.substring(1);
