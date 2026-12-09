import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../../../data/repo.dart';
import '../health_store.dart';
import '../widgets/health_widgets.dart';

/// All reminders for the active pet: overdue, coming up and done.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pet = healthPet(context);
    if (pet == null) return const PPSubPage(title: 'Reminders', children: [PPEmpty('Add a pet first.')]);
    final h = context.app.health;
    final open = h.remindersFor(pet.id);
    final overdue = open.where((r) => r.overdue).toList();
    final soon = open.where((r) => !r.overdue).toList();
    final done = h.remindersFor(pet.id, archived: true);

    Widget label(String t, double top, {Color? color}) => Padding(
          padding: EdgeInsets.fromLTRB(2, top, 2, 10),
          child: Text(t, style: PPText.eyebrow.copyWith(color: color ?? c.muted)),
        );
    Widget group(List<Reminder> list, {bool warn = false}) => Container(
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: warn ? c.amberT : c.line, width: warn ? 2 : 1)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) Padding(padding: const EdgeInsets.only(left: 56 + 14, right: 14), child: Container(height: 1, color: c.line)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: ReminderRow(reminder: list[i])),
            ],
          ]),
        );

    return PPSubPage(
      title: 'Reminders',
      subtitle: 'For ${pet.name}',
      gap: 0,
      bottom: PPButton('Add reminder', icon: PPIcons.plus, onTap: () => showReminderSheet(context, pet: pet)),
      children: [
        if (context.app.pets.pets.length > 1) const HealthPetSwitcher(),
        if (open.isEmpty) ...[const Gap(16), PPCard(child: PPEmpty('Nothing coming up for ${pet.name}. Add check-ups, boosters and treatments so you never miss one.'))],
        if (overdue.isNotEmpty) ...[label('OVERDUE', 18, color: c.amber), group(overdue, warn: true)],
        if (soon.isNotEmpty) ...[label('COMING UP', overdue.isEmpty ? 18 : 22), group(soon)],
        if (done.isNotEmpty) ...[
          label('DONE', 22),
          PPGroup(children: [
            for (final r in done)
              HealthRow(
                icon: PPIcons.check,
                iconColor: c.moss,
                chevron: true,
                onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: r.id),
                title: r.title,
                subtitle: r.history.isEmpty ? 'Done' : 'Done ${Fmt.date(r.history.first)}',
              ),
          ]),
        ],
        const Gap(16),
        Text('Reminders pop up on this phone even when Petlee is closed.', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
      ],
    );
  }
}

/// Reminder row (design): date block, title + "In 3 days · every month", and a "Done" chip.
/// Tapping the text opens the detail.
class ReminderRow extends StatelessWidget {
  const ReminderRow({super.key, required this.reminder});
  final Reminder reminder;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final r = reminder;
    final d = r.daysLeft;
    return HealthRow(
      leading: SizedBox(
        width: 44,
        child: Column(children: [
          Text(Fmt.monthName(r.due.month).toUpperCase(), style: PPText.text(11, weight: 700, color: d < 0 ? c.amber : c.muted)),
          Text('${r.due.day}', style: PPText.number(22, color: c.ink).copyWith(height: 1)),
        ]),
      ),
      onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: r.id),
      title: r.title,
      subtitle: '${dueLabel(d)}${r.every > 0 ? ' · ${everyShort(r.every)}' : ''}',
      trailing: PPTap(
        semanticLabel: '${r.title}: done',
        onTap: () {
          context.appRead.health.markReminderDone(r, by: context.appRead.account.logger);
          toastPP(context, r.every > 0 ? '${r.title} done · next on ${Fmt.date(r.due)}' : '${r.title} marked done');
        },
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            PPIcon(PPIcons.check, size: 14, color: c.ink),
            const SizedBox(width: 6),
            Text('Done', style: PPText.text(12.5, weight: 600, color: c.ink)),
          ]),
        ),
      ),
    );
  }
}

/// Add (or edit, with [reminder]) a reminder in a sheet with the preset chips.
Future<void> showReminderSheet(BuildContext context, {required Pet pet, Reminder? reminder}) =>
    showPPSheet<void>(context, title: reminder == null ? 'New reminder for ${pet.name}' : 'Edit reminder', builder: (ctx) => _ReminderForm(pet: pet, reminder: reminder));

class _ReminderForm extends StatefulWidget {
  const _ReminderForm({required this.pet, this.reminder});
  final Pet pet;
  final Reminder? reminder;
  @override
  State<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<_ReminderForm> {
  late final _title = TextEditingController(text: widget.reminder?.title ?? '');
  late DateTime _due = widget.reminder?.due ?? DateTime.now().add(const Duration(days: 7));
  late int _every = widget.reminder?.every ?? 0;

  static const _repeats = [0, 1, 7, 14, 30, 90, 180, 365];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final repeats = _repeats.contains(_every) ? _repeats : [..._repeats, _every];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.reminder == null) ...[
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in HealthContent.reminderPresets)
            PPChip(p.$1, expand: false, height: 38, selected: _title.text == p.$1, onTap: () => setState(() {
                  _title.text = p.$1;
                  _every = p.$2;
                })),
        ]),
        const SizedBox(height: 14),
      ],
      PPField(label: 'What', controller: _title, hint: 'e.g. Rabies booster', onChanged: (_) => setState(() {})),
      const SizedBox(height: 14),
      PPCard(
        color: c.soft,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
        child: PPListRow(
          divider: false,
          chevron: true,
          leading: PPIconBox(PPIcons.calendar, background: c.surface, color: c.ink),
          title: 'Next due',
          subtitle: Fmt.dayLabel(_due),
          onTap: () async {
            final d = await pickDate(context, _due, first: DateTime.now().subtract(const Duration(days: 365)));
            if (d != null) setState(() => _due = d);
          },
        ),
      ),
      const SizedBox(height: 14),
      Text('Repeats', style: PPText.label.copyWith(color: c.ink)),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final n in repeats) PPChip(everyLabel(n), expand: false, height: 38, selected: _every == n, onTap: () => setState(() => _every = n)),
      ]),
      const SizedBox(height: 18),
      PPButton(widget.reminder == null ? 'Add reminder' : 'Save', onTap: () {
        final t = _title.text.trim();
        if (t.isEmpty) {
          toastPP(context, 'Add a title');
          return;
        }
        final h = context.appRead.health;
        final r = widget.reminder ?? Reminder(id: newId('r'), petId: widget.pet.id, title: t, due: _due);
        r
          ..title = t
          ..due = DateTime(_due.year, _due.month, _due.day)
          ..every = _every;
        h.saveReminder(r);
        Navigator.pop(context);
        toastPP(context, widget.reminder == null ? 'Reminder added' : 'Saved');
      }),
    ]);
  }
}

// ============================================================================ detail

/// Reminder detail (args: String reminderId): what it is, why it matters, mark done, snooze.
class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});
  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen> {
  TextEditingController? _notes;
  bool _dirty = false;

  @override
  void dispose() {
    _notes?.dispose();
    super.dispose();
  }

  String _cost(BuildContext context, List<num> cost) {
    final region = context.app.region;
    num loc(num v) {
      final x = v * region.factor;
      return (x / region.step).round() * region.step;
    }

    return '${Fmt.money(loc(cost[0]), region.currency, whole: true)} – ${Fmt.money(loc(cost[1]), region.currency, whole: true)}';
  }

  List<String> _personal(HealthStore h, Reminder r, Pet p, String unit) {
    final l = <String>[];
    final t = r.title.toLowerCase();
    if (RegExp(r'flea|tick').hasMatch(t) && RegExp(r'allerg|skin|itch').hasMatch('${p.conditions} ${p.allergies}'.toLowerCase())) {
      l.add('${p.name} has sensitive skin. Even one flea bite can set off itching, so keep this on time.');
    }
    if (RegExp(r'check-?up|vaccin|booster|rabies|dhpp|bordetella').hasMatch(t)) {
      final due = h.vaccinesFor(p.id).where((v) => v.due.difference(r.due).inDays.abs() <= 45 && !r.title.toLowerCase().startsWith(v.name.toLowerCase())).toList();
      if (due.isNotEmpty) l.add('Also due around then: ${due.map((v) => '${v.name} (${Fmt.date(v.due)})').join(', ')}. Ask to do them in the same visit.');
    }
    if (RegExp(r'check-?up|annual').hasMatch(t)) {
      final flags = h.logs(p.id).take(7).expand((x) => x.flags).toSet();
      if (flags.isNotEmpty) l.add('Mention at the visit: ${flags.take(4).join(', ').toLowerCase()}.');
    }
    final kg = h.latestWeight(p.id) ?? p.weightKg;
    if (RegExp(r'worm|flea|tick|heartworm').hasMatch(t) && kg != null) l.add('Products are sized by weight. ${p.name} weighs ${Fmt.weight(kg, unit)}.');
    return l;
  }

  void _snooze(BuildContext context, Reminder r) {
    showPPSheet<void>(context, title: 'Snooze', builder: (ctx) {
      Widget b(int n, String l) => Expanded(
            child: PPButton(l, kind: PPButtonKind.secondary, height: 52, onTap: () {
              context.appRead.health.snoozeReminder(r, n);
              Navigator.pop(ctx);
              toastPP(context, 'Moved to ${Fmt.date(r.due)}');
            }),
          );
      return Row(children: [b(1, '1 day'), const SizedBox(width: 8), b(3, '3 days'), const SizedBox(width: 8), b(7, '1 week')]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final h = app.health;
    final r = h.reminderById(ModalRoute.of(context)?.settings.arguments as String?);
    if (r == null) return const PPSubPage(title: 'Reminder', children: [PPCard(child: PPEmpty('This reminder was deleted.'))]);
    final pet = app.pets.byId(r.petId) ?? app.pets.active!;
    final info = RemInfo.forTitle(r.title);
    _notes ??= TextEditingController(text: r.notes);
    final d = r.daysLeft;
    final personal = _personal(h, r, pet, app.account.weightUnit);
    final status = r.archived
        ? PPBadge.ok(context, 'Done')
        : d < 0
            ? PPBadge.warn(context, dueLabel(d))
            : d <= 7
                ? PPBadge.warn(context, dueLabel(d))
                : PPBadge.plain(context, dueLabel(d));

    Widget kv(String k, String v, {bool first = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.line))),
          child: Row(children: [
            Text(k, style: PPText.text(14, color: c.muted)),
            const SizedBox(width: 12),
            Expanded(child: Text(v, textAlign: TextAlign.right, style: PPText.text(14, weight: 600, color: c.ink))),
          ]),
        );
    Widget steps(String title, List<String> items) => items.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: PPText.h4.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(8)),
                      child: Text('${i + 1}', style: PPText.text(12, weight: 700, color: c.ink)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(items[i], style: PPText.text(14, height: 21, color: c.ink2))),
                  ]),
                ),
            ]),
          );
    Widget bullets(List<String> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final s in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: PPIcon(PPIcons.check, size: 16, color: c.moss)),
                const SizedBox(width: 8),
                Expanded(child: Text(s, style: PPText.text(14, height: 21, color: c.ink2))),
              ]),
            ),
        ]);
    final t = r.title.trim();
    final about = 'About ${RegExp(r'(s|ing|ion)$', caseSensitive: false).hasMatch(t) ? t.toLowerCase() : '${t.toLowerCase()}s'}';

    final aiAction = switch (info.act) {
      'book' => ('Ask AI how to get ready', () => Navigator.pushNamed(context, Routes.chat, arguments: 'How should I prepare ${pet.name} for: ${r.title}?')),
      'ask' => ('Ask AI which product suits ${pet.name}', () => Navigator.pushNamed(context, Routes.chat, arguments: 'Which ${r.title.toLowerCase()} product suits ${pet.name}, and how often?')),
      _ => null,
    };

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (_dirty) {
          r.notes = _notes!.text.trim();
          context.appRead.health.save();
        }
      },
      child: PPSubPage(
        title: 'Reminder',
        subtitle: 'For ${pet.name}',
        gap: 0,
        trailing: PPIconButton(PPIcons.edit, label: 'Edit reminder', background: Colors.transparent, onTap: () => showReminderSheet(context, pet: pet, reminder: r)),
        children: [
          PPCard(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                SizedBox(width: 48, height: 48, child: Center(child: PPIcon(reminderIcon(r), size: 26, color: d < 0 || d <= 7 ? c.amber : c.ink))),
                const SizedBox(width: 12),
                Expanded(child: Text(r.title, style: PPText.d3.copyWith(color: c.ink))),
                const SizedBox(width: 8),
                status,
              ]),
              const SizedBox(height: 12),
              kv('Next due', '${Fmt.weekday(r.due)}, ${Fmt.date(r.due, withYear: true)}', first: true),
              kv('Repeats', r.every > 365 && r.every % 365 == 0 ? 'Every ${r.every ~/ 365} years' : everyLabel(r.every)),
              kv('Last done', r.history.isEmpty ? 'Not recorded yet' : Fmt.date(r.history.first, withYear: true)),
            ]),
          ),
          if (!r.archived) ...[
            const Gap(10),
            Row(children: [
              Expanded(
                child: PPButton('Mark as done', icon: PPIcons.check, onTap: () {
                  context.appRead.health.markReminderDone(r);
                  toastPP(context, r.every > 0 ? '${r.title} done · next on ${Fmt.date(r.due)}' : 'Done');
                  if (r.archived) Navigator.pop(context);
                }),
              ),
              const SizedBox(width: 10),
              PPButton('Snooze', kind: PPButtonKind.outline, expand: false, icon: PPIcons.snooze, onTap: () => _snooze(context, r)),
            ]),
          ],
          HealthSection(about),
          PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: 'What it is. ', style: PPText.sm.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                TextSpan(text: info.what, style: PPText.sm.copyWith(color: c.ink2)),
              ])),
              const SizedBox(height: 8),
              Text.rich(TextSpan(children: [
                TextSpan(text: 'Why it matters. ', style: PPText.sm.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                TextSpan(text: info.why, style: PPText.sm.copyWith(color: c.ink2)),
              ])),
              steps(info.act == 'book' ? 'What happens' : 'How to do it', info.steps),
              steps('What to bring', info.bring),
              if (info.cost != null && info.cost!.length >= 2) ...[
                Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Container(height: 1, color: c.line)),
                Row(children: [
                  Expanded(child: Text('Typical cost', style: PPText.text(14, color: c.muted))),
                  Text(_cost(context, info.cost!), style: PPText.text(14, weight: 600, color: c.ink)),
                ]),
              ],
            ]),
          ),
          const FieldLabel('Notes'),
          PPField(controller: _notes, hint: 'e.g. Ask about the small lump on his side', maxLines: 4, onChanged: (_) => _dirty = true),
          if (personal.isNotEmpty) ...[
            HealthSection('For ${pet.name}'),
            PPCard(child: bullets(personal)),
          ],
          if (aiAction != null) ...[const Gap(16), PPButton(aiAction.$1, kind: PPButtonKind.ai, icon: PPIcons.ask, height: 48, onTap: aiAction.$2)],
          if (r.history.isNotEmpty) ...[
            const HealthSection('History'),
            PPGroup(children: [
              for (final when in r.history) HealthRow(icon: PPIcons.check, iconColor: c.moss, title: 'Done ${Fmt.date(when, withYear: true)}'),
            ]),
          ],
          const Gap(16),
          PPButton('Delete reminder', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: () async {
            final ok = await confirmPP(context, title: 'Delete "${r.title}"?', confirm: 'Delete', danger: true);
            if (!ok || !context.mounted) return;
            _dirty = false;
            context.appRead.health.deleteReminder(r.id);
            Navigator.pop(context);
          }),
          const Gap(12),
          Text('General guidance, not a diagnosis. Costs are typical ranges and differ by area.', style: PPText.xs.copyWith(color: c.muted)),
        ],
      ),
    );
  }
}
