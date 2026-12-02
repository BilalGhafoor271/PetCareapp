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
    final badge = weightBadge(context, h, pet.id);
    final target = h.target(pet.id);
    final pts = weightPoints(h, pet.id, unit, days: _days);

    return PPSubPage(
      title: 'Weight',
      subtitle: 'For ${pet.name}',
      bottom: PPButton('Add weight', icon: PPIcons.plus, onTap: () => _addSheet(context, pet, unit)),
      children: [
        if (app.pets.pets.length > 1) const HealthPetSwitcher(),
        PPCard(
          radius: 24,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(kg == null ? 'Not weighed yet' : Fmt.weight(kg, unit), style: PPText.number(34, color: c.ink)),
                  if (pct != null)
                    Text(
                      '${pct.abs() < .5 ? 'Steady' : pct > 0 ? 'Up ${pct.toStringAsFixed(1)}%' : 'Down ${pct.abs().toStringAsFixed(1)}%'} in 30 days',
                      style: PPText.caption.copyWith(color: pct.abs() >= 5 ? c.amberText : c.muted),
                    ),
                ]),
              ),
              ?badge,
            ]),
            const SizedBox(height: 14),
            PPSegmented<int?>(
              fontSize: 14,
              options: const [(30, '1 month'), (90, '3 months'), (null, 'All')],
              value: _days,
              onChanged: (v) => setState(() => _days = v),
            ),
            const SizedBox(height: 12),
            WeightChart(key: ValueKey(_days), points: pts, unit: unit, target: targetInUnit(h, pet.id, unit), height: 180, interactive: true),
            const SizedBox(height: 6),
            Text('Drag across the chart to see each weigh-in.', style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
        if (pct != null && pct.abs() >= 5)
          PPCard(
            color: c.amberSoft,
            child: Text(
              'A change of more than 5% in a month without a diet change is worth watching closely.',
              style: PPText.text(14, weight: 700, color: c.amberText),
            ),
          ),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: PPListRow(
            divider: false,
            chevron: true,
            leading: PPIconBox(PPIcons.tag, background: c.leafSoft, color: c.leaf),
            title: 'Target range',
            subtitle: target == null ? 'Not set · add a healthy range' : '${Fmt.weight(target.$1, unit)} – ${Fmt.weight(target.$2, unit)}',
            onTap: () => _targetSheet(context, pet, unit),
          ),
        ),
        const PPSectionHeader('Weigh-ins'),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Column(children: [
            if (entries.isEmpty) const PPEmpty('No weigh-ins yet.'),
            for (var i = 0; i < entries.length; i++)
              PPListRow(
                divider: i > 0,
                minHeight: 52,
                title: Fmt.weight(entries[i].kg, unit, decimals: 2),
                subtitle: Fmt.dayLabel(entries[i].date),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (i + 1 < entries.length) _Delta(diffKg: entries[i].kg - entries[i + 1].kg, unit: unit),
                  PPIconButton(PPIcons.trash, label: 'Delete weigh-in', size: 40, iconSize: 16, background: Colors.transparent, color: c.muted, onTap: () async {
                    final ok = await confirmPP(context, title: 'Delete this weigh-in?', confirm: 'Delete', danger: true);
                    if (ok && context.mounted) context.appRead.health.deleteWeight(entries[i].id);
                  }),
                ]),
              ),
          ]),
        ),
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
      lo.dispose();
      hi.dispose();
    });
  }
}

class _Delta extends StatelessWidget {
  const _Delta({required this.diffKg, required this.unit});
  final double diffKg;
  final String unit;
  @override
  Widget build(BuildContext context) {
    final v = Fmt.fromKg(diffKg, unit);
    final s = v.abs() < .05 ? '±0' : '${v > 0 ? '+' : '−'}${v.abs().toStringAsFixed(1)}';
    return Text(s, style: PPText.text(13, weight: 800, color: context.pp.muted));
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
