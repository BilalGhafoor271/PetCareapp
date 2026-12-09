import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/money_widgets.dart';

/// Emergency savings (design 26): what is put aside, the goal, quick amounts, a weekly plan and history.
class FundScreen extends StatefulWidget {
  const FundScreen({super.key});
  @override
  State<FundScreen> createState() => _FundScreenState();
}

class _FundScreenState extends State<FundScreen> {
  final _amount = TextEditingController();
  String _mode = 'add';
  bool _allHistory = false;
  int? _quick = 1; // index of the selected quick amount (the middle one, like the design)

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  List<double> _quickAmounts() {
    final app = context.appRead;
    final f = app.region.factor, step = app.region.step;
    return [25.0, 50.0, 100.0].map((x) => f == 1 ? x : ((x * f / step).round() * step).toDouble()).toList();
  }

  void _apply() {
    final m = context.appRead.money;
    final cur = context.appRead.currency;
    final typed = parseAmount(_amount.text);
    final v = (typed != null && typed > 0) ? typed : (_quick == null ? null : _quickAmounts()[_quick!]);
    if (v == null || v <= 0) {
      toastPP(context, 'Choose or type an amount');
      return;
    }
    if (_mode == 'add') {
      m.fundDeposit(v);
      toastPP(context, '${Fmt.money(v, cur, whole: v == v.roundToDouble())} added to your savings');
    } else {
      if (m.fundBalance <= 0) {
        toastPP(context, 'Nothing is put aside yet');
        return;
      }
      final took = m.fundWithdraw(v);
      toastPP(context, '${Fmt.money(took, cur, whole: took == took.roundToDouble())} taken from your savings');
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
    final balance = m.fundBalance;
    final quick = _quickAmounts();
    final history = m.fundTimeline;
    final pct = (m.fundProgress * 100).round();
    final toGo = goal == null ? 0.0 : (goal - balance).clamp(0, goal).toDouble();
    final weekly = m.fundWeekly;
    final months = (goal == null || weekly == null || weekly <= 0 || toGo <= 0) ? null : (toGo / (weekly * 52 / 12)).ceil();
    final track = c.ink.withValues(alpha: .08);

    return PPSubPage(
      title: 'Emergency savings',
      gap: 0,
      bottom: PPButton(_mode == 'add' ? 'Note what I saved' : 'Note what I used', onTap: _apply),
      children: [
        // ------------------------------------------------ put aside so far
        PPCard(
          color: c.mossT,
          radius: 28,
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('PUT ASIDE SO FAR', style: PPText.xs.copyWith(color: c.moss, fontWeight: FontWeight.w700))),
              if (goal != null) MoneyRing(value: m.fundProgress, color: c.moss, track: track, child: Text('$pct%', style: PPText.text(11, weight: 700, color: c.ink))),
            ]),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: BigMoney(Fmt.money(balance, cur), color: c.ink, centsOpacity: .4, size: 58)),
            const SizedBox(height: 16),
            PPProgressBar(value: m.fundProgress, color: c.moss, background: track, height: 8),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: Text(
                  goal == null ? 'No goal yet' : (toGo <= 0 ? 'Goal reached' : '${Fmt.money(toGo, cur, whole: true)} to go'),
                  style: PPText.xs.copyWith(color: c.ink2),
                ),
              ),
              if (goal != null) Flexible(flex: 2, child: Text(textAlign: TextAlign.right, 'Goal ${Fmt.money(goal, cur, whole: true)}${months == null ? '' : ' · about $months ${months == 1 ? 'month' : 'months'}'}', style: PPText.xs.copyWith(color: c.ink2))),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
        const PPNotice('A tracker for money you set aside for surprise pet care costs. No real money moves.', kind: PPNoticeKind.plain, icon: PPIcons.info),

        // ------------------------------------------------ saved / used
        const SizedBox(height: 16),
        PPSegmented<String>(options: const [('add', 'I saved'), ('use', 'I used')], value: _mode, onChanged: (v) => setState(() => _mode = v)),
        const SizedBox(height: 12),
        Row(children: [
          for (var k = 0; k < quick.length; k++) ...[
            if (k > 0) const SizedBox(width: 8),
            Expanded(
              child: PPChip(
                '${_mode == 'add' ? '+' : '−'}${Fmt.money(quick[k], cur, whole: true)}',
                height: 48,
                selected: _quick == k && _amount.text.trim().isEmpty,
                onTap: () => setState(() {
                  _quick = k;
                  _amount.clear();
                }),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 18),
        PPField(
          label: _mode == 'add' ? 'Other amount' : 'Other amount (${Fmt.money(balance, cur)} put aside)',
          controller: _amount,
          hint: '0.00',
          suffix: cur,
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),

        // ------------------------------------------------ goal and plan
        const SizedBox(height: 12),
        PPGroup(children: [
          PPListRow(
            leading: _Ico(PPIcons.star, c.ink),
            title: 'Goal',
            subtitle: goal == null ? 'Not set' : Fmt.money(goal, cur, whole: true),
            chevron: true,
            onTap: () => _editNumber(title: 'Savings goal', help: 'Enough to cover one unexpected emergency.', value: goal, onSave: m.setFundGoal),
          ),
          PPListRow(
            leading: _Ico(PPIcons.cal, c.ink),
            title: 'Weekly saving plan',
            subtitle: weekly == null ? 'Off' : '${Fmt.money(weekly, cur, whole: true)} every Friday',
            chevron: true,
            onTap: () => _editNumber(title: 'Save every week', help: 'A small amount each Friday adds up fast.', value: weekly, onSave: m.setFundWeekly),
          ),
        ]),

        // ------------------------------------------------ history
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 26, 2, 12),
          child: PPSectionHeader('History', action: history.length > 3 ? (_allHistory ? 'Show less' : 'See all') : null, onAction: () => setState(() => _allHistory = !_allHistory)),
        ),
        if (history.isEmpty)
          const PPCard(child: PPEmpty('Nothing noted yet.'))
        else
          PPGroup(children: [
            for (var k = 0; k < history.length && k < (_allHistory ? 60 : 3); k++)
              PPListRow(
                leading: _Ico(history[k].isDeposit ? PPIcons.plus : PPIcons.download, history[k].isDeposit ? c.moss : c.clay),
                title: history[k].note.isEmpty ? (history[k].isDeposit ? 'Saved' : 'Used') : (history[k].isDeposit || history[k].note.startsWith('Used') ? history[k].note : 'Used: ${history[k].note}'),
                subtitle: moneyDate(history[k].date),
                trailing: Text('${history[k].isDeposit ? '+' : '−'}${Fmt.money(history[k].amount.abs(), cur)}',
                    style: PPText.number(16, color: history[k].isDeposit ? c.moss : c.ink)),
              ),
          ]),
      ],
    );
  }
}

class _Ico extends StatelessWidget {
  const _Ico(this.icon, this.color);
  final String icon;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(icon, size: 24, color: color)));
}
