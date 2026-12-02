import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../../../data/repo.dart';
import '../health_store.dart';
import '../widgets/health_widgets.dart';

const _kindLabels = {
  'walk': 'Walk',
  'food': 'Food',
  'water': 'Water',
  'play': 'Play',
  'litter': 'Clean',
  'groom': 'Groom',
  'teeth': 'Teeth',
  'med': 'Medicine',
  'other': 'Other',
};

/// Edit the daily care checklist and see the last 7 days.
class CareTasksScreen extends StatelessWidget {
  const CareTasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    if (pet == null) return const PPSubPage(title: 'Daily care', children: [PPEmpty('Add a pet first.')]);
    final h = context.app.health;
    h.syncPets(context.app.pets);
    final tasks = h.careTasks(pet.id);
    final streak = h.streak(pet.id);
    final today = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day).subtract(Duration(days: i))];
    return PPSubPage(
      title: 'Daily care',
      subtitle: 'For ${pet.name}',
      bottom: PPButton('Add a task', icon: PPIcons.plus, onTap: () => _showTaskSheet(context, pet)),
      children: [
        if (context.app.pets.pets.length > 1) const HealthPetSwitcher(),
        PPCard(
          radius: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Last 7 days', style: PPText.section.copyWith(color: c.ink))),
              if (streak > 0) PPBadge.ok(context, '$streak-day streak'),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              for (final d in days)
                Expanded(
                  child: Column(children: [
                    _DayDot(ratio: h.careRatio(pet.id, d), today: Fmt.daysUntil(d) == 0),
                    const SizedBox(height: 4),
                    Text(Fmt.weekday(d).substring(0, 1), style: PPText.text(12, weight: 700, color: c.muted)),
                  ]),
                ),
            ]),
            const SizedBox(height: 10),
            Text('A full circle means every task was done that day.', style: PPText.caption.copyWith(color: c.muted)),
          ]),
        ),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
          child: Column(children: [
            if (tasks.isEmpty) const PPEmpty('No tasks yet.'),
            for (var i = 0; i < tasks.length; i++)
              PPListRow(
                divider: i > 0,
                chevron: true,
                onTap: () => _showTaskSheet(context, pet, task: tasks[i]),
                leading: PPIconBox(tasks[i].icon, background: c.leafSoft, color: c.leaf),
                title: tasks[i].label,
                subtitle: tasks[i].time == null ? 'Any time' : fmtHm(tasks[i].time),
              ),
          ]),
        ),
        Text('Everyone in the family sees this list, so nothing is done twice or missed.', style: PPText.caption.copyWith(color: c.muted)),
        PPButton('Reset to the usual list', kind: PPButtonKind.outline, onTap: () async {
          final ok = await confirmPP(context, title: 'Reset the list?', message: 'This puts back the usual tasks for a ${pet.speciesLabel.toLowerCase()}.', confirm: 'Reset');
          if (ok && context.mounted) context.appRead.health.resetCare(pet);
        }),
      ],
    );
  }

  void _showTaskSheet(BuildContext context, Pet pet, {CareTask? task}) =>
      showPPSheet<void>(context, title: task == null ? 'New daily task' : 'Edit task', builder: (ctx) => _TaskForm(pet: pet, task: task));
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.ratio, required this.today});
  final double ratio;
  final bool today;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final full = ratio >= 1;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: full ? c.leaf : ratio > 0 ? c.leafSoft : c.ground,
        border: today ? Border.all(color: c.ink, width: 2) : null,
      ),
      alignment: Alignment.center,
      child: full ? PPIcon(PPIcons.check, size: 14, color: Colors.white) : Text(ratio > 0 ? '${(ratio * 100).round()}' : '', style: PPText.text(10, weight: 800, color: c.leaf)),
    );
  }
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({required this.pet, this.task});
  final Pet pet;
  final CareTask? task;
  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final _label = TextEditingController(text: widget.task?.label ?? '');
  late String _kind = widget.task?.kind ?? 'other';
  late String? _time = widget.task?.time ?? '12:00';

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PPField(label: 'Task', controller: _label, hint: 'e.g. Brush teeth', autofocus: widget.task == null),
      const SizedBox(height: 14),
      Text('Type', style: PPText.label.copyWith(color: c.ink)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in kCareKinds)
          PPTap(
            onTap: () => setState(() => _kind = k),
            selected: _kind == k,
            semanticLabel: _kindLabels[k],
            child: AnimatedContainer(
              duration: PPMotion.select,
              width: 68,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(color: _kind == k ? c.ink : c.soft, borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                PPIcon(careIcon(k), size: 20, color: _kind == k ? c.onInk : c.ink),
                const SizedBox(height: 4),
                Text(_kindLabels[k]!, style: PPText.text(11, weight: 700, color: _kind == k ? c.onInk : c.ink2)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 14),
      PPCard(
        color: c.soft,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
        child: PPListRow(
          divider: false,
          leading: PPIconBox(PPIcons.clock, background: c.surface, color: c.ink),
          title: 'Time',
          subtitle: _time == null ? 'Any time' : fmtHm(_time),
          onTap: () async {
            final t = await pickTime(context, _time);
            if (t != null) setState(() => _time = t);
          },
          trailing: _time == null
              ? PPIcon(PPIcons.chev, size: 18, color: c.muted)
              : PPIconButton(PPIcons.close, label: 'Any time', size: 36, iconSize: 14, background: c.surface, onTap: () => setState(() => _time = null)),
        ),
      ),
      const SizedBox(height: 18),
      PPButton(widget.task == null ? 'Add to daily care' : 'Save', onTap: () {
        final l = _label.text.trim();
        if (l.isEmpty) {
          toastPP(context, 'Add a task name');
          return;
        }
        final t = widget.task ?? CareTask(id: newId('ct'), petId: widget.pet.id, label: l);
        context.appRead.health.saveCareTask(t
          ..label = l
          ..kind = _kind
          ..time = _time);
        Navigator.pop(context);
      }),
      if (widget.task != null) ...[
        const SizedBox(height: 8),
        PPButton('Remove task', kind: PPButtonKind.danger, onTap: () {
          context.appRead.health.deleteCareTask(widget.pet.id, widget.task!.id);
          Navigator.pop(context);
        }),
      ],
    ]);
  }
}
