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
      _remind = false;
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
    final ex = _existing;
    final options = HealthContent.vaccinesFor(pet?.species ?? 'dog').map(plainVaccine).toList();
    return PPSubPage(
      title: ex == null ? 'Add vaccine' : ex.name,
      subtitle: pet == null ? null : 'For ${pet.name}',
      bottom: PPButton(ex == null ? 'Add vaccine' : 'Save', onTap: _save),
      children: [
        if (ex != null)
          PPCard(
            child: Row(children: [
              PPIconBox(PPIcons.shot, background: c.leafSoft, color: c.leaf),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(dueLabel(ex.daysLeft), style: PPText.bodyStrong.copyWith(color: c.ink)),
                  Text('Next due ${Fmt.date(ex.due, withYear: true)}', style: PPText.caption.copyWith(color: c.muted)),
                ]),
              ),
              if (ex.status != 'ok')
                PPPillButton('Given today', icon: PPIcons.check, background: c.leafSoft, color: c.leaf, onTap: () {
                  context.appRead.health.markVaccineGiven(ex);
                  setState(() {
                    _given = ex.given;
                    _due = ex.due;
                  });
                  toastPP(context, 'Marked as given today');
                }),
            ]),
          ),
        if (ex == null)
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in options) PPChip(o, expand: false, height: 38, selected: _name.text == o, onTap: () => setState(() => _name.text = o)),
          ]),
        PPField(label: 'Vaccine', controller: _name, hint: 'e.g. Rabies', onChanged: (_) => setState(() {})),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(children: [
            PPListRow(
              divider: false,
              chevron: true,
              leading: PPIconBox(PPIcons.calendar, background: c.soft, color: c.ink),
              title: 'Given',
              subtitle: Fmt.date(_given, withYear: true),
              onTap: () async {
                final d = await pickDate(context, _given, last: DateTime.now());
                if (d != null) setState(() => _given = d);
              },
            ),
            PPListRow(
              chevron: true,
              leading: PPIconBox(PPIcons.calendar, background: c.soft, color: c.ink),
              title: 'Next due',
              subtitle: '${Fmt.date(_dueOrDefault, withYear: true)}${_due == null ? ' · in 1 year' : ''}',
              onTap: () async {
                final d = await pickDate(context, _dueOrDefault, first: _given);
                if (d != null) setState(() => _due = d);
              },
            ),
          ]),
        ),
        PPSwitchRow(label: 'Remind me when it\'s due', subtitle: 'Adds it to Coming up', value: _remind, onChanged: (v) => setState(() => _remind = v)),
        if (ex != null)
          PPButton('Delete vaccine', kind: PPButtonKind.danger, onTap: () async {
            final ok = await confirmPP(context, title: 'Delete ${ex.name}?', confirm: 'Delete', danger: true);
            if (!ok || !context.mounted) return;
            context.appRead.health.deleteVaccine(ex.id);
            Navigator.pop(context);
          }),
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
