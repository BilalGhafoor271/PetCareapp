import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/money_widgets.dart';

/// Budget (design 27): this month against the budget, the monthly total and optional limits per category.
class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});
  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final _total = TextEditingController();
  final Map<String, TextEditingController> _cats = {};
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final m = context.appRead.money;
    if (m.monthlyBudget != null) _total.text = amountText(m.monthlyBudget!);
    for (final k in expCats().keys) {
      final v = m.categoryBudgets[k];
      _cats[k] = TextEditingController(text: v == null ? '' : amountText(v));
    }
  }

  @override
  void dispose() {
    _total.dispose();
    for (final c in _cats.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final per = <String, double>{for (final e in _cats.entries) e.key: parseAmount(e.value.text) ?? 0};
    var total = parseAmount(_total.text);
    final sumCats = per.values.fold(0.0, (a, b) => a + b);
    if ((total == null || total <= 0) && sumCats > 0) total = sumCats;
    context.appRead.money.setBudget(total, per);
    toastPP(context, 'Budget saved');
    Navigator.pop(context);
  }

  /// Category order on this screen, as in the design: Food, Medication, Health care, Grooming, Insurance, then Other.
  static const _order = ['food', 'meds', 'vet', 'grooming', 'insurance', 'other'];

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    final spent = m.spentThisMonth();
    final byCat = m.byCategoryThisMonth();
    final typedTotal = parseAmount(_total.text);
    final budget = (typedTotal != null && typedTotal > 0) ? typedTotal : null;
    final keys = [..._order.where(_cats.containsKey), ..._cats.keys.where((k) => !_order.contains(k))];

    return PPSubPage(
      title: 'Budget',
      subtitle: 'All pets · per month',
      gap: 0,
      bottom: PPButton('Save budget', onTap: _save),
      children: [
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${_fullMonth(DateTime.now().month)} so far', style: PPText.xs.copyWith(color: c.muted)),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Flexible(child: Text(Fmt.money(spent, cur), style: PPText.number(38, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (budget != null) ...[
                const SizedBox(width: 6),
                Text('of ${Fmt.money(budget, cur, whole: true)}', style: PPText.sm.copyWith(color: c.ink2)),
              ],
            ]),
            if (budget != null) ...[
              const SizedBox(height: 12),
              PPProgressBar(value: (spent / budget).clamp(0, 1).toDouble(), color: spent > budget ? c.sos : c.ink),
            ],
            const SizedBox(height: 8),
            Text('You average ${Fmt.money(m.averageMonthly(), cur, whole: true)} a month over the last 6 months.', style: PPText.xs.copyWith(color: c.muted)),
          ]),
        ),
        const SizedBox(height: 18),
        PPField(label: 'Monthly budget', controller: _total, hint: 'For example 200', suffix: cur, onChanged: (_) => setState(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
          child: Text('BY CATEGORY · OPTIONAL', style: PPText.eyebrow.copyWith(color: c.muted)),
        ),
        for (var n = 0; n < keys.length; n++) ...[
          if (n > 0) const SizedBox(height: 10),
          _CatLimit(
            cat: keys[n],
            spent: byCat[keys[n]] ?? 0,
            controller: _cats[keys[n]]!,
            currency: cur,
            onChanged: () => setState(() {}),
          ),
        ],
      ],
    );
  }
}

String _fullMonth(int m) => const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m - 1];

class _CatLimit extends StatelessWidget {
  const _CatLimit({required this.cat, required this.spent, required this.controller, required this.currency, required this.onChanged});
  final String cat;
  final double spent;
  final TextEditingController controller;
  final String currency;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final limit = parseAmount(controller.text);
    final hasLimit = limit != null && limit > 0;
    final over = hasLimit && spent > limit;
    return PPCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          CatIcon(cat),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(expCatLabel(cat), style: PPText.h4.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text('${Fmt.money(spent, currency)} this month', style: PPText.xs.copyWith(color: c.muted)),
            ]),
          ),
          const SizedBox(width: 12),
          Container(
            width: 100,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              if (controller.text.isNotEmpty) Text(Fmt.currencySymbol(currency).trim(), style: PPText.text(14, color: c.muted)),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: controller.text.isEmpty ? TextAlign.left : TextAlign.right,
                  style: PPText.number(16, color: c.ink),
                  cursorColor: c.ink,
                  onChanged: (_) => onChanged(),
                  decoration: InputDecoration(
                    hintText: 'No limit',
                    hintStyle: PPText.text(14, color: c.muted),
                    isCollapsed: true,
                    border: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
            ]),
          ),
        ]),
        if (hasLimit) ...[
          const SizedBox(height: 12),
          PPProgressBar(value: (spent / limit).clamp(0, 1).toDouble(), color: over ? c.sos : (cat == 'food' ? c.clay : c.ink), height: 5),
        ],
      ]),
    );
  }
}
