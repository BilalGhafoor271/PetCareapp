import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../widgets/health_widgets.dart';

/// Weight history chart, entries, target range and "Add weight" (in the user's unit, stored in kg).
class WeightScreen extends StatefulWidget {
  const WeightScreen({super.key});
  @override
  State<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends State<WeightScreen> {
  int? _days = 90;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final pet = app.pets.active;
    if (pet == null) return const PPSubPage(title: 'Weight', children: [PPEmpty('Add a pet first.')]);
    final h = app.health;
    final unit = app.account.weightUnit;
    final entries = h.weights(pet.id).reversed.toList();
    final kg = h.latestWeight(pet.id) ?? pet.weightKg;
    final pct = h.weightChangePct(pet.id);
    final target = h.target(pet.id);
    final pts = weightPoints(h, pet.id, unit, days: _days);

    final fmt = kg == null ? null : Fmt.weight(kg, unit).split(' ');

    return PPSubPage(
      title: 'Weight',
      subtitle: 'For ${pet.name}',
      gap: 0,
      bottom: PPButton('Add weight', icon: PPIcons.plus, onTap: () => _addSheet(context, pet, unit)),
      children: [
        if (app.pets.pets.length > 1) ...[const HealthPetSwitcher(), const Gap(6)],
        const Gap(16),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              fmt == null
                  ? Text('Not weighed yet', style: PPText.d3.copyWith(color: c.ink))
                  : Text.rich(TextSpan(children: [
                      TextSpan(text: fmt[0], style: PPText.number(64, color: c.ink).copyWith(height: .9)),
                      TextSpan(text: ' ${fmt[1]}', style: PPText.number(24, color: c.muted)),
                    ])),
              if (pct != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${pct.abs() < .5 ? 'Steady' : pct > 0 ? 'Up ${pct.toStringAsFixed(1)}%' : 'Down ${pct.abs().toStringAsFixed(1)}%'} in 30 days',
                    style: PPText.sm.copyWith(color: pct.abs() >= 5 ? c.amber : c.ink2),
                  ),
                ),
            ]),
          ),
          ?weightBadge(context, h, pet.id, height: 30),
        ]),
        const Gap(16),
        PPSegmented<int?>(
          options: const [(30, '1 month'), (90, '3 months'), (null, 'All')],
          value: _days,
          onChanged: (v) => setState(() => _days = v),
        ),
        const Gap(12),
        PPCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
          child: WeightChart(key: ValueKey(_days), points: pts, unit: unit, target: targetInUnit(h, pet.id, unit), interactive: true),
        ),
        if (pct != null && pct.abs() >= 5) ...[
          const Gap(10),
          const PPNotice('A change of more than 5% in a month without a diet change is worth watching closely.', kind: PPNoticeKind.amber, icon: PPIcons.alert),
        ],
        const Gap(10),
        PPGroup(children: [
          HealthRow(
            icon: PPIcons.tag,
            iconColor: c.moss,
            chevron: true,
            title: 'Target range',
            subtitle: target == null ? 'Not set · add a healthy range' : '${Fmt.fromKg(target.$1, unit).toStringAsFixed(1)} – ${Fmt.weight(target.$2, unit)}',
            onTap: () => _targetSheet(context, pet, unit),
          ),
        ]),
        const HealthSection('Weigh-ins'),
        if (entries.isEmpty)
          const PPCard(child: PPEmpty('No weigh-ins yet.'))
        else
          PPGroup(inset: 14, children: [
            for (var i = 0; i < (_all ? entries.length : entries.length.clamp(0, 5)); i++)
              HealthRow(
                title: Fmt.weight(entries[i].kg, unit, decimals: 2),
                titleStyle: PPText.number(17, color: c.ink),
                subtitle: Fmt.dayLabel(entries[i].date) == 'Today' ? 'Today' : Fmt.date(entries[i].date, withYear: entries[i].date.year != DateTime.now().year),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (i + 1 < entries.length) _Delta(diffKg: entries[i].kg - entries[i + 1].kg, unit: unit),
                  PPIconButton(PPIcons.trash, label: 'Delete weigh-in', size: 36, iconSize: 18, background: Colors.transparent, color: c.muted, onTap: () async {
                    final ok = await confirmPP(context, title: 'Delete this weigh-in?', confirm: 'Delete', danger: true);
                    if (ok && context.mounted) context.appRead.health.deleteWeight(entries[i].id);
                  }),
                ]),
              ),
            if (!_all && entries.length > 5)
              PPTap(
                onTap: () => setState(() => _all = true),
                semanticLabel: 'Show all weigh-ins',
                child: SizedBox(height: 52, child: Center(child: Text('Show all ${entries.length}', style: PPText.text(14, weight: 600, color: c.ink2)))),
              ),
          ]),
      ],
    );
  }

  void _addSheet(BuildContext context, Pet pet, String unit) {
    showPPSheet<void>(context, title: 'Add weight', builder: (ctx) => _AddWeightForm(pet: pet, unit: unit));
  }

  void _targetSheet(BuildContext context, Pet pet, String unit) {
    final h = context.appRead.health;
    final t = h.target(pet.id);
    final lo = TextEditingController(text: t == null ? '' : Fmt.fromKg(t.$1, unit).toStringAsFixed(1));
    final hi = TextEditingController(text: t == null ? '' : Fmt.fromKg(t.$2, unit).toStringAsFixed(1));
    final fmt = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
    showPPSheet<void>(context, title: 'Target range', builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Set a healthy weight range for ${pet.name}.', style: PPText.body.copyWith(color: ctx.pp.ink2)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: PPField(label: 'From', controller: lo, suffix: unit, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: fmt)),
            const SizedBox(width: 10),
            Expanded(child: PPField(label: 'To', controller: hi, suffix: unit, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: fmt)),
          ]),
          const SizedBox(height: 18),
          PPButton('Save range', onTap: () {
            final a = double.tryParse(lo.text.replaceAll(',', '.')), b = double.tryParse(hi.text.replaceAll(',', '.'));
            if (a == null || b == null || a <= 0 || b <= 0) {
              toastPP(ctx, 'Enter both numbers');
              return;
            }
            h.setTarget(pet.id, Fmt.toKg(a, unit), Fmt.toKg(b, unit));
            Navigator.pop(ctx);
          }),
          if (t != null) ...[
            const SizedBox(height: 8),
            PPButton('Clear range', kind: PPButtonKind.secondary, onTap: () {
              h.setTarget(pet.id, null, null);
              Navigator.pop(ctx);
            }),
          ],
        ])).whenComplete(() {
      disposeAfterSheet([lo, hi]);
    });
  }
}

class _Delta extends StatelessWidget {
  const _Delta({required this.diffKg, required this.unit});
  final double diffKg;
  final String unit;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final v = Fmt.fromKg(diffKg, unit);
    final s = v.abs() < .005 ? '±0' : '${v > 0 ? '+' : '−'}${v.abs().toStringAsFixed(2)}';
    return v < -.005 ? PPBadge(s, background: c.mossT, color: c.moss, height: 30) : PPBadge(s, background: c.soft, color: c.ink2, height: 30);
  }
}

class _AddWeightForm extends StatefulWidget {
  const _AddWeightForm({required this.pet, required this.unit});
  final Pet pet;
  final String unit;
  @override
  State<_AddWeightForm> createState() => _AddWeightFormState();
}

class _AddWeightFormState extends State<_AddWeightForm> {
  final _v = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  void _save() {
    final v = double.tryParse(_v.text.replaceAll(',', '.'));
    if (v == null || v <= 0 || v > 400) {
      toastPP(context, 'Enter a weight');
      return;
    }
    final app = context.appRead;
    final now = DateTime.now();
    final d = Fmt.daysUntil(_date) == 0 ? now : DateTime(_date.year, _date.month, _date.day, 12);
    app.health.addWeight(widget.pet.id, Fmt.toKg(v, widget.unit), date: d, pets: app.pets);
    Navigator.pop(context);
    toastPP(context, 'Weight saved');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final last = context.app.health.latestWeight(widget.pet.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PPField(
        label: '${widget.pet.name}\'s weight',
        controller: _v,
        autofocus: true,
        suffix: widget.unit,
        hint: last == null ? 'e.g. ${widget.unit == 'lb' ? '31.3' : '14.2'}' : Fmt.fromKg(last, widget.unit).toStringAsFixed(1),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        helper: last == null ? null : 'Last time: ${Fmt.weight(last, widget.unit)}',
        onSubmitted: (_) => _save(),
      ),
      const SizedBox(height: 14),
      PPCard(
        color: c.soft,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
        child: PPListRow(
          divider: false,
          chevron: true,
          leading: PPIconBox(PPIcons.calendar, background: c.surface, color: c.ink),
          title: 'Date',
          subtitle: Fmt.dayLabel(_date),
          onTap: () async {
            final d = await pickDate(context, _date, last: DateTime.now());
            if (d != null) setState(() => _date = d);
          },
        ),
      ),
      const SizedBox(height: 18),
      PPButton('Save weight', onTap: _save),
    ]);
  }
}
