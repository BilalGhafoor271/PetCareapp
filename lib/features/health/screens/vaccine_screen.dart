import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../health_store.dart';
import '../widgets/health_widgets.dart';

/// Add or edit a vaccine (args: String? vaccineId).
class VaccineScreen extends StatefulWidget {
  const VaccineScreen({super.key});
  @override
  State<VaccineScreen> createState() => _VaccineScreenState();
}

class _VaccineScreenState extends State<VaccineScreen> {
  Vaccine? _existing;
  bool _init = false;
  final _name = TextEditingController();
  final _nameKey = GlobalKey();
  DateTime _given = DateTime.now();
  DateTime? _due;
  bool _remind = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final v = context.appRead.health.vaccineById(ModalRoute.of(context)?.settings.arguments as String?);
    if (v != null) {
      _existing = v;
      _name.text = v.name;
      _given = v.given;
      _due = v.due;
      final n = v.name.toLowerCase();
      _remind = context.appRead.health.remindersFor(v.petId).any((r) => r.title.toLowerCase().startsWith(n));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  DateTime get _dueOrDefault => _due ?? _given.add(const Duration(days: 365));

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toastPP(context, 'Add the vaccine name');
      return;
    }
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    final v = _existing ?? Vaccine(id: newId('v'), petId: pet.id, name: name, given: _given, due: _dueOrDefault);
    v
      ..name = name
      ..given = _given
      ..due = _dueOrDefault;
    app.health.saveVaccine(v, remind: _remind);
    Navigator.pop(context);
    toastPP(context, _existing == null ? 'Vaccine added' : 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    final shared = pet?.isShared ?? false;
    final ex = _existing;
    final options = HealthContent.vaccinesFor(pet?.species ?? 'dog').map(plainVaccine).toList();
    final dueIn = ex == null ? null : Fmt.daysUntil(ex.due);
    return PPSubPage(
      title: ex == null ? 'Add vaccine' : ex.name,
      subtitle: pet == null ? null : 'For ${pet.name}',
      gap: 0,
      trailing: ex == null ? null : PPIconButton(PPIcons.edit, label: 'Edit name', background: Colors.transparent, onTap: () => focusFieldIn(_nameKey)),
      bottom: shared ? null : PPButton(ex == null ? 'Add vaccine' : 'Save', onTap: _save),
      children: [
        if (shared) ...[PPNotice('Only ${pet!.sharedBy} can change ${pet.name}’s vaccines.', kind: PPNoticeKind.sky), const Gap(12)],
        if (ex != null)
          PPCard(
            color: c.skyT,
            radius: 28,
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PPIconBox(PPIcons.syringe, background: Colors.transparent, color: c.sky),
                const Spacer(),
                PPBadge(intervalLabel(ex.due.difference(ex.given).inDays), background: c.surface, color: c.ink2),
              ]),
              const SizedBox(height: 16),
              Text(dueIn! < 0 ? 'Overdue by' : 'Next dose due in', style: PPText.xs.copyWith(color: c.ink2)),
              Text.rich(TextSpan(children: [
                TextSpan(text: '${dueIn.abs()} ', style: PPText.number(64, color: dueIn < 0 ? c.sos : c.ink).copyWith(height: .95)),
                TextSpan(text: dueIn.abs() == 1 ? 'day' : 'days', style: PPText.number(26, color: dueIn < 0 ? c.sos : c.ink)),
              ])),
              Text(longDate(ex.due), style: PPText.sm.copyWith(color: c.ink2)),
              const SizedBox(height: 16),
              PPButton('Mark as given today', icon: PPIcons.check, height: 44, onTap: () {
                context.appRead.health.markVaccineGiven(ex);
                setState(() {
                  _given = ex.given;
                  _due = ex.due;
                });
                toastPP(context, '${ex.name} marked as given');
              }),
            ]),
          ),
        if (ex == null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
            child: Text('COMMON FOR ${(pet?.speciesLabel ?? 'pet').toUpperCase()}S', style: PPText.eyebrow.copyWith(color: c.muted)),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in options) PPChip(o, expand: false, selected: _name.text == o, onTap: () => setState(() => _name.text = _name.text == o ? '' : o)),
          ]),
        ],
        const FieldLabel('Vaccine'),
        KeyedSubtree(key: _nameKey, child: PPField(controller: _name, hint: 'e.g. Rabies', onChanged: (_) => setState(() {}))),
        const Gap(10),
        PPGroup(children: [
          HealthRow(
            icon: PPIcons.cal,
            chevron: true,
            title: 'Given',
            subtitle: Fmt.date(_given, withYear: true),
            onTap: () async {
              final d = await pickDate(context, _given, last: DateTime.now());
              if (d != null) setState(() => _given = d);
            },
          ),
          HealthRow(
            icon: PPIcons.cal,
            chevron: true,
            title: 'Next due',
            subtitle: '${Fmt.date(_dueOrDefault, withYear: true)}${_due == null ? ' · in 1 year' : ''}',
            onTap: () async {
              final d = await pickDate(context, _dueOrDefault, first: _given);
              if (d != null) setState(() => _due = d);
            },
          ),
        ]),
        const Gap(10),
        ToggleCard(title: 'Remind me when it\'s due', subtitle: 'Adds it to Coming up on Home', value: _remind, onChanged: (v) => setState(() => _remind = v)),
        if (ex == null) ...[
          const Gap(12),
          Text("Plain names in brackets are what the vaccine protects against, so you don't need to know the medical name.", style: PPText.xs.copyWith(color: c.muted)),
        ],
        if (ex != null && !shared) ...[
          const Gap(16),
          PPButton('Delete vaccine', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: () async {
            final ok = await confirmPP(context, title: 'Delete ${ex.name}?', confirm: 'Delete', danger: true);
            if (!ok || !context.mounted) return;
            context.appRead.health.deleteVaccine(ex.id);
            Navigator.pop(context);
          }),
        ],
      ],
    );
  }
}

/// Everyday names for vaccines, with the medical name in brackets so it still matches the paper record.
String plainVaccine(String name) => const {
      'DHPP booster': 'Main yearly shot (DHPP)',
      'Bordetella': 'Kennel cough (Bordetella)',
      'Leptospirosis': 'Dirty-water disease (Lepto)',
      'Lyme': 'Tick disease (Lyme)',
      'FVRCP': 'Cat flu shot (FVRCP)',
      'FeLV': 'Cat leukaemia (FeLV)',
      'RHDV1 & RHDV2': 'Rabbit virus (RHDV)',
      'Myxomatosis': 'Myxo (rabbit virus)',
      'Canine distemper': 'Distemper',
    }[name] ??
    name;
