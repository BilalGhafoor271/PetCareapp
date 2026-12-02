import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../../../data/pets_store.dart';
import '../ai_brain.dart';

/// Helpers shared by the AI screens.
AiPetInfo petInfo(Pet p) => AiPetInfo(name: p.name, species: p.species, ageYears: p.ageYears, weightKg: p.weightKg, allergies: p.allergies, male: p.sex != 'f', breed: p.breed);

AiRegion regionOf(AppServices app) {
  final r = app.region;
  return AiRegion(code: r.code, factor: r.factor, step: r.step);
}

/// "Treat at home", "Book a visit", "Urgent", "Emergency" (content URGENCY labels).
String urgencyLabel(String u) => ((AppContent.instance.raw['URGENCY'] as Map?)?[u] as Map?)?['label'] as String? ?? u;
String urgencyAction(String u) => ((AppContent.instance.raw['URGENCY'] as Map?)?[u] as Map?)?['action'] as String? ?? '';

/// (background, foreground, strong) colours per urgency level.
(Color, Color, Color) urgencyColors(BuildContext context, String u) {
  final c = context.pp;
  return switch (u) {
    'emergency' => (c.redSoft, c.redText, c.red),
    'today' => (c.amberSoft, c.amberText, c.amberText),
    'soon' => (c.amberSoft, c.amberText, const Color(0xFFB7791F)),
    _ => (c.leafSoft, c.leaf, c.leaf),
  };
}

PPBadge urgencyBadge(BuildContext context, String u) {
  final (bg, fg, _) = urgencyColors(context, u);
  return PPBadge(urgencyLabel(u), background: bg, color: fg);
}

/// Small coloured dot for history rows.
class UrgencyDot extends StatelessWidget {
  const UrgencyDot(this.urgency, {super.key});
  final String urgency;
  @override
  Widget build(BuildContext context) {
    final (_, _, strong) = urgencyColors(context, urgency);
    return Container(width: 10, height: 10, decoration: BoxDecoration(color: strong, shape: BoxShape.circle));
  }
}

/// The sky AI orb from the design (40 px with a spark).
class AiOrb extends StatelessWidget {
  const AiOrb({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(children: [
          Container(decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(center: Alignment(-.35, -.35), radius: .9, colors: [Color(0xFF5B9BE6), Color(0xFF2C6FBF), Color(0xFF1F4F8A)], stops: [0, .55, 1]))),
          Center(child: PPIcon(PPIcons.spark, size: size * .55, color: Colors.white)),
        ]),
      ),
    );
  }
}

/// "AI · offline on your phone" caption, always shown next to AI output.
class AiLabel extends StatelessWidget {
  const AiLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      PPIcon(PPIcons.spark, size: 13, color: c.skyText),
      const SizedBox(width: 5),
      Flexible(child: Text(text, style: PPText.text(12, weight: 800, color: c.skyText))),
    ]);
  }
}

/// Sky outline pill for AI suggestions ("Try asking").
class SkyChip extends StatelessWidget {
  const SkyChip(this.label, {super.key, required this.onTap, this.height = 40});
  final String label;
  final VoidCallback onTap;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      minSize: 40,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.isDark ? c.skySoft : const Color(0xFFCFE0F3), width: 1.5)),
        child: Text(label, style: PPText.text(14, weight: 700, color: c.skyText)),
      ),
    );
  }
}

/// Four-step urgency meter: Home · Soon · Today · Emergency.
class UrgencyMeter extends StatelessWidget {
  const UrgencyMeter(this.urgency, {super.key});
  final String urgency;
  static const _order = ['monitor', 'soon', 'today', 'emergency'];
  static const _labels = ['Home', 'Soon', 'Today', 'Emergency'];
  @override
  Widget build(BuildContext context) {
    final i = _order.indexOf(urgency).clamp(0, 3);
    final (_, fg, strong) = urgencyColors(context, urgency);
    return Semantics(
      label: 'Urgency ${i + 1} of 4',
      child: ExcludeSemantics(
        child: Column(children: [
          Row(children: [
            for (var k = 0; k < 4; k++) ...[
              if (k > 0) const SizedBox(width: 4),
              Expanded(child: Container(height: 8, decoration: BoxDecoration(color: k <= i ? strong : strong.withValues(alpha: .18), borderRadius: BorderRadius.circular(4)))),
            ],
          ]),
          const SizedBox(height: 6),
          Row(children: [for (var k = 0; k < 4; k++) Expanded(child: Text(_labels[k], style: PPText.text(11, weight: k == i ? 800 : 700, color: fg)))]),
        ]),
      ),
    );
  }
}

/// Numbered step (leaf square number, or a big display number for guides).
class NumberedStep extends StatelessWidget {
  const NumberedStep(this.index, this.text, {super.key, this.big = false, this.trailing});
  final int index;
  final String text;
  final bool big;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final size = big ? 44.0 : 24.0;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.leafSoft, borderRadius: BorderRadius.circular(big ? 14 : 8)),
        child: Text('$index', style: big ? PPText.number(24, color: c.leaf) : PPText.text(13, weight: 800, color: c.leaf)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(top: big ? 8 : 1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: big ? PPText.body.copyWith(color: c.ink, fontSize: 17, height: 24 / 17) : PPText.text(15, height: 21, color: c.ink)),
            ?trailing,
          ]),
        ),
      ),
    ]);
  }
}

/// Simple bullet list.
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
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 8, right: 10), child: Container(width: 6, height: 6, decoration: BoxDecoration(color: dot ?? c.muted, shape: BoxShape.circle))),
            Expanded(child: Text(t, style: PPText.text(15, height: 21, color: color ?? c.ink))),
          ]),
        ),
    ]);
  }
}

/// Card with a title and a list that shows [initial] items, then "Show all".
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
    final c = context.pp;
    final more = widget.items.length > widget.initial;
    final shown = _open || !more ? widget.items : widget.items.take(widget.initial).toList();
    return PPCard(
      color: widget.color,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (widget.icon != null) ...[PPIcon(widget.icon!, size: 18, color: widget.iconColor ?? c.ink), const SizedBox(width: 8)],
          Expanded(child: Text(widget.title, style: PPText.headline.copyWith(color: widget.textColor ?? c.ink, fontSize: 16))),
        ]),
        const SizedBox(height: 4),
        if (widget.numbered)
          for (var i = 0; i < shown.length; i++) Padding(padding: const EdgeInsets.only(top: 10), child: NumberedStep(i + 1, shown[i]))
        else
          BulletList(shown, color: widget.textColor),
        if (more)
          Align(
            alignment: Alignment.centerLeft,
            child: PPTap(
              onTap: () => setState(() => _open = !_open),
              semanticLabel: _open ? 'Show less' : 'Show all',
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_open ? 'Show less' : 'Show all ${widget.items.length}', style: PPText.label.copyWith(color: widget.textColor ?? c.ink)),
                  const SizedBox(width: 4),
                  AnimatedRotation(turns: _open ? .5 : 0, duration: PPMotion.select, child: PPIcon(PPIcons.down, size: 14, color: widget.textColor ?? c.ink)),
                ]),
              ),
            ),
          ),
        if (widget.footer != null) ...[const SizedBox(height: 10), widget.footer!],
      ]),
    );
  }
}

/// Medicine-name chips (generic OTC names, no doses).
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
        Row(children: [
          PPIconBox(PPIcons.pill, background: c.tanSoft, color: c.tanText, size: 32, iconSize: 16, radius: 10),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: PPText.headline.copyWith(color: c.ink, fontSize: 16))),
        ]),
        const SizedBox(height: 6),
        for (final n in names)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2, right: 8), child: PPIcon(PPIcons.check, size: 14, color: c.leaf)),
              Expanded(child: Text(n, style: PPText.text(15, weight: 600, height: 21, color: c.ink))),
            ]),
          ),
        if (note != null && note!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note!, style: PPText.caption.copyWith(color: c.muted))),
      ]),
    );
  }
}

/// Footer line: "AI guidance, not a diagnosis."
class AiDisclaimer extends StatelessWidget {
  const AiDisclaimer({super.key, this.text = 'AI guidance from your phone, not a diagnosis.'});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, textAlign: TextAlign.center, style: PPText.text(12, color: context.pp.ink2));
}
