import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'widgets/money_widgets.dart';

/// Money tab: spending vs budget, 6-month chart, where it went, emergency fund,
/// and recent expenses.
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
    final now = DateTime.now();

    final spent = m.spentThisMonth(petId: petId);
    final budget = m.monthlyBudget;
    final months = m.lastMonths(6, petId: petId);
    final avg = m.averageMonthly(petId: petId);
    final byCat = m.byCategoryThisMonth(petId: petId);
    final catKeys = expCats().keys.where((k) => (byCat[k] ?? 0) > 0).toList()..sort((a, b) => byCat[b]!.compareTo(byCat[a]!));
    final recent = m.expensesFor(petId: petId);
    final petName = petId == null ? null : app.pets.byId(petId)?.name;

    void push(String route, [Object? args]) => Navigator.pushNamed(context, route, arguments: args);

    var i = 0;
    return PPTabPage(
      title: 'Money',
      actions: [PPIconButton(PPIcons.plus, label: 'Add expense', background: c.ink, color: c.onInk, onTap: () => push(Routes.expense))],
      children: [
        if (pets.length > 1)
          PPSegmented<String?>(
            options: [(null, 'All pets'), for (final p in pets) (p.id, p.name)],
            value: petId,
            onChanged: (v) => setState(() => _petId = v),
          ),

        // ------------------------------------------------ this month vs budget + chart
        PPEnter(
          index: i++,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: c.isDark ? c.surface : c.ink, borderRadius: BorderRadius.circular(26)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${Fmt.monthName(now.month)} so far${petName == null ? '' : ' · $petName'}', style: PPText.text(14, weight: 700, color: const Color(0xFFB9CCBF))),
                    BigMoney(money(spent), color: Colors.white, centsColor: const Color(0xFFB9CCBF)),
                  ]),
                ),
                if (budget != null)
                  PPBadge(
                    spent <= budget ? '${money(budget - spent, whole: true)} left' : '${money(spent - budget, whole: true)} over',
                    background: spent <= budget ? const Color(0x29B7E0C2) : const Color(0x33FFB98A),
                    color: spent <= budget ? const Color(0xFFB7E0C2) : const Color(0xFFFFB98A),
                  ),
              ]),
              if (budget != null) ...[
                const SizedBox(height: 12),
                PPProgressBar(
                  value: budget <= 0 ? 0 : (spent / budget).clamp(0, 1).toDouble(),
                  color: spent <= budget ? const Color(0xFFB7E0C2) : const Color(0xFFFFB98A),
                  background: Colors.white.withValues(alpha: .14),
                  height: 8,
                ),
              ],
              const SizedBox(height: 16),
              MonthBars(
                values: [for (final x in months) x.$2],
                labels: [for (final x in months) Fmt.monthName(x.$1.month)],
                semantics: 'Monthly spending: ${months.map((x) => '${Fmt.monthName(x.$1.month)} ${money(x.$2, whole: true)}').join(', ')}',
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: PPTap(
                    onTap: () => push(Routes.budget),
                    semanticLabel: 'Edit budget',
                    minSize: 32,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(budget == null ? 'Set a monthly budget' : 'Monthly budget ${money(budget, whole: true)}',
                          style: PPText.text(13, weight: 700, color: const Color(0xFFB9CCBF)).copyWith(decoration: budget == null ? TextDecoration.underline : null, decorationColor: const Color(0xFFB9CCBF))),
                    ),
                  ),
                ),
                Text('Avg ${money(avg, whole: true)} / month', style: PPText.text(13, weight: 600, color: const Color(0xFFB9CCBF))),
              ]),
            ]),
          ),
        ),

        // ------------------------------------------------ where it went
        PPEnter(
          index: i++,
          child: PPCard(
            radius: 24,
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            onTap: () => push(Routes.budget),
            semanticLabel: 'Where it went. Edit budgets',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Where it went', style: PPText.section.copyWith(color: c.ink)),
              const SizedBox(height: 12),
              if (catKeys.isEmpty)
                const PPEmpty('Nothing spent yet this month.')
              else ...[
                _StackBar(parts: [for (final k in catKeys) (byCat[k]!, catColors(context, k).$1)]),
                const SizedBox(height: 8),
                for (final k in catKeys)
                  Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    child: Row(children: [
                      Container(width: 12, height: 12, decoration: BoxDecoration(color: catColors(context, k).$1, borderRadius: BorderRadius.circular(4))),
                      const SizedBox(width: 10),
                      Expanded(child: Text(expCatLabel(k), style: PPText.text(15, weight: 600, color: c.ink))),
                      if (petId == null && m.categoryBudgets[k] != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text('of ${money(m.categoryBudgets[k]!, whole: true)}',
                              style: PPText.caption.copyWith(color: byCat[k]! > m.categoryBudgets[k]! ? c.amberText : c.muted)),
                        ),
                      Text(money(byCat[k]!), style: PPText.text(15, weight: 800, color: c.ink)),
                    ]),
                  ),
              ],
            ]),
          ),
        ),

        // ------------------------------------------------ emergency fund
        PPEnter(index: i++, child: _FundCard(onOpen: () => push(Routes.fund))),

        // ------------------------------------------------ recent
        PPEnter(
          index: i++,
          child: PPCard(
            radius: 24,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PPSectionHeader('Recent', action: recent.length > 5 ? (_showAll ? 'Show less' : 'See all') : null, onAction: () => setState(() => _showAll = !_showAll)),
              const SizedBox(height: 4),
              if (recent.isEmpty) const PPEmpty('No expenses yet. Tap + to add one.'),
              for (var k = 0; k < recent.length && (_showAll || k < 5); k++)
                PPListRow(
                  divider: k > 0,
                  leading: CatBox(recent[k].category),
                  title: recent[k].label,
                  subtitle: [
                    expCatLabel(recent[k].category),
                    if (petId == null && pets.length > 1) app.pets.byId(recent[k].petId)?.name ?? '',
                    Fmt.date(recent[k].date),
                  ].where((s) => s.isNotEmpty).join(' · '),
                  trailing: Text(money(recent[k].amount), style: PPText.text(16, weight: 800, color: c.ink)),
                  onTap: () => push(Routes.expense, recent[k].id),
                ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _StackBar extends StatelessWidget {
  const _StackBar({required this.parts});
  final List<(double, Color)> parts;
  @override
  Widget build(BuildContext context) {
    final reduced = PPMotion.reduced(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: SizedBox(
        height: 14,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduced ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: PPMotion.drawCurve,
          builder: (_, t, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: t,
            child: Row(children: [
              for (var k = 0; k < parts.length; k++) ...[
                if (k > 0) const SizedBox(width: 3),
                Expanded(flex: (parts[k].$1 * 100).round().clamp(1, 1 << 30), child: Container(color: parts[k].$2)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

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
    final pct = (m.fundProgress * 100).round();
    return PPCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      onTap: onOpen,
      semanticLabel: 'Emergency fund',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PPIconBox(PPIcons.shield, background: c.leafSoft, color: c.leaf, size: 44, radius: 14),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Emergency fund', style: PPText.text(17, weight: 800, color: c.ink)),
              Text(
                'For surprise care costs${m.fundWeekly != null ? ' · ${Fmt.money(m.fundWeekly!, cur, whole: true)} every Friday' : ''}',
                style: PPText.caption.copyWith(color: c.muted),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(Fmt.money(m.fundBalance, cur, whole: true), style: PPText.number(26, color: c.ink))),
          Text(goal == null ? 'No goal yet' : 'Goal ${Fmt.money(goal, cur, whole: true)} · $pct%', style: PPText.text(14, weight: 600, color: c.muted)),
        ]),
        const SizedBox(height: 10),
        PPProgressBar(value: m.fundProgress, color: c.leaf, height: 12),
        const SizedBox(height: 12),
        PPTap(
          onTap: onOpen,
          semanticLabel: 'Add to fund',
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.leafSoft, borderRadius: BorderRadius.circular(14)),
            child: Text('Add to fund', style: PPText.text(15, weight: 800, color: c.ink)),
          ),
        ),
      ]),
    );
  }
}
