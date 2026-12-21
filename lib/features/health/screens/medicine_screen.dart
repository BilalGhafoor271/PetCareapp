import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../health_store.dart';
import '../widgets/health_widgets.dart';

/// Add or edit a medicine course (args: String? medicineId). Name and schedule only: no dose advice.
class MedicineScreen extends StatefulWidget {
  const MedicineScreen({super.key});
  @override
  State<MedicineScreen> createState() => _MedicineScreenState();
}

class _MedicineScreenState extends State<MedicineScreen> {
  Medicine? _existing;
  bool _init = false;
  final _name = TextEditingController();
  final _supply = TextEditingController();
  final _notes = TextEditingController();
  String _freq = 'daily';
  List<String> _times = ['08:00'];
  bool _withFood = false;
  DateTime _start = DateTime.now();
  DateTime? _end;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final id = ModalRoute.of(context)?.settings.arguments as String?;
    final m = context.appRead.health.medicineById(id);
    if (m != null) {
      _existing = m;
      _name.text = m.name;
      _supply.text = m.supply?.toString() ?? '';
      _notes.text = m.notes;
      _freq = m.frequency;
      _times = List.of(m.times);
      _withFood = m.withFood;
      _start = m.start;
      _end = m.end;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _supply.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toastPP(context, 'Add the medicine name');
      return;
    }
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    final m = _existing ?? Medicine(id: newId('m'), petId: pet.id, name: name, start: _start);
    m
      ..name = name
      ..frequency = _freq
      ..times = _freq == 'daily' ? (List.of(_times)..sort()) : [_times.first]
      ..withFood = _withFood
      ..start = _start
      ..end = _end
      ..supply = int.tryParse(_supply.text.trim())
      ..notes = _notes.text.trim();
    app.health.saveMedicine(m);
    Navigator.pop(context);
    toastPP(context, _existing == null ? 'Medicine added' : 'Saved');
  }

  Future<void> _delete() async {
    final m = _existing;
    if (m == null) return;
    final ok = await confirmPP(context, title: 'Delete ${m.name}?', message: 'Its history will be removed too.', confirm: 'Delete', danger: true);
    if (!ok || !mounted) return;
    context.appRead.health.deleteMedicine(m.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    final shared = pet?.isShared ?? false;
    final ex = _existing;
    final every = switch (_freq) { 'weekly' => 'Every week', 'monthly' => 'Every month', _ => 'Every day' };
    String? left;
    if (ex != null) {
      final parts = <String>[];
      if (ex.supply != null) {
        parts.add('${ex.supply} ${ex.supply == 1 ? 'tablet' : 'tablets'} left');
        final perDay = ex.frequency == 'daily' ? ex.times.length : 0;
        if (perDay > 0 && ex.supply! > 0) parts.add('runs out around ${Fmt.date(DateTime.now().add(Duration(days: ex.supply! ~/ perDay)))}');
      } else {
        parts.add(ex.scheduleLabel);
        if (ex.end != null) parts.add('until ${Fmt.date(ex.end!)}');
      }
      left = parts.join(' · ');
    }
    return PPSubPage(
      title: ex == null ? 'Add medicine' : 'Edit medicine',
      subtitle: pet == null ? null : 'For ${pet.name}',
      gap: 0,
      bottom: shared ? null : PPButton(ex == null ? 'Add medicine' : 'Save', onTap: _save),
      children: [
        if (shared) ...[PPNotice('Only ${pet!.sharedBy} can change ${pet.name}’s medicines. You can give doses from the Health tab.', kind: PPNoticeKind.sky), const Gap(12)],
        if (ex != null)
          PPCard(
            color: c.clayT,
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              PPIconBox(PPIcons.pill, background: Colors.transparent, color: c.clay),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(ex.name, style: PPText.h4.copyWith(color: c.ink)),
                  const SizedBox(height: 4),
                  Text(left!, style: PPText.xs.copyWith(color: c.ink2)),
                ]),
              ),
            ]),
          ),
        const FieldLabel('Medicine name'),
        PPField(controller: _name, hint: 'e.g. Flea tablet', autofocus: ex == null, textInputAction: TextInputAction.next),
        const FieldLabel('How often'),
        PPSegmented<String>(
          options: const [('daily', 'Daily'), ('weekly', 'Weekly'), ('monthly', 'Monthly'), ('asNeeded', 'If needed')],
          value: _freq,
          onChanged: (v) => setState(() => _freq = v),
        ),
        if (_freq != 'asNeeded') ...[
          const Gap(10),
          PPGroup(children: [
            for (var i = 0; i < (_freq == 'daily' ? _times.length : 1); i++)
              HealthRow(
                icon: PPIcons.clock,
                title: fmtHm(_times[i]),
                subtitle: every,
                onTap: () async {
                  final t = await pickTime(context, _times[i]);
                  if (t != null) setState(() => _times[i] = t);
                },
                trailing: _freq == 'daily' && _times.length > 1
                    ? PPIconButton(PPIcons.x, label: 'Remove time', size: 30, iconSize: 14, onTap: () => setState(() => _times.removeAt(i)))
                    : PPIcon(PPIcons.edit, size: 18, color: c.muted),
              ),
            if (_freq == 'daily' && _times.length < 4)
              PPTap(
                onTap: () => setState(() => _times.add(_times.length == 1 ? '20:00' : '14:00')),
                semanticLabel: 'Add another time',
                child: SizedBox(
                  height: 60,
                  child: Row(children: [
                    PPIcon(PPIcons.plus, size: 18, color: c.ink2),
                    const SizedBox(width: 8),
                    Text('Add another time', style: PPText.text(14, weight: 600, color: c.ink2)),
                  ]),
                ),
              ),
          ]),
        ],
        const Gap(10),
        ToggleCard(title: 'Give with food', subtitle: 'Shown with the schedule on the Health tab', value: _withFood, onChanged: (v) => setState(() => _withFood = v)),
        const Gap(10),
        PPGroup(children: [
          HealthRow(
            icon: PPIcons.cal,
            title: 'Start',
            subtitle: Fmt.date(_start, withYear: true),
            chevron: true,
            onTap: () async {
              final d = await pickDate(context, _start);
              if (d != null) setState(() => _start = d);
            },
          ),
          HealthRow(
            icon: PPIcons.cal,
            title: 'End',
            subtitle: _end == null ? 'Ongoing' : Fmt.date(_end!, withYear: true),
            chevron: _end == null,
            onTap: () async {
              final d = await pickDate(context, _end ?? _start.add(const Duration(days: 14)), first: _start);
              if (d != null) setState(() => _end = d);
            },
            trailing: _end == null ? null : PPIconButton(PPIcons.x, label: 'No end date', size: 30, iconSize: 14, onTap: () => setState(() => _end = null)),
          ),
        ]),
        const FieldLabel('Tablets or doses left', optional: 'Optional'),
        PPField(controller: _supply, hint: 'e.g. 30', suffix: 'tablets', keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
        const FieldLabel('Notes', optional: 'Optional'),
        PPField(controller: _notes, hint: 'What it was for and how it worked, e.g. For itchy ears, cleared up in 5 days', maxLines: 4),
        if (ex != null && !shared) ...[
          const Gap(16),
          PPButton('Delete medicine', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: _delete),
        ],
      ],
    );
  }
}
