import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/content.dart';
import '../account_local.dart';
import '../widgets/account_widgets.dart';

/// Family sharing: you + invited people with roles (FROLE). Invites are a local demo.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  static Map<String, List<String>> get roles => ((AppContent.instance.raw['FROLE'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as List).cast<String>()));
  static String roleName(String k) => roles[k]?.first ?? k;

  Future<void> _invite(BuildContext context, AccountLocal local) async {
    if (local.family.length >= local.familyLimit) {
      await showPPSheet<void>(
        context,
        title: 'Invite more people',
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('The free plan shares with 1 person. With Plus you can share with up to 5.', style: PPText.body.copyWith(color: ctx.pp.ink2)),
            const SizedBox(height: 16),
            PPButton(
              'See PawPilot Plus',
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, Routes.plus);
              },
            ),
          ],
        ),
      );
      return;
    }
    final name = TextEditingController();
    final email = TextEditingController();
    var role = 'carer';
    String? error;
    await showPPSheet<void>(
      context,
      title: 'Invite to share your pets',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final c = ctx.pp;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PPField(label: 'Name', controller: name, hint: 'e.g. Jordan', textInputAction: TextInputAction.next),
              const SizedBox(height: 14),
              PPField(label: 'Email', controller: email, hint: 'jordan@example.com', keyboardType: TextInputType.emailAddress, helper: error),
              const SizedBox(height: 14),
              Text('Role', style: PPText.label.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              for (final e in roles.entries) ...[
                PPTap(
                  onTap: () => set(() => role = e.key),
                  selected: role == e.key,
                  semanticLabel: e.value.first,
                  child: AnimatedContainer(
                    duration: PPMotion.select,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: role == e.key ? c.ink : c.soft, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.value.first, style: PPText.bodyStrong.copyWith(color: role == e.key ? c.onInk : c.ink)),
                              Text(e.value.last, style: PPText.caption.copyWith(color: role == e.key ? c.onInk.withValues(alpha: .8) : c.muted)),
                            ],
                          ),
                        ),
                        if (role == e.key) PPIcon(PPIcons.check, size: 16, color: c.onInk),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              PPButton(
                'Send invite',
                onTap: () {
                  final n = name.text.trim(), m = email.text.trim();
                  if (n.isEmpty || !m.contains('@') || !m.contains('.')) {
                    set(() => error = 'Add a name and a valid email.');
                    return;
                  }
                  local.invite(n, m, role);
                  Navigator.pop(ctx);
                  toastPP(context, 'Invite sent to ${n.split(' ').first}');
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _member(BuildContext context, AccountLocal local, FamilyMember m) async {
    await showPPSheet<void>(
      context,
      title: m.name,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final c = ctx.pp;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(m.status == 'pending' ? 'Invite sent to ${m.email}. Waiting for them.' : m.email, style: PPText.body.copyWith(color: c.ink2)),
              const SizedBox(height: 14),
              Text('Role', style: PPText.label.copyWith(color: c.ink)),
              const SizedBox(height: 8),
              PPSegmented<String>(
                options: [for (final e in roles.entries) (e.key, e.value.first)],
                value: m.role,
                onChanged: (v) {
                  local.setRole(m.id, v);
                  set(() {});
                },
              ),
              const SizedBox(height: 8),
              Text(roles[m.role]?.last ?? '', style: PPText.caption.copyWith(color: c.muted)),
              const SizedBox(height: 18),
              PPButton(
                m.status == 'pending' ? 'Cancel invite' : 'Remove ${m.name.split(' ').first}',
                kind: PPButtonKind.danger,
                onTap: () {
                  local.removeMember(m.id);
                  Navigator.pop(ctx);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final local = AccountLocal.of(app);
    return ListenableBuilder(
      listenable: local,
      builder: (context, _) {
        final n = local.family.length, lim = local.familyLimit;
        return PPSubPage(
          title: 'Family sharing',
          children: [
            PPEnter(
              child: Text('Everyone sees the same pets, logs and reminders, so nothing is done twice or forgotten.', style: PPText.body.copyWith(color: c.ink2)),
            ),
            PPEnter(
              index: 1,
              child: RowsCard(
                children: [
                  PPListRow(divider: false, leading: LetterAvatar(a.initial), title: '${a.name.isEmpty ? 'You' : a.name} (you)', subtitle: a.email, trailing: PPBadge.ok(context, 'Owner')),
                  for (final m in local.family)
                    PPListRow(
                      leading: LetterAvatar(m.name, background: c.leafSoft, color: c.leaf),
                      title: m.name,
                      subtitle: m.status == 'pending' ? 'Invite sent · waiting for them' : '${roleName(m.role)} · ${m.email}',
                      trailing: m.status == 'pending' ? PPBadge.warn(context, 'Pending') : PPBadge.next(context, roleName(m.role)),
                      onTap: () => _member(context, local, m),
                    ),
                  const SizedBox(height: 8),
                  PPButton('Invite someone', kind: PPButtonKind.secondary, icon: PPIcons.plus, height: 48, onTap: () => _invite(context, local)),
                  const SizedBox(height: 8),
                  Text('$n of $lim ${lim == 1 ? 'place' : 'places'} used · ${a.plus ? 'Plus' : 'Free plan'}', style: PPText.caption.copyWith(color: c.muted)),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            PPEnter(
              index: 2,
              child: PPSwitchRow(
                label: 'Share health logs with family',
                subtitle: 'Turn off to keep logs just for you',
                value: a.shareWithFamily,
                onChanged: (v) => a.set((x) => x.shareWithFamily = v),
              ),
            ),
            PPEnter(index: 3, child: const PPSectionHeader('What each role can do')),
            PPEnter(
              index: 4,
              child: RowsCard(
                children: [for (final (i, e) in roles.entries.indexed) PPListRow(divider: i > 0, title: e.value.first, subtitle: e.value.last)],
              ),
            ),
            const FootNote('Demo: invites stay on this phone and are accepted after a few seconds. No email is sent.'),
          ],
        );
      },
    );
  }
}
