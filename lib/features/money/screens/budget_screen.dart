import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/money_widgets.dart';

/// Monthly budget: a total and optional amounts per category, with this month's spend.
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

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    final spent = m.spentThisMonth();
    final byCat = m.byCategoryThisMonth();
    final budget = m.monthlyBudget;
    final cats = expCats();

    return PPSubPage(
      title: 'Budget',
      subtitle: 'All pets, per month',
      bottom: PPButton('Save budget', onTap: _save),
      children: [
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${Fmt.monthName(DateTime.now().month)} so far', style: PPText.caption.copyWith(color: c.muted)),
            Text(budget == null ? Fmt.money(spent, cur) : '${Fmt.money(spent, cur)} of ${Fmt.money(budget, cur, whole: true)}', style: PPText.number(26, color: c.ink)),
            if (budget != null) ...[
              const SizedBox(height: 10),
              PPProgressBar(value: budget <= 0 ? 0 : (spent / budget).clamp(0, 1).toDouble(), color: spent > budget ? c.amberText : c.ink),
            ],
            const SizedBox(height: 8),
            Text('Average ${Fmt.money(m.averageMonthly(), cur, whole: true)} a month over the last 6 months.', style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
        PPField(label: 'Monthly budget', controller: _total, hint: 'For example 200', suffix: cur, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        PPGroupLabel('By category (optional)'),
        for (final k in cats.keys)
          PPCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                CatBox(k, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(cats[k]!, style: PPText.bodyStrong.copyWith(color: c.ink)),
                    Text('${Fmt.money(byCat[k] ?? 0, cur)} this month', style: PPText.caption.copyWith(color: c.muted)),
                  ]),
                ),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _cats[k],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.right,
                    style: PPText.text(16, weight: 700, color: c.ink),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'No limit',
                      hintStyle: PPText.text(15, color: c.muted),
                      isDense: true,
                      filled: true,
                      fillColor: c.soft,
                      prefixText: '${Fmt.currencySymbol(cur)} ',
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ]),
              if ((parseAmount(_cats[k]!.text) ?? 0) > 0) ...[
                const SizedBox(height: 10),
                PPProgressBar(
                  value: ((byCat[k] ?? 0) / parseAmount(_cats[k]!.text)!).clamp(0, 1).toDouble(),
                  color: (byCat[k] ?? 0) > parseAmount(_cats[k]!.text)! ? c.amberText : catColors(context, k).$1,
                  height: 8,
                ),
              ],
            ]),
          ),
      ],
    );
  }
}
