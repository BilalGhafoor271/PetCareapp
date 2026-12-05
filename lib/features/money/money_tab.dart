import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../../data/repo.dart';
import 'money_store.dart';
import 'widgets/money_widgets.dart';

/// Money tab, made simple: what you spent this month (in words), big buttons to add spending
/// (tap a type, type the amount), this month by type, recent spending and emergency savings.
class MoneyTab extends StatefulWidget {
  const MoneyTab({super.key});
  @override
  State<MoneyTab> createState() => _MoneyTabState();
}

class _MoneyTabState extends State<MoneyTab> {
  String? _petId; // null = all pets
  bool _showAll = false;

  /// Tap a type, type the amount, done. "More options" opens the full form (date, note, receipt).
  Future<void> _quickAdd(BuildContext context, String cat) async {
    final app = context.appRead;
    final pets = app.pets.pets;
    if (pets.isEmpty) return toastPP(context, 'Add a pet first');
    final amount = TextEditingController(), what = TextEditingController();
    var petId = _petId ?? app.pets.active?.id ?? pets.first.id;
    final r = await showPPSheet<String>(context, title: expCatLabel(cat), builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
          final c = ctx.pp;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PPField(label: 'How much?', controller: amount, hint: '0.00', suffix: app.currency, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            const SizedBox(height: 12),
            PPField(label: 'What was it? (optional)', controller: what, hint: cat == 'food' ? 'e.g. Dry food bag' : 'e.g. ${expCatLabel(cat)}'),
            if (pets.length > 1) ...[
              const SizedBox(height: 12),
              Text('For', style: PPText.label.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in pets) PPChip(p.name, expand: false, selected: petId == p.id, onTap: () => set(() => petId = p.id)),
              ]),
            ],
            const SizedBox(height: 16),
            PPButton('Save', onTap: () => Navigator.pop(ctx, 'save')),
            const SizedBox(height: 4),
            Center(
              child: PPTap(
                onTap: () => Navigator.pop(ctx, 'more'),
                semanticLabel: 'More options',
                child: Padding(padding: const EdgeInsets.all(10), child: Text('More options (date, note, receipt)', style: PPText.label.copyWith(color: c.ink2, decoration: TextDecoration.underline, decorationColor: c.line))),
              ),
            ),
          ]);
        }));
    final (a, w) = (amount.text, what.text.trim());
    disposeAfterSheet([amount, what]);
    if (!context.mounted || r == null) return;
    if (r == 'more') {
      Navigator.pushNamed(context, Routes.expense, arguments: 'new:$cat');
      return;
    }
    final v = parseAmount(a);
    if (v == null || v <= 0) return toastPP(context, 'Enter how much you spent');
    app.money.saveExpense(Expense(id: newId('e'), petId: petId, label: w.isEmpty ? expCatLabel(cat) : w, amount: v, category: cat, date: DateTime.now()));
    toastPP(context, 'Saved: ${Fmt.money(v, app.currency)} for ${expCatLabel(cat).toLowerCase()}');
  }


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
    final lastMonth = m.lastMonths(2, petId: petId).first.$2;
    final cats = (m.byCategoryThisMonth(petId: petId).entries.where((e) => e.value > 0).map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2)));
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

        // ------------------------------------------------ this month, in plain words
        PPEnter(
          index: i++,
          child: PPCard(
            radius: 24,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${Fmt.monthName(now.month)}${petName == null ? '' : ' · $petName'}', style: PPText.text(14, weight: 700, color: c.muted)),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'You spent ', style: PPText.text(20, weight: 700, color: c.ink)),
                  TextSpan(text: money(spent), style: PPText.number(26, color: c.ink)),
                ]),
              ),
              if (budget != null) ...[
                const SizedBox(height: 10),
                PPProgressBar(value: budget <= 0 ? 0 : (spent / budget).clamp(0, 1).toDouble(), color: spent <= budget ? c.leaf : c.red, height: 10),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Text(
                      spent <= budget ? '${money(budget - spent, whole: true)} left this month' : '${money(spent - budget, whole: true)} over your budget',
                      style: PPText.text(15, weight: 800, color: spent <= budget ? c.leaf : c.redText),
                    ),
                  ),
                  PPTap(
                    onTap: () => push(Routes.budget),
                    semanticLabel: 'Change budget',
                    minSize: 32,
                    child: Text('Budget ${money(budget, whole: true)}', style: PPText.text(14, weight: 700, color: c.ink2).copyWith(decoration: TextDecoration.underline, decorationColor: c.line)),
                  ),
                ]),
              ] else ...[
                const SizedBox(height: 10),
                PPButton('Set a monthly budget', kind: PPButtonKind.outline, height: 44, onTap: () => push(Routes.budget)),
              ],
              if (lastMonth > 0) ...[
                const SizedBox(height: 8),
                Text('Last month: ${money(lastMonth, whole: true)}', style: PPText.caption.copyWith(color: c.muted)),
              ],
            ]),
          ),
        ),

        // ------------------------------------------------ add spending: tap a category, type the amount
        PPEnter(
          index: i++,
          child: PPCard(
            radius: 24,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Add spending', style: PPText.section.copyWith(color: c.ink)),
              Text('Tap what you paid for.', style: PPText.caption.copyWith(color: c.muted)),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, box) {
                final w = (box.maxWidth - 2 * 8) / 3;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in const ['food', 'vet', 'meds', 'grooming', 'insurance', 'other'])
                    SizedBox(
                      width: w,
                      child: PPTap(
                        onTap: () => _quickAdd(context, k),
                        semanticLabel: 'Add ${expCatLabel(k)}',
                        child: Builder(builder: (context) {
                          final (_, bg, fg) = catColors(context, k);
                          return Container(
                            height: 78,
                            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              PPIcon(catIcon(k), size: 26, color: fg),
                              const SizedBox(height: 6),
                              Text(expCatLabel(k), style: PPText.text(14, weight: 800, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ]),
                          );
                        }),
                      ),
                    ),
                ]);
              }),
            ]),
          ),
        ),

        // ------------------------------------------------ explain a bill
        PPEnter(
          index: i++,
          child: PPCard(
            radius: 24,
            onTap: () => push(Routes.bill),
            semanticLabel: 'Explain a bill',
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(children: [
              PPIconBox(PPIcons.receipt, background: c.tanSoft, color: c.tanText, size: 46, iconSize: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Explain a bill', style: PPText.text(16, weight: 800, color: c.ink)),
                  const SizedBox(height: 2),
                  Text('Photo or PDF of a bill, explained line by line in plain words.', style: PPText.caption.copyWith(color: c.muted)),
                ]),
              ),
              PPIcon(PPIcons.chev, size: 18, color: c.muted),
            ]),
          ),
        ),

        // ------------------------------------------------ where it went (this month)
        if (cats.isNotEmpty)
          PPEnter(
            index: i++,
            child: PPCard(
              radius: 24,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('This month by type', style: PPText.section.copyWith(color: c.ink)),
                const SizedBox(height: 6),
                for (final (k, v) in cats)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      CatBox(k, size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Expanded(child: Text(expCatLabel(k), style: PPText.text(15, weight: 700, color: c.ink))),
                            Text(money(v), style: PPText.text(15, weight: 800, color: c.ink)),
                          ]),
                          const SizedBox(height: 4),
                          PPProgressBar(value: spent <= 0 ? 0 : v / spent, color: catColors(context, k).$1, height: 6),
                        ]),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),

        // ------------------------------------------------ recent
        PPEnter(
          index: i++,
          child: PPCard(
            radius: 24,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PPSectionHeader('Recent', action: recent.length > 5 ? (_showAll ? 'Show less' : 'See all') : null, onAction: () => setState(() => _showAll = !_showAll)),
              const SizedBox(height: 4),
              if (recent.isEmpty) const PPEmpty('Nothing yet. Tap a type above to add what you spent.'),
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

        // ------------------------------------------------ emergency fund
        PPEnter(index: i++, child: _FundCard(onOpen: () => push(Routes.fund))),
      ],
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
      semanticLabel: 'Emergency savings',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          PPIconBox(PPIcons.shield, background: c.leafSoft, color: c.leaf, size: 44, radius: 14),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Emergency savings', style: PPText.text(17, weight: 800, color: c.ink)),
              Text(
                'What you put aside for surprise costs${m.fundWeekly != null ? ' · ${Fmt.money(m.fundWeekly!, cur, whole: true)} every Friday' : ''}',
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
          semanticLabel: 'Update savings',
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.leafSoft, borderRadius: BorderRadius.circular(14)),
            child: Text('Update savings', style: PPText.text(15, weight: 800, color: c.ink)),
          ),
        ),
      ]),
    );
  }
}
