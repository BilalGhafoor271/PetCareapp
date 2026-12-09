import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'widgets/money_widgets.dart';

/// Money tab (design 23): pet filter, the dark "spent so far" card with a colour bar per category
/// and the budget, "Add spending" tiles, the yolk "Explain a bill" card, recent spending and
/// emergency savings.
class MoneyTab extends StatefulWidget {
  const MoneyTab({super.key});
  @override
  State<MoneyTab> createState() => _MoneyTabState();
}

class _MoneyTabState extends State<MoneyTab> {
  String? _petId; // null = all pets
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    String money(num v, {bool whole = false}) => Fmt.money(v, cur, whole: whole);

    final pets = app.pets.pets;
    if (_petId != null && app.pets.byId(_petId) == null) _petId = null;
    final petId = _petId;

    final recent = m.expensesFor(petId: petId);
    void push(String route, [Object? args]) => Navigator.pushNamed(context, route, arguments: args);

    var i = 0;
    return PPTabPage(
      title: 'Money',
      gap: 0,
      titleWidget: SizedBox(height: 64, child: Align(alignment: Alignment.centerLeft, child: Text('Money', style: PPText.d1.copyWith(color: c.ink)))),
      actions: [PPIconButton(PPIcons.plus, label: 'Add expense', iconSize: 22, background: c.btn, color: c.btnFg, border: false, onTap: () => push(Routes.expense))],
      children: [
        if (pets.length > 1)
          PPSegmented<String?>(
            options: [(null, 'All pets'), for (final p in pets) (p.id, p.name)],
            value: petId,
            onChanged: (v) => setState(() => _petId = v),
          ),
        const SizedBox(height: 12),

        // ------------------------------------------------ spent so far (dark card)
        PPEnter(index: i++, child: _SpendCard(petId: petId, onBudget: () => push(Routes.budget))),

        // ------------------------------------------------ add spending
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 26, 2, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Add spending', style: PPText.h3.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text('Tap what you paid for.', style: PPText.xs.copyWith(color: c.muted)),
          ]),
        ),
        PPEnter(
          index: i++,
          child: LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - 2 * 8) / 3;
            return Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in orderedCats())
                SizedBox(
                  width: w,
                  child: PPCard(
                    radius: 18,
                    padding: const EdgeInsets.all(12),
                    onTap: () => push(Routes.expense, 'new:$k'),
                    semanticLabel: 'Add ${expCatLabel(k)}',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(height: 34, child: Align(alignment: Alignment.centerLeft, child: PPIcon(catIcon(k), size: 22, color: catColor(context, k)))),
                      const SizedBox(height: 14),
                      Text(expCatLabel(k), style: PPText.text(13.5, weight: 700, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
            ]);
          }),
        ),

        // ------------------------------------------------ explain a bill
        const SizedBox(height: 10),
        PPEnter(
          index: i++,
          child: PPCard(
            color: PPColors.yolk,
            radius: 24,
            padding: const EdgeInsets.all(18),
            onTap: () => push(Routes.bill),
            semanticLabel: 'Explain a bill',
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
                    const PPIcon(PPIcons.arrow, size: 18, color: PPColors.onYolk),
                  ]),
                ]),
              ),
              const SizedBox(width: 12),
              const SizedBox(width: 74, height: 92, child: CustomPaint(painter: _MiniReceiptPainter())),
            ]),
          ),
        ),

        // ------------------------------------------------ recent
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 26, 0, 12),
          child: PPSectionHeader('Recent', action: recent.length > 3 ? (_showAll ? 'Show less' : 'See all') : null, onAction: () => setState(() => _showAll = !_showAll)),
        ),
        PPEnter(
          index: i++,
          child: recent.isEmpty
              ? PPCard(child: PPEmpty('Nothing yet. Tap what you paid for above to add it.'))
              : PPGroup(children: [
                  for (var k = 0; k < recent.length && (_showAll || k < 3); k++)
                    PPListRow(
                      leading: CatIcon(recent[k].category),
                      title: recent[k].label,
                      subtitle: [
                        expCatLabel(recent[k].category),
                        if (petId == null && pets.length > 1) app.pets.byId(recent[k].petId)?.name ?? '',
                        moneyDate(recent[k].date),
                      ].where((s) => s.isNotEmpty).join(' · '),
                      trailing: Text(money(recent[k].amount), style: PPText.number(16, color: c.ink)),
                      onTap: () => push(Routes.expense, recent[k].id),
                    ),
                ]),
        ),

        // ------------------------------------------------ emergency savings
        const SizedBox(height: 10),
        PPEnter(index: i++, child: _FundCard(onOpen: () => push(Routes.fund))),
      ],
    );
  }
}

/// "December · spent so far", the big total, a colour bar per category and what is left.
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
    String money(num v, {bool whole = false}) => Fmt.money(v, cur, whole: whole);
    final now = DateTime.now();
    final spent = m.spentThisMonth(petId: petId);
    final budget = m.monthlyBudget;
    final last = m.lastMonths(2, petId: petId).first;
    final byCat = m.byCategoryThisMonth(petId: petId);
    final cats = [for (final k in orderedCats()) if ((byCat[k] ?? 0) > 0) (k, byCat[k]!)];
    // the bar is the budget (or the total when there is no budget or it is over)
    final scale = (budget != null && budget >= spent && budget > 0) ? budget : (spent > 0 ? spent : 1);
    final petName = petId == null ? null : app.pets.byId(petId)?.name;

    // light: ink card; dark: raised surface with a hairline (design `.card.t-ink`)
    final bg = c.isDark ? c.soft : c.btn;
    final fg = c.isDark ? c.ink : c.btnFg;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28), border: c.isDark ? Border.all(color: c.line2) : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('${_fullMonth(now.month)}${petName == null ? '' : ' · $petName'} · spent so far',
                style: PPText.xs.copyWith(color: fg.withValues(alpha: .7)), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          PPTap(
            onTap: onBudget,
            semanticLabel: budget == null ? 'Set a budget' : 'Change budget',
            minSize: 32,
            child: Align(widthFactor: 1, heightFactor: 1, alignment: Alignment.centerRight, child: Text(budget == null ? 'Set a budget' : 'Budget ${money(budget, whole: true)}',
                style: PPText.xs.copyWith(color: fg.withValues(alpha: .9), decoration: TextDecoration.underline, decorationColor: fg.withValues(alpha: .9)))),
          ),
        ]),
        const SizedBox(height: 10),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: BigMoney(money(spent), color: fg, size: 58)),
        const SizedBox(height: 18),
        Semantics(
          label: cats.map((e) => '${expCatLabel(e.$1)} ${money(e.$2)}').join(', '),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Container(
              height: 10,
              color: Colors.white.withValues(alpha: .12),
              child: Row(children: [
                for (var k = 0; k < cats.length; k++) ...[
                  if (k > 0) const SizedBox(width: 2),
                  Flexible(flex: (cats[k].$2 / scale * 1000).round().clamp(1, 1000), child: Container(color: catBarColor(cats[k].$1))),
                ],
                if (spent < scale) ...[
                  if (cats.isNotEmpty) const SizedBox(width: 2),
                  Flexible(flex: ((scale - spent) / scale * 1000).round().clamp(1, 1000), child: const SizedBox.shrink()),
                ],
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: budget == null
                ? Text('No budget set', style: PPText.text(13, color: fg.withValues(alpha: .7)))
                : Text.rich(TextSpan(children: [
                    TextSpan(
                      text: spent <= budget ? '${money(budget - spent)} left' : '${money(spent - budget)} over',
                      style: PPText.text(13, weight: 700, color: spent <= budget ? PPColors.yolk : const Color(0xFFF08A6C)),
                    ),
                    TextSpan(text: spent <= budget ? ' this month' : ' your budget', style: PPText.text(13, color: fg)),
                  ])),
          ),
          Text('${Fmt.monthName(last.$1.month)}: ${money(last.$2)}', style: PPText.text(13, color: fg.withValues(alpha: .6))),
        ]),
      ]),
    );
  }
}

String _fullMonth(int m) => const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m - 1];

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
    return PPCard(
      onTap: onOpen,
      semanticLabel: 'Emergency savings',
      child: Row(children: [
        SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(PPIcons.jar, size: 24, color: c.moss))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Emergency savings', style: PPText.h4.copyWith(color: c.ink)),
            const SizedBox(height: 8),
            PPProgressBar(value: m.fundProgress, color: c.moss, height: 5),
            const SizedBox(height: 6),
            Text(
              goal == null ? '${Fmt.money(m.fundBalance, cur, whole: true)} put aside · no goal yet' : '${Fmt.money(m.fundBalance, cur, whole: true)} of ${Fmt.money(goal, cur, whole: true)} goal',
              style: PPText.xs.copyWith(color: c.muted),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        PPIcon(PPIcons.chev, size: 18, color: c.ink),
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
