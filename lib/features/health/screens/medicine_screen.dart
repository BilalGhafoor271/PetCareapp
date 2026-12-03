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
    return PPSubPage(
      title: _existing == null ? 'Add medicine' : 'Edit medicine',
      subtitle: pet == null ? null : 'For ${pet.name}',
      bottom: PPButton(_existing == null ? 'Add medicine' : 'Save', onTap: _save),
      children: [
        PPField(label: 'Medicine name', controller: _name, hint: 'e.g. Flea tablet', autofocus: _existing == null, textInputAction: TextInputAction.next),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('How often', style: PPText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          PPSegmented<String>(
            fontSize: 14,
            options: const [('daily', 'Daily'), ('weekly', 'Weekly'), ('monthly', 'Monthly'), ('asNeeded', 'If needed')],
            value: _freq,
            onChanged: (v) => setState(() => _freq = v),
          ),
        ]),
        if (_freq != 'asNeeded')
          PPCard(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < (_freq == 'daily' ? _times.length : 1); i++)
                PPListRow(
                  divider: i > 0,
                  leading: PPIconBox(PPIcons.clock, background: c.soft, color: c.ink),
                  title: _freq == 'daily' && _times.length > 1 ? 'Time ${i + 1}' : 'Time',
                  subtitle: fmtHm(_times[i]),
                  onTap: () async {
                    final t = await pickTime(context, _times[i]);
                    if (t != null) setState(() => _times[i] = t);
                  },
                  trailing: _freq == 'daily' && _times.length > 1
                      ? PPIconButton(PPIcons.close, label: 'Remove time', size: 36, iconSize: 14, background: c.soft, onTap: () => setState(() => _times.removeAt(i)))
                      : PPIcon(PPIcons.edit, size: 18, color: c.muted),
                ),
              if (_freq == 'daily' && _times.length < 4)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Align(alignment: Alignment.centerLeft, child: PPPillButton('Add a time', icon: PPIcons.plus, onTap: () => setState(() => _times.add(_times.length == 1 ? '20:00' : '14:00')))),
                ),
            ]),
          ),
        PPSwitchRow(label: 'Give with food', value: _withFood, onChanged: (v) => setState(() => _withFood = v)),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(children: [
            PPListRow(
              divider: false,
              leading: PPIconBox(PPIcons.calendar, background: c.soft, color: c.ink),
              title: 'Start',
              subtitle: Fmt.date(_start, withYear: true),
              chevron: true,
              onTap: () async {
                final d = await pickDate(context, _start);
                if (d != null) setState(() => _start = d);
              },
            ),
            PPListRow(
              leading: PPIconBox(PPIcons.calendar, background: c.soft, color: c.ink),
              title: 'End',
              subtitle: _end == null ? 'Ongoing' : Fmt.date(_end!, withYear: true),
              onTap: () async {
                final d = await pickDate(context, _end ?? _start.add(const Duration(days: 14)), first: _start);
                if (d != null) setState(() => _end = d);
              },
              trailing: _end == null
                  ? PPIcon(PPIcons.chev, size: 18, color: c.muted)
                  : PPIconButton(PPIcons.close, label: 'No end date', size: 36, iconSize: 14, background: c.soft, onTap: () => setState(() => _end = null)),
            ),
          ]),
        ),
        PPField(label: 'Tablets or doses left (optional)', controller: _supply, hint: 'e.g. 30', keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly]),
        PPField(label: 'Notes (optional)', controller: _notes, hint: 'e.g. Hide it in a treat', maxLines: 2),
        Text('Follow the label for how much to give.', style: PPText.caption.copyWith(color: c.muted)),
        if (_existing != null) PPButton('Delete medicine', kind: PPButtonKind.danger, onTap: _delete),
      ],
    );
  }
}
