import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../health_store.dart';
import '../../../core/icons/line_icons.dart';

/// A new (unsaved) log for [petId] on [day], or a copy of the saved one.
DailyLog draftLog(HealthStore h, String petId, DateTime day) =>
    h.logOn(petId, day)?.copy() ?? DailyLog(id: newId('l'), petId: petId, date: DateTime(day.year, day.month, day.day));

/// Full check-in sheet: appetite, energy, mood, water, stool, vomiting, symptoms and a note.
/// Saves [draft] when the person taps Save. Returns true when saved.
Future<bool> showCheckInSheet(BuildContext context, DailyLog draft, {required String petName}) async {
  final r = await showPPSheet<bool>(
    context,
    title: Fmt.daysUntil(draft.date) == 0 ? 'How is $petName today?' : 'Check-in · ${Fmt.date(draft.date)}',
    builder: (ctx) => _CheckInForm(draft: draft),
  );
  return r ?? false;
}

class _CheckInForm extends StatefulWidget {
  const _CheckInForm({required this.draft});
  final DailyLog draft;

  @override
  State<_CheckInForm> createState() => _CheckInFormState();
}

class _CheckInFormState extends State<_CheckInForm> {
  late final _note = TextEditingController(text: widget.draft.note ?? '');

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  DailyLog get d => widget.draft;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final flags = d.flags;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CheckInRow(label: 'Appetite', options: HealthContent.appetite, selected: d.appetite, onPick: (i) => setState(() => d.appetite = d.appetite == i ? null : i)),
      CheckInRow(label: 'Energy', options: HealthContent.energy, selected: d.energy, onPick: (i) => setState(() => d.energy = d.energy == i ? null : i)),
      _KeyRow(label: 'Mood', options: HealthContent.moods, selected: d.mood, columns: 2, onPick: (k) => setState(() => d.mood = d.mood == k ? null : k)),
      _KeyRow(label: 'Water', options: HealthContent.water, selected: d.water, onPick: (k) => setState(() => d.water = d.water == k ? null : k)),
      _KeyRow(label: 'Stool', options: HealthContent.stool, selected: d.stool, columns: 3, onPick: (k) => setState(() => d.stool = d.stool == k ? null : k)),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Expanded(child: Text('Vomited', style: PPText.label.copyWith(color: c.ink))),
          PPIconButton(PPLineIcons.minus, label: 'Less', background: c.soft, onTap: d.vomit == 0 ? null : () => setState(() => d.vomit--)),
          SizedBox(width: 56, child: Text(d.vomit == 0 ? 'No' : '${d.vomit}×', textAlign: TextAlign.center, style: PPText.number(20, color: c.ink))),
          PPIconButton(PPLineIcons.plus, label: 'More', background: c.soft, onTap: d.vomit >= 9 ? null : () => setState(() => d.vomit++)),
        ]),
      ),
      Text('Anything you noticed?', style: PPText.label.copyWith(color: c.ink)),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final s in HealthContent.symptoms)
          PPChip(s, expand: false, height: 38, showCheck: true, selected: d.symptoms.contains(s), onTap: () => setState(() => d.symptoms.contains(s) ? d.symptoms.remove(s) : d.symptoms.add(s))),
      ]),
      const SizedBox(height: 14),
      PPField(label: 'Note', controller: _note, hint: 'e.g. Scratching his left ear after the walk', maxLines: 3),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: flags.isEmpty ? c.leafSoft : c.amberSoft, borderRadius: BorderRadius.circular(14)),
        child: Text(flags.isEmpty ? 'Everything looks normal so far.' : 'Worth watching: ${flags.join(' · ')}', style: PPText.text(14, weight: 700, color: flags.isEmpty ? c.leaf : c.amberText)),
      ),
      const SizedBox(height: 16),
      PPButton('Save check-in', onTap: () {
        d.note = _note.text.trim().isEmpty ? null : _note.text.trim();
        d.by = context.appRead.account.logger;
        context.appRead.health.saveLog(d);
        Navigator.pop(context, true);
        toastPP(context, 'Check-in saved');
      }),
    ]);
  }
}

/// Label + a row of equal chips picking an index.
class CheckInRow extends StatelessWidget {
  const CheckInRow({super.key, required this.label, required this.options, required this.selected, required this.onPick});
  final String label;
  final List<String> options;
  final int? selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: PPText.label.copyWith(color: context.pp.ink)),
          const SizedBox(height: 8),
          // Two per row so labels like "Very low" and "Playful" are never cut off.
          for (var r = 0; r < options.length; r += 2) ...[
            if (r > 0) const SizedBox(height: 6),
            Row(children: [
              for (var i = r; i < r + 2; i++) ...[
                if (i > r) const SizedBox(width: 6),
                Expanded(child: i < options.length ? PPChip(options[i], height: 40, selected: selected == i, onTap: () => onPick(i)) : const SizedBox.shrink()),
              ],
            ]),
          ],
        ]),
      );
}

/// Label + chips picking a key from (key, label) pairs, laid out in [columns].
class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.label, required this.options, required this.selected, required this.onPick, this.columns});
  final String label;
  final List<(String, String)> options;
  final String? selected;
  final ValueChanged<String> onPick;
  final int? columns;

  @override
  Widget build(BuildContext context) {
    final cols = columns ?? options.length;
    final rows = <List<(String, String)>>[];
    for (var i = 0; i < options.length; i += cols) {
      rows.add(options.sublist(i, (i + cols).clamp(0, options.length)));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: PPText.label.copyWith(color: context.pp.ink)),
        const SizedBox(height: 8),
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < cols; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: i < rows[r].length ? PPChip(rows[r][i].$2, height: 40, selected: selected == rows[r][i].$1, onTap: () => onPick(rows[r][i].$1)) : const SizedBox()),
            ],
          ]),
        ],
      ]),
    );
  }
}

/// Mood chips in a 2x2 grid (used by the quick check-in card).
class MoodPicker extends StatelessWidget {
  const MoodPicker({super.key, required this.selected, required this.onPick});
  final String? selected;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) => _KeyRow(label: 'Mood', options: HealthContent.moods, selected: selected, columns: 2, onPick: onPick);
}

/// Opens Ask Petlee with what the log flagged.
void openSymptomCheck(BuildContext context, DailyLog log) =>
    Navigator.pushNamed(context, Routes.chat, arguments: log.symptoms.isEmpty ? null : "Today's check-in: ${log.symptoms.join(', ').toLowerCase()}. What should I do?");
