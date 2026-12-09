import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../account_local.dart';
import '../../../core/avatar/sample_photos.dart';
import 'settings_screen.dart';

/// Family and helpers: the people who care for the pets using this phone (partner, kids, a pet sitter).
/// There is no server, so nobody is invited by email; each check-in records who logged it.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  Future<void> _add(BuildContext context, AccountLocal local) async {
    if (local.family.length >= AccountLocal.familyLimit) {
      toastPP(context, 'You can add up to ${AccountLocal.familyLimit} people. Remove someone first.');
      return;
    }
    final name = TextEditingController();
    final ok = await showPPSheet<bool>(
      context,
      title: 'Add a person',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Someone who helps with your pets and uses this phone, like a partner, child or pet sitter.', style: PPText.body.copyWith(color: ctx.pp.ink2)),
        const SizedBox(height: 14),
        PPField(label: 'Name', controller: name, autofocus: true, hint: 'e.g. Ali'),
        const SizedBox(height: 16),
        PPButton('Add', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    final n = name.text.trim();
    disposeAfterSheet([name]);
    if (ok != true || n.isEmpty || !context.mounted) return;
    local.addHelper(n, 'carer');
    toastPP(context, '$n added');
  }

  /// Check-ins and one-tap care logs this person saved this month, across all pets.
  static int _logsThisMonth(AppServices app, String first) {
    final now = DateTime.now();
    var n = 0;
    for (final p in app.pets.pets) {
      n += app.health.logs(p.id).where((l) => l.by == first && l.date.year == now.year && l.date.month == now.month).length;
      for (var d = 1; d <= now.day; d++) {
        n += app.health.eventsOn(p.id, DateTime(now.year, now.month, d)).where((e) => e.by == first).length;
      }
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final local = AccountLocal.of(app);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) => PPSubPage(
        title: 'Family and helpers',
        gap: 0,
        children: [
          PPEnter(
            child: Text('Add the people who help care for your pets on this phone. When someone does a check-in, they pick their name, so you can see who logged what.',
                style: PPText.p.copyWith(color: c.ink2)),
          ),
          const SizedBox(height: 16),
          PPEnter(
            index: 1,
            child: PPGroup(children: [
              PPListRow(
                leading: PersonPic(name: a.name.isEmpty ? a.initial : a.name, size: 40),
                title: '${a.name.isEmpty ? 'You' : a.firstName} (you)',
                subtitle: 'Owner',
                trailing: PPBadge.ink(context, 'Owner'),
              ),
              for (final m in local.family)
                () {
                  final n = _logsThisMonth(app, m.name.trim().split(' ').first);
                  return PPListRow(
                    leading: PersonPic(name: m.name, size: 40),
                    title: m.name,
                    subtitle: 'Check-ins and care · $n ${n == 1 ? 'log' : 'logs'} this month',
                    trailing: PPIconButton(PPIcons.trash, label: 'Remove ${m.name}', background: Colors.transparent, color: c.muted, iconSize: 18, size: 32, onTap: () async {
                      if (await confirmPP(context, title: 'Remove ${m.name}?', message: 'Their past check-ins stay in the history.', confirm: 'Remove')) local.removeMember(m.id);
                    }),
                  );
                }(),
            ]),
          ),
          const SizedBox(height: 10),
          DashedAddButton(label: 'Add a person', onTap: () => _add(context, local)),
          const SizedBox(height: 16),
          Text('Everything stays on this phone. Nothing is sent to anyone.', style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
