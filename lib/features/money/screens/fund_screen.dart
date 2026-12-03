import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/money_widgets.dart';

/// Emergency fund: add money, take money out, set a goal and a weekly saving plan.
class FundScreen extends StatefulWidget {
  const FundScreen({super.key});
  @override
  State<FundScreen> createState() => _FundScreenState();
}

class _FundScreenState extends State<FundScreen> {
  final _amount = TextEditingController();
  String _mode = 'add';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _apply([double? quick]) {
    final m = context.appRead.money;
    final cur = context.appRead.currency;
    final v = quick ?? parseAmount(_amount.text);
    if (v == null || v <= 0) {
      toastPP(context, 'Enter an amount');
      return;
    }
    if (_mode == 'add') {
      m.fundDeposit(v);
      toastPP(context, 'Noted: you saved ${Fmt.money(v, cur)}');
    } else {
      if (m.fundBalance <= 0) {
        toastPP(context, 'The fund is empty');
        return;
      }
      final took = m.fundWithdraw(v);
      toastPP(context, 'Noted: you used ${Fmt.money(took, cur)}');
    }
    _amount.clear();
    FocusScope.of(context).unfocus();
  }

  Future<void> _editNumber({required String title, required String help, required double? value, required void Function(double?) onSave}) async {
    final ctl = TextEditingController(text: value == null ? '' : amountText(value));
    final cur = context.appRead.currency;
    await showPPSheet<void>(context, title: title, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PPField(controller: ctl, autofocus: true, suffix: cur, hint: '0', helper: help, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          const SizedBox(height: 16),
          PPButton('Save', onTap: () {
            onSave(parseAmount(ctl.text));
            Navigator.pop(ctx);
          }),
          if (value != null) ...[
            const SizedBox(height: 8),
            PPButton('Turn off', kind: PPButtonKind.secondary, onTap: () {
              onSave(null);
              Navigator.pop(ctx);
            }),
          ],
        ]));
    Future.delayed(const Duration(milliseconds: 500), ctl.dispose); // after the sheet has animated out
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final m = app.money;
    final c = context.pp;
    final cur = app.currency;
    final goal = m.fundGoal;
    final f = app.region.factor, step = app.region.step;
    final quick = [25.0, 50.0, 100.0].map((x) => f == 1 ? x : ((x * f / step).round() * step).toDouble()).toList();
    final history = m.fundTimeline;

    return PPSubPage(
      title: 'Emergency savings',
      bottom: PPButton(_mode == 'add' ? 'Note what I saved' : 'Note what I used', onTap: () => _apply()),
      children: [
        PPCard(
          radius: 24,
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              PPIconBox(PPIcons.shield, background: c.leafSoft, color: c.leaf, size: 44, radius: 14),
              const SizedBox(width: 12),
              Expanded(child: Text('Keep count of money you put aside for surprise care costs. This is only a tracker: no real money moves.', style: PPText.text(15, weight: 600, color: c.ink2))),
            ]),
            const SizedBox(height: 14),
            Text(Fmt.money(m.fundBalance, cur), style: PPText.number(36, color: c.ink)),
            const SizedBox(height: 10),
            PPProgressBar(value: m.fundProgress, color: c.leaf, height: 12),
            const SizedBox(height: 8),
            Text(
              goal == null
                  ? 'Set a goal, like the cost of one surprise emergency.'
                  : m.fundProgress >= 1
                      ? 'Goal reached. Well done.'
                      : '${Fmt.money(goal - m.fundBalance, cur, whole: true)} to go · goal ${Fmt.money(goal, cur, whole: true)}',
              style: PPText.caption.copyWith(color: c.muted),
            ),
          ]),
        ),
        PPSegmented<String>(options: const [('add', 'I saved'), ('use', 'I used')], value: _mode, onChanged: (v) => setState(() => _mode = v)),
        if (_mode == 'add')
          Row(children: [
            for (var k = 0; k < quick.length; k++) ...[
              if (k > 0) const SizedBox(width: 8),
              Expanded(child: PPChip('+${Fmt.money(quick[k], cur, whole: true)}', selected: false, onTap: () => _apply(quick[k]))),
            ],
          ]),
        PPField(
          label: _mode == 'add' ? 'Other amount' : 'How much? (available ${Fmt.money(m.fundBalance, cur)})',
          controller: _amount,
          hint: '0.00',
          suffix: cur,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(children: [
            PPListRow(
              divider: false,
              leading: PPIconBox(PPIcons.star, background: c.soft, color: c.ink2),
              title: 'Goal',
              subtitle: goal == null ? 'Not set' : Fmt.money(goal, cur, whole: true),
              chevron: true,
              onTap: () => _editNumber(title: 'Fund goal', help: 'Enough to cover one unexpected emergency.', value: goal, onSave: m.setFundGoal),
            ),
            PPListRow(
              leading: PPIconBox(PPIcons.calendar, background: c.soft, color: c.ink2),
              title: 'Weekly saving plan',
              subtitle: m.fundWeekly == null ? 'Off' : '${Fmt.money(m.fundWeekly!, cur, whole: true)} every Friday',
              chevron: true,
              onTap: () => _editNumber(title: 'Save every week', help: 'A small amount each Friday adds up fast.', value: m.fundWeekly, onSave: m.setFundWeekly),
            ),
          ]),
        ),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('History', style: PPText.section.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            if (history.isEmpty) const PPEmpty('Nothing added yet.'),
            for (var k = 0; k < history.length && k < 30; k++)
              PPListRow(
                divider: k > 0,
                leading: PPIconBox(history[k].isDeposit ? PPIcons.plus : PPIcons.minus,
                    background: history[k].isDeposit ? c.leafSoft : c.soft, color: history[k].isDeposit ? c.leaf : c.ink2, size: 36, radius: 12, iconSize: 16),
                title: history[k].note.isEmpty ? (history[k].isDeposit ? 'Added' : 'Used') : history[k].note,
                subtitle: Fmt.date(history[k].date, withYear: history[k].date.year != DateTime.now().year),
                trailing: Text('${history[k].isDeposit ? '+' : ''}${Fmt.money(history[k].amount, cur)}',
                    style: PPText.text(15, weight: 800, color: history[k].isDeposit ? c.leaf : c.ink)),
              ),
          ]),
        ),
      ],
    );
  }
}
