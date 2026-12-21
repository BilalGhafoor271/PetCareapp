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

/// Daily care: the last 7 days as capsules (one segment per task) and the usual list, which can be
/// dragged into order, edited, or reset to the species defaults.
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
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day).subtract(Duration(days: i))];
    final n = tasks.length;
    final doneByDay = [for (final d in days) (h.careRatio(pet.id, d) * n).round()];
    final total = doneByDay.fold<int>(0, (a, b) => a + b);
    return PPSubPage(
      title: 'Daily care',
      subtitle: 'For ${pet.name}',
      gap: 0,
      bottom: pet.isShared ? null : PPButton('Add a task', icon: PPIcons.plus, onTap: () => _showTaskSheet(context, pet)),
      children: [
        if (context.app.pets.pets.length > 1) ...[const HealthPetSwitcher(), const Gap(6)],
        const Gap(10),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Last 7 days', style: PPText.h3.copyWith(color: c.ink)),
                  const SizedBox(height: 4),
                  Text('$total of ${n * 7} tasks done', style: PPText.xs.copyWith(color: c.muted)),
                ]),
              ),
              if (streak > 0) PPBadge('$streak-day streak', icon: PPIcons.check, background: c.mossT, color: c.moss),
            ]),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Semantics(
                  label: '${Fmt.weekday(days[i])}: ${doneByDay[i]} of $n done',
                  child: Column(children: [
                    _Capsule(segments: n.clamp(1, 8), done: n == 0 ? 0 : (doneByDay[i] * n.clamp(1, 8) / n).round(), today: i == 6),
                    const SizedBox(height: 7),
                    Text(Fmt.weekday(days[i]).substring(0, 1), style: PPText.text(12, weight: 700, color: i == 6 ? c.ink : c.muted)),
                    const SizedBox(height: 1),
                    Text('${days[i].day}', style: PPText.number(11, color: c.muted)),
                  ]),
                ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 6, children: [
              LegendDot(color: c.moss, label: 'Done'),
              LegendDot(color: PPColors.yolk, label: 'Done today'),
              LegendDot(color: c.soft, label: 'Still to do'),
            ]),
          ]),
        ),
        HealthSection('The usual list', note: tasks.length > 1 ? 'Drag to reorder' : null),
        if (tasks.isEmpty)
          const PPCard(child: PPEmpty('No tasks yet.'))
        else
          Container(
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.line)),
            clipBehavior: Clip.antiAlias,
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: tasks.length,
              proxyDecorator: (child, _, _) => Material(color: c.surface, elevation: 4, borderRadius: BorderRadius.circular(16), child: child),
              onReorderItem: (from, to) => context.appRead.health.reorderCare(pet.id, from, to),
              itemBuilder: (context, i) {
                final t = tasks[i];
                return Container(
                  key: ValueKey(t.id),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Stack(children: [
                    HealthRow(
                      icon: t.icon,
                      title: t.label,
                      subtitle: t.time == null ? 'Any time' : fmtHm(t.time),
                      onTap: pet.isShared ? null : () => _showTaskSheet(context, pet, task: t),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: Semantics(
                          label: 'Drag to reorder ${t.label}',
                          child: SizedBox(width: 36, height: 44, child: Center(child: CustomPaint(size: const Size(18, 18), painter: _GripPainter(c.muted)))),
                        ),
                      ),
                    ),
                    if (i > 0) Positioned(top: 0, left: 42, right: 0, child: Container(height: 1, color: c.line)),
                  ]),
                );
              },
            ),
          ),
        const Gap(12),
        Text('Everyone in the family sees this list, so nothing is done twice or missed.', style: PPText.xs.copyWith(color: c.muted)),
        const Gap(12),
        if (!pet.isShared) PPButton('Reset to the usual list', kind: PPButtonKind.outline, height: 44, onTap: () async {
          final ok = await confirmPP(context, title: 'Reset the list?', message: 'This puts back the usual tasks for a ${pet.speciesLabel.toLowerCase()}.', confirm: 'Reset');
          if (ok && context.mounted) {
            context.appRead.health.resetCare(pet);
            toastPP(context, 'List reset');
          }
        }),
      ],
    );
  }

  void _showTaskSheet(BuildContext context, Pet pet, {CareTask? task}) =>
      showPPSheet<void>(context, title: task == null ? 'New daily task' : 'Edit task', builder: (ctx) => _TaskForm(pet: pet, task: task));
}

/// Weekly care capsule (design `.wk .cap`): segments fill from the bottom; today has an ink ring and yolk segments.
class _Capsule extends StatelessWidget {
  const _Capsule({required this.segments, required this.done, required this.today});
  final int segments, done;
  final bool today;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      width: 34,
      height: 92,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: today ? c.surface : c.soft,
        borderRadius: BorderRadius.circular(17),
        border: today ? Border.all(color: c.ink, width: 2) : null,
      ),
      child: Column(verticalDirection: VerticalDirection.up, children: [
        for (var j = 0; j < segments; j++) ...[
          if (j > 0) const SizedBox(height: 3),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                color: j < done ? (today ? PPColors.yolk : c.moss) : (today ? c.soft : Colors.transparent),
                borderRadius: BorderRadius.circular(10),
                border: today && j < done ? Border.all(color: const Color(0x401F1B16), width: 1.5) : null,
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Six-dot drag grip.
class _GripPainter extends CustomPainter {
  _GripPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final s = size.width / 24;
    for (final x in [9.0, 15.0]) {
      for (final y in [6.0, 12.0, 18.0]) {
        canvas.drawCircle(Offset(x * s, y * s), 1.6 * s, p);
      }
    }
  }

  @override
  bool shouldRepaint(_GripPainter o) => o.color != color;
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
