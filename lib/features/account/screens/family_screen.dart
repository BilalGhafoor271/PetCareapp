import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../account_local.dart';
import '../widgets/account_widgets.dart';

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
        children: [
          PPEnter(
            child: Text('Add the people who help care for your pets on this phone. When someone does a daily check-in, they pick their name, so you can see who logged what.',
                style: PPText.body.copyWith(color: c.ink2)),
          ),
          PPEnter(
            index: 1,
            child: RowsCard(children: [
              PPListRow(divider: false, leading: LetterAvatar(a.initial), title: '${a.name.isEmpty ? 'You' : a.name} (you)', trailing: PPBadge.ok(context, 'Owner')),
              for (final m in local.family)
                PPListRow(
                  leading: LetterAvatar(m.name, background: c.leafSoft, color: c.leaf),
                  title: m.name,
                  subtitle: 'Helps with check-ins and care',
                  trailing: PPIconButton(PPIcons.trash, label: 'Remove ${m.name}', background: Colors.transparent, color: c.muted, onTap: () async {
                    if (await confirmPP(context, title: 'Remove ${m.name}?', message: 'Their past check-ins stay in the history.', confirm: 'Remove')) local.removeMember(m.id);
                  }),
                ),
              const SizedBox(height: 8),
              PPButton('Add a person', kind: PPButtonKind.secondary, icon: PPIcons.plus, height: 48, onTap: () => _add(context, local)),
              const SizedBox(height: 10),
            ]),
          ),
          const FootNote('Everything stays on this phone. Nothing is sent to anyone.'),
        ],
      ),
    );
  }
}
