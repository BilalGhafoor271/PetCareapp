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

    Widget group(String title, List<Reminder> list) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(bottom: 8), child: PPGroupLabel(title)),
          PPCard(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
            child: Column(children: [for (var i = 0; i < list.length; i++) ReminderRow(reminder: list[i], divider: i > 0)]),
          ),
        ]);

    return PPSubPage(
      title: 'Reminders',
      subtitle: 'For ${pet.name}',
      bottom: PPButton('Add reminder', icon: PPIcons.plus, onTap: () => showReminderSheet(context, pet: pet)),
      children: [
        if (context.app.pets.pets.length > 1) const HealthPetSwitcher(),
        if (open.isEmpty) PPCard(child: PPEmpty('Nothing coming up for ${pet.name}. Add check-ups, boosters and treatments so you never miss one.')),
        if (overdue.isNotEmpty) group('Overdue', overdue),
        if (soon.isNotEmpty) group('Coming up', soon),
        if (done.isNotEmpty)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(padding: EdgeInsets.only(bottom: 8), child: PPGroupLabel('Done')),
            PPCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(children: [
                for (var i = 0; i < done.length; i++)
                  PPListRow(
                    divider: i > 0,
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: done[i].id),
                    leading: PPIconBox(PPIcons.check, background: c.leafSoft, color: c.leaf),
                    title: done[i].title,
                    subtitle: done[i].history.isEmpty ? 'Done' : 'Done ${Fmt.date(done[i].history.first)}',
                  ),
              ]),
            ),
          ]),
      ],
    );
  }
}

/// Reminder row with a quick "Done" pill; tapping the row opens the detail.
class ReminderRow extends StatelessWidget {
  const ReminderRow({super.key, required this.reminder, this.divider = true});
  final Reminder reminder;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final r = reminder;
    final d = r.daysLeft;
    return PPListRow(
      divider: divider,
      onTap: () => Navigator.pushNamed(context, Routes.reminder, arguments: r.id),
      leading: PPIconBox(r.icon, background: d < 0 ? c.redSoft : c.amberSoft, color: d < 0 ? c.redText : c.amberText),
      title: r.title,
      subtitle: '${dueLabel(d)} · ${Fmt.date(r.due)}${r.every > 0 ? ' · ${everyLabel(r.every).toLowerCase()}' : ''}',
      trailing: PPPillButton('Done', onTap: () {
        context.appRead.health.markReminderDone(r);
        toastPP(context, r.every > 0 ? 'Done. Next one: ${Fmt.date(r.due)}' : 'Done');
      }),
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
            ? PPBadge.urgent(context, dueLabel(d))
            : d <= 7
                ? PPBadge.warn(context, dueLabel(d))
                : PPBadge(dueLabel(d), background: c.ground, color: c.ink2);

    Widget kv(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Text(k, style: PPText.text(15, weight: 600, color: c.muted))),
            Flexible(child: Text(v, textAlign: TextAlign.right, style: PPText.text(15, weight: 700, color: c.ink))),
          ]),
        );
    Widget bullets(String title, List<String> items) => items.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.only(top: title.isEmpty ? 0 : 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title.isNotEmpty) ...[Text(title, style: PPText.label.copyWith(color: c.ink)), const SizedBox(height: 6)],
              for (final s in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 3), child: PPIcon(PPIcons.check, size: 14, color: c.leaf)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(s, style: PPText.text(15, color: c.ink2))),
                  ]),
                ),
            ]),
          );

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
        trailing: PPIconButton(PPIcons.edit, label: 'Edit reminder', square: true, background: Colors.transparent, onTap: () => showReminderSheet(context, pet: pet, reminder: r)),
        children: [
          PPCard(
            radius: 24,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                PPIconBox(r.icon, background: c.amberSoft, color: c.amberText, size: 48, iconSize: 24, radius: 15),
                const SizedBox(width: 12),
                Expanded(child: Text(r.title, style: PPText.section.copyWith(color: c.ink))),
                const SizedBox(width: 8),
                status,
              ]),
              const SizedBox(height: 8),
              kv('Next due', '${Fmt.weekday(r.due)}, ${Fmt.date(r.due, withYear: true)}'),
              kv('Repeats', everyLabel(r.every)),
              kv('Last done', r.history.isEmpty ? 'Not recorded yet' : Fmt.date(r.history.first, withYear: true)),
            ]),
          ),
          if (!r.archived)
            Row(children: [
              Expanded(
                flex: 3,
                child: PPButton('Mark as done', icon: PPIcons.check, onTap: () {
                  context.appRead.health.markReminderDone(r);
                  toastPP(context, r.every > 0 ? 'Done. Next one: ${Fmt.date(r.due)}' : 'Done');
                  if (r.archived) Navigator.pop(context);
                }),
              ),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: PPButton('Snooze', kind: PPButtonKind.secondary, icon: PPIcons.alarm, onTap: () => _snooze(context, r))),
            ]),
          const PPSectionHeader('About this'),
          PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: 'What it is. ', style: PPText.text(15, weight: 800, color: c.ink)),
                TextSpan(text: info.what, style: PPText.text(15, color: c.ink2)),
              ])),
              const SizedBox(height: 8),
              Text.rich(TextSpan(children: [
                TextSpan(text: 'Why it matters. ', style: PPText.text(15, weight: 800, color: c.ink)),
                TextSpan(text: info.why, style: PPText.text(15, color: c.ink2)),
              ])),
              bullets('What happens', info.steps),
              bullets('What to bring', info.bring),
              if (info.cost != null && info.cost!.length >= 2) ...[
                const SizedBox(height: 8),
                kv('Typical cost', _cost(context, info.cost!)),
              ],
            ]),
          ),
          if (personal.isNotEmpty) ...[
            PPSectionHeader('For ${pet.name}'),
            PPCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [bullets('', personal)])),
          ],
          if (aiAction != null) PPButton(aiAction.$1, kind: PPButtonKind.ai, icon: PPIcons.sparks, onTap: aiAction.$2),
          if (info.act == 'sitters') PPButton('Find a groomer or sitter', kind: PPButtonKind.outline, icon: PPIcons.paw, onTap: () => Navigator.pushNamed(context, Routes.sitters)),
          PPField(label: 'Notes', controller: _notes, hint: 'e.g. Ask about the small lump on his side', maxLines: 3, onChanged: (_) => _dirty = true),
          if (r.history.isNotEmpty) ...[
            const PPSectionHeader('History'),
            PPCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(children: [
                for (var i = 0; i < r.history.length; i++)
                  PPListRow(
                    divider: i > 0,
                    minHeight: 48,
                    leading: PPIconBox(PPIcons.check, background: c.leafSoft, color: c.leaf, size: 32, iconSize: 14, radius: 10),
                    title: 'Done ${Fmt.date(r.history[i], withYear: true)}',
                  ),
              ]),
            ),
          ],
          PPButton('Delete reminder', kind: PPButtonKind.danger, onTap: () async {
            final ok = await confirmPP(context, title: 'Delete "${r.title}"?', confirm: 'Delete', danger: true);
            if (!ok || !context.mounted) return;
            _dirty = false;
            context.appRead.health.deleteReminder(r.id);
            Navigator.pop(context);
          }),
          Text('General guidance, not a diagnosis. Costs are typical ranges and differ by area.', style: PPText.caption.copyWith(color: c.muted)),
        ],
      ),
    );
  }
}
