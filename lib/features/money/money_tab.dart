import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'widgets/money_widgets.dart';
import '../../core/icons/line_icons.dart';

/// Money tab (unslop mock): title with a + button, pet switch, the dark "spent so far" card with a
/// stacked bar and legend, a grid of "Add spending" category tiles, the yolk "Confused by a pet bill?"
/// card with a torn-receipt wave on its bottom edge, recent spending and emergency savings.
class MoneyTab extends StatefulWidget {
  const MoneyTab({super.key});
  @override
  State<MoneyTab> createState() => _MoneyTabState();
}

/// Money on this tab: one format with cents, Figtree 600, tabular figures.
TextStyle _amount(double size, Color color) => PPText.text(size, weight: 600, color: color).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

class _MoneyTabState extends State<MoneyTab> {
  String? _petId; // null = all pets
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    String money(num v) => Fmt.money(v, cur);

    final pets = app.pets.pets;
    if (_petId != null && app.pets.byId(_petId) == null) _petId = null;
    final petId = _petId;

    final recent = m.expensesFor(petId: petId);
    void push(String route, [Object? args]) => Navigator.pushNamed(context, route, arguments: args);

    var i = 0;
    return PPTabPage(
      title: 'Money',
      gap: 0,
      titleWidget: SizedBox(
        height: 48,
        child: Align(alignment: Alignment.centerLeft, child: Text('Money', style: PPText.display(32, weight: 600, spacing: -0.64, height: 35.2, color: c.ink))),
      ),
      actions: [PPIconButton(PPLineIcons.plus, label: 'Add expense', square: true, onTap: () => push(Routes.expense))],
      children: [
        const SizedBox(height: 12),
        if (pets.length > 1) ...[
          _PetSwitch<String?>(
            options: [(null, 'All pets'), for (final p in pets) (p.id, p.name)],
            value: petId,
            onChanged: (v) => setState(() => _petId = v),
          ),
          const SizedBox(height: 20),
        ],

        // ------------------------------------------------ spent so far (dark card)
        PPEnter(index: i++, child: _SpendCard(petId: petId, onBudget: () => push(Routes.budget))),

        // ------------------------------------------------ add spending: grid of category tiles
        const _SectionTitle('Add spending'),
        PPEnter(index: i++, child: _CategoryChips(onPick: (k) => push(Routes.expense, 'new:$k'))),

        // ------------------------------------------------ explain a bill (yolk card, wavy bottom)
        const SizedBox(height: 12),
        PPEnter(index: i++, child: _BillCard(onTap: () => push(Routes.bill))),

        // ------------------------------------------------ recent
        _SectionTitle('Recent', action: recent.length > 3 ? (_showAll ? 'Show less' : 'See all') : null, onAction: () => setState(() => _showAll = !_showAll)),
        PPEnter(
          index: i++,
          child: recent.isEmpty
              ? PPCard(radius: 20, child: PPEmpty('Nothing yet. Tap a category above to add one'))
              : Container(
                  decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.line)),
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (var k = 0; k < recent.length && (_showAll || k < 3); k++)
                      _RecentRow(
                        cat: recent[k].category,
                        title: recent[k].label,
                        subtitle: [
                          expCatLabel(recent[k].category),
                          if (petId == null && pets.length > 1) app.pets.byId(recent[k].petId)?.name ?? '',
                          moneyDate(recent[k].date),
                        ].where((s) => s.isNotEmpty).join(' · '),
                        amount: money(recent[k].amount),
                        divider: k > 0,
                        onTap: () => push(Routes.expense, recent[k].id),
                      ),
                  ]),
                ),
        ),

        // ------------------------------------------------ emergency savings
        const SizedBox(height: 12),
        PPEnter(index: i++, child: _FundCard(onOpen: () => push(Routes.fund))),
      ],
    );
  }
}

/// Section title (mock `.sec`): Bricolage 600 · 20, optional quiet action on the right.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 0, 8),
      child: Row(children: [
        Expanded(child: Text(title, style: PPText.display(20, weight: 600, spacing: -0.2, color: c.ink))),
        if (action != null)
          PPTap(
            onTap: onAction,
            semanticLabel: action,
            child: Align(widthFactor: 1, alignment: Alignment.centerRight, child: Text(action!, style: PPText.text(14, color: c.ink2))),
          ),
      ]),
    );
  }
}

/// All pets / Milo / Miso switch (mock `.seg`): radius 14 outside, 10 inside, not a pill.
class _PetSwitch<T> extends StatelessWidget {
  const _PetSwitch({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final i = options.indexWhere((o) => o.$1 == value).clamp(0, options.length - 1);
    final reduced = PPMotion.reduced(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(14)),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / options.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: reduced ? Duration.zero : PPMotion.slide,
            curve: PPMotion.slideCurve,
            left: i * w,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(
                color: c.isDark ? c.surface3 : c.surface,
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
              ),
            ),
          ),
          Row(children: [
            for (var k = 0; k < options.length; k++)
              Expanded(
                child: Semantics(
                  selected: k == i,
                  button: true,
                  label: options[k].$2,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(options[k].$1);
                    },
                    child: Center(
                      child: ExcludeSemantics(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: PPText.text(15, weight: k == i ? 600 : 500, color: k == i ? c.ink : c.ink2),
                          child: Text(options[k].$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Neutral steps for the stacked bar; only the biggest category gets yolk.
const _barSteps = [Color(0xFFC9BBA4), Color(0xFF9C8F7B), Color(0xFF6E6556), Color(0xFF585045), Color(0xFF453F37)];

/// "Spent in December so far", the big total, a stacked bar with a legend and what is left.
class _SpendCard extends StatelessWidget {
  const _SpendCard({required this.petId, required this.onBudget});
  final String? petId;
  final VoidCallback onBudget;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    String money(num v) => Fmt.money(v, cur);
    final now = DateTime.now();
    final spent = m.spentThisMonth(petId: petId);
    final budget = m.monthlyBudget;
    final last = m.lastMonths(2, petId: petId).first;
    final byCat = m.byCategoryThisMonth(petId: petId);
    // biggest first, like the mock's legend
    final cats = [for (final k in orderedCats()) if ((byCat[k] ?? 0) > 0) (k, byCat[k]!)]..sort((a, b) => b.$2.compareTo(a.$2));
    Color colorAt(int k) => k == 0 ? PPColors.yolk : _barSteps[math.min(k - 1, _barSteps.length - 1)];
    // the bar is the budget (or the total when there is no budget or it is over)
    final scale = (budget != null && budget >= spent && budget > 0) ? budget : (spent > 0 ? spent : 1);

    // light: ink card; dark: raised surface with a hairline
    final bg = c.isDark ? c.soft : c.btn;
    final fg = c.isDark ? c.ink : c.btnFg;
    final dim = fg.withValues(alpha: .7);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: c.isDark ? Border.all(color: c.line2) : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Spent in ${_fullMonth(now.month)} so far', style: PPText.text(14, weight: 400, color: dim), maxLines: 1, overflow: TextOverflow.ellipsis)),
          PPTap(
            onTap: onBudget,
            semanticLabel: budget == null ? 'Set a budget' : 'Change budget',
            minSize: 32,
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              alignment: Alignment.centerRight,
              child: Text(budget == null ? 'Set a budget' : 'Budget ${money(budget)}',
                  style: _amount(14, fg).copyWith(fontWeight: FontWeight.w500, fontVariations: const [FontVariation('wght', 500)], decoration: TextDecoration.underline, decorationColor: fg)),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(spent), maxLines: 1, style: _amount(48, fg).copyWith(height: 1.15, letterSpacing: -0.96))),
        const SizedBox(height: 14),
        Semantics(
          label: cats.map((e) => '${expCatLabel(e.$1)} ${money(e.$2)}').join(', '),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 8,
              color: fg.withValues(alpha: .12),
              child: Row(children: [
                for (var k = 0; k < cats.length; k++) ...[
                  if (k > 0) const SizedBox(width: 2),
                  Flexible(flex: (cats[k].$2 / scale * 1000).round().clamp(1, 1000), child: Container(color: colorAt(k))),
                ],
                if (spent < scale) ...[
                  if (cats.isNotEmpty) const SizedBox(width: 2),
                  Flexible(flex: ((scale - spent) / scale * 1000).round().clamp(1, 1000), child: const SizedBox.shrink()),
                ],
              ]),
            ),
          ),
        ),
        if (cats.isNotEmpty) ...[
          const SizedBox(height: 10),
          ExcludeSemantics(
            child: Wrap(spacing: 12, runSpacing: 4, children: [
              for (var k = 0; k < cats.length; k++)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: colorAt(k), borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 6),
                  Text('${expCatLabel(cats[k].$1)} ${money(cats[k].$2)}', style: PPText.text(12.5, weight: 400, color: dim).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: budget == null
                ? Text('No budget set', style: PPText.text(14, color: dim))
                : Text(
                    spent <= budget ? '${money(budget - spent)} left this month' : '${money(spent - budget)} over budget',
                    style: _amount(14, spent <= budget ? PPColors.yolk : const Color(0xFFF08A6C)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          const SizedBox(width: 8),
          Text('${_fullMonth(last.$1.month)} ${money(last.$2)}', style: _amount(14, dim).copyWith(fontWeight: FontWeight.w400, fontVariations: const [FontVariation('wght', 400)])),
        ]),
      ]),
    );
  }
}

String _fullMonth(int m) => const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m - 1];

/// "Add spending": a 3-column grid of category tiles (icon in a soft square over the label),
/// so every category is visible at once with no side-scrolling.
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.onPick});
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final cats = orderedCats();
    const cols = 3, gap = 8.0;
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final k in cats)
          PPTap(
            onTap: () => onPick(k),
            semanticLabel: 'Add ${expCatLabel(k)}',
            child: Container(
              width: w,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line2)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(9)),
                  child: PPIcon(catIcon(k), size: 16, color: c.ink2),
                ),
                const SizedBox(height: 6),
                Text(expCatLabel(k), maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(12.5, weight: 500, color: c.ink)),
              ]),
            ),
          ),
      ]);
    });
  }
}

/// The big yolk "Confused by a pet bill?" card (kept from before), with a soft wave along the bottom
/// edge like a torn receipt, echoing the little drawn receipt.
class _BillCard extends StatelessWidget {
  const _BillCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PPTap(
        onTap: onTap,
        semanticLabel: 'Explain a bill',
        child: ClipPath(
          clipper: const _WaveBottomClipper(radius: 24, depth: _WaveBottomClipper.kDepth, wavelength: 24),
          child: Container(
            width: double.infinity,
            color: PPColors.yolk,
            // extra room at the bottom so the wave never cuts into the content
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18 + _WaveBottomClipper.kDepth),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Confused by a pet bill?', style: PPText.h3.copyWith(color: PPColors.onYolk)),
                  const SizedBox(height: 6),
                  Text("Snap it and we'll explain every line in plain words, and what to ask about.", style: PPText.sm.copyWith(color: const Color(0xFF4A4036))),
                  const SizedBox(height: 12),
                  Row(children: [
                    Text('Explain a bill', style: PPText.text(14, weight: 700, color: PPColors.onYolk)),
                    const SizedBox(width: 6),
                    const PPIcon(PPLineIcons.arrow, size: 18, color: PPColors.onYolk),
                  ]),
                ]),
              ),
              const SizedBox(width: 12),
              const SizedBox(width: 74, height: 92, child: CustomPaint(painter: _MiniReceiptPainter())),
            ]),
          ),
        ),
      );
}

/// Rounded top corners, straight sides, and a gentle repeating wave along the bottom edge
/// (crests at the sides, [depth] px peak to trough, about [wavelength] px apart, fitted to a whole number of waves).
class _WaveBottomClipper extends CustomClipper<Path> {
  const _WaveBottomClipper({required this.radius, required this.depth, required this.wavelength});
  static const double kDepth = 7;
  final double radius, depth, wavelength;

  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    final top = h - depth; // crest line
    final r = math.min(radius, top / 2);
    final n = math.max(1, (w / wavelength).round());
    final wl = w / n;
    final p = Path()
      ..moveTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, top);
    // right to left: each wave dips from a crest at `top` down to the trough at `h` and back
    for (var x = w; x >= 0; x -= 1) {
      p.lineTo(x, top + depth * (1 - math.cos(2 * math.pi * x / wl)) / 2);
    }
    p
      ..lineTo(0, top)
      ..close();
    return p;
  }

  @override
  bool shouldReclip(_WaveBottomClipper old) => old.radius != radius || old.depth != depth || old.wavelength != wavelength;
}

/// One row of the Recent list (mock `.list .li`): quiet icon, title, small subtitle, amount with cents.
class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.cat, required this.title, required this.subtitle, required this.amount, required this.divider, required this.onTap});
  final String cat, title, subtitle, amount;
  final bool divider;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: title,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(border: divider ? Border(top: BorderSide(color: c.line)) : null),
        child: Row(children: [
          SizedBox(width: 20, child: PPIcon(catIcon(cat), size: 20, color: c.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: PPText.text(15.5, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (subtitle.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle, style: PPText.text(13, weight: 400, color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(amount, style: _amount(15, c.ink)),
        ]),
      ),
    );
  }
}

/// Emergency savings (mock): jar icon, title, thin green progress bar, "$640 of $1,500 goal" in whole dollars.
class _FundCard extends StatelessWidget {
  const _FundCard({required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    final goal = m.fundGoal;
    final saved = Fmt.money(m.fundBalance, cur, whole: true);
    return PPCard(
      onTap: onOpen,
      radius: 20,
      padding: const EdgeInsets.all(20),
      semanticLabel: 'Emergency savings',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PPIcon(PPLineIcons.jar, size: 20, color: c.muted),
          const SizedBox(width: 12),
          Expanded(child: Text('Emergency savings', style: PPText.text(15.5, weight: 600, color: c.ink))),
          PPIcon(PPLineIcons.chev, size: 16, color: c.muted),
        ]),
        const SizedBox(height: 10),
        PPProgressBar(value: m.fundProgress, color: c.moss, background: c.soft, height: 6),
        const SizedBox(height: 8),
        Text(
          goal == null ? '$saved put aside, no goal yet' : '$saved of ${Fmt.money(goal, cur, whole: true)} goal',
          style: PPText.text(13.5, weight: 400, color: c.muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ]),
    );
  }
}

/// The little receipt drawn on the yolk card (always on yolk, so fixed colours).
class _MiniReceiptPainter extends CustomPainter {
  const _MiniReceiptPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 74, size.height / 92);
    const ink = Color(0xFF1F1B16);
    final paper = Path()
      ..moveTo(6, 4)
      ..lineTo(68, 4)
      ..lineTo(68, 88);
    const teeth = [60.3, 52.5, 44.8, 37.0, 29.3, 21.5, 13.8, 6.0];
    var up = true;
    for (final x in teeth) {
      paper.lineTo(x, up ? 83 : 88);
      up = !up;
    }
    paper
      ..lineTo(6, 83)
      ..close();
    canvas.drawPath(paper, Paint()..color = const Color(0xFFFBF8F3));
    canvas.drawPath(
        paper,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = ink.withValues(alpha: .25);
    for (final (y, w) in [(20.0, 30.0), (32.0, 42.0), (44.0, 26.0), (56.0, 36.0)]) {
      canvas.drawLine(Offset(16, y), Offset(16 + w, y), line);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(12, 38, 50, 12), const Radius.circular(4)), Paint()..color = ink.withValues(alpha: .9));
    canvas.drawLine(const Offset(18, 44), const Offset(42, 44), line..color = PPColors.yolk);
    final total = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5
      ..color = ink;
    canvas.drawLine(const Offset(16, 70), const Offset(36, 70), total);
    canvas.drawLine(const Offset(46, 70), const Offset(58, 70), total);
  }

  @override
  bool shouldRepaint(_MiniReceiptPainter old) => false;
}
