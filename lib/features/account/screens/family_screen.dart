import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart' show SharePlus, ShareParams;

import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../../../data/sharing.dart';
import '../../../core/avatar/sample_photos.dart';
import 'settings_screen.dart';

/// Family and carers.
/// - Other Petlee members helping with this account's pets: invited by email, for all pets or chosen
///   ones. They can do care (meals, walks, doses, check-ins) but not change the pet's set-up.
/// - Invites this account got, and the pets it helps with (with their reminders on or off).
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  static String _petsLabel(AppServices app, Share s) {
    if (s.allPets) return 'All pets';
    final names = [for (final id in s.petIds!) ?app.pets.byId(id)?.name];
    return names.isEmpty ? 'No pets' : names.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final a = app.account;
    final sh = app.sharing;
    final mine = app.pets.own;
    final helping = app.pets.pets.where((p) => p.isShared).toList();
    return ListenableBuilder(
      listenable: sh,
      builder: (context, _) => PPSubPage(
        title: 'Family and carers',
        gap: 0,
        children: [
          if (sh.invites.isNotEmpty) ...[
            const PPEnter(child: ShareInvitesCard()),
            const SizedBox(height: 22),
          ],
          PPEnter(
            child: Text(
              sh.online
                  ? 'Invite other Petlee members by email to help care for all your pets or just some. They can tick off meals and walks, give medicines and do check-ins. Only you can change a pet’s profile, medicines and reminders.'
                  : 'Sharing with other people needs an online account.',
              style: PPText.p.copyWith(color: c.ink2),
            ),
          ),
          if (sh.online) ...[
            const SizedBox(height: 16),
            const PPEnter(index: 1, child: PPGroupLabel('Caring for your pets')),
            const SizedBox(height: 8),
            PPEnter(
              index: 1,
              child: PPGroup(children: [
                PPListRow(
                  leading: PersonPic(name: a.name.isEmpty ? a.initial : a.name, size: 40),
                  title: '${a.name.isEmpty ? 'You' : a.firstName} (you)',
                  subtitle: 'Owner',
                  trailing: PPBadge.ink(context, 'Owner'),
                ),
                for (final s in sh.given)
                  PPListRow(
                    leading: PersonPic(name: s.carerName ?? s.email, size: 40),
                    title: s.carerName ?? s.email,
                    subtitle: '${s.accepted ? 'Caring' : 'Invited'} · ${_petsLabel(app, s)}',
                    trailing: s.accepted ? PPBadge.ok(context, 'Caring') : PPBadge.warn(context, 'Invited'),
                    onTap: () => _shareOptions(context, s),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            DashedAddButton(label: 'Invite a carer', onTap: mine.isEmpty ? () => toastPP(context, 'Add a pet first') : () => _invite(context)),
            if (sh.error != null) ...[const SizedBox(height: 10), PPNotice(sh.error!, kind: PPNoticeKind.plain)],
          ],
          if (helping.isNotEmpty || sh.caring.isNotEmpty) ...[
            const SizedBox(height: 26),
            const PPGroupLabel('Pets you help with'),
            const SizedBox(height: 8),
            for (final s in sh.caring) ...[
              PPGroup(children: [
                PPListRow(
                  leading: PersonPic(name: s.ownerName, size: 40),
                  title: '${s.ownerName}’s pets',
                  subtitle: _petsLabel(app, s) == 'All pets' ? 'All their pets' : null,
                  trailing: PPPillButton('Stop', onTap: () => _stop(context, s)),
                ),
                for (final p in helping.where((p) => p.ownerId == s.ownerId))
                  PPListRow(
                    leading: PetPic(name: p.name, species: p.species, spec: p.avatar, photo: p.photoPath, background: p.photoBg, size: 40),
                    title: p.name,
                    subtitle: sh.isMuted(p.id) ? 'Reminders off on this phone' : 'Reminders on',
                    trailing: PPSwitch(value: !sh.isMuted(p.id), onChanged: (on) => sh.setMuted(p.id, !on)),
                  ),
              ]),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- owner

  Future<void> _invite(BuildContext context) async {
    final app = context.appRead;
    final email = TextEditingController();
    final picked = await showPPSheet<(String, List<String>?)>(
      context,
      title: 'Invite a carer',
      builder: (ctx) => _PetPicker(
        pets: app.pets.own,
        email: email,
        intro: 'Use the email they use (or will use) for Petlee. Then send them the invite from your phone.',
        button: 'Invite',
      ),
    );
    disposeAfterSheet([email]);
    if (picked == null || !context.mounted) return;
    final (address, pets) = picked;
    try {
      final share = await app.sharing.invite(address, pets);
      if (!context.mounted) return;
      final names = pets == null ? <String>[] : [for (final id in pets) ?app.pets.byId(id)?.name];
      final text = app.sharing.inviteText(app.account.name.isEmpty ? 'I' : app.account.firstName, share.email, names);
      await showPPSheet<void>(
        context,
        title: 'Now send the invite',
        builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Send it on WhatsApp, Messages or any app so ${share.email} knows. If they already use Petlee, the invite is waiting in their app. If not, they install Petlee and sign up with that email to accept.',
            style: PPText.body.copyWith(color: ctx.pp.ink2),
          ),
          const SizedBox(height: 16),
          PPButton('Send invite', icon: PPIcons.share, onTap: () {
            Navigator.pop(ctx);
            SharePlus.instance.share(ShareParams(text: text, subject: 'Help care for my pets on Petlee'));
          }),
          const SizedBox(height: 8),
          PPButton('Later', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx)),
        ]),
      );
    } on SharingError catch (e) {
      if (context.mounted) toastPP(context, e.message);
    }
  }

  Future<void> _shareOptions(BuildContext context, Share s) async {
    final app = context.appRead;
    final choice = await showPPSheet<String>(
      context,
      title: s.carerName ?? s.email,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${s.accepted ? 'Helping with' : 'Invited to help with'}: ${_petsLabel(app, s)}', style: PPText.body.copyWith(color: ctx.pp.ink2)),
        const SizedBox(height: 16),
        PPButton('Change pets', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx, 'pets')),
        if (!s.accepted) ...[const SizedBox(height: 8), PPButton('Send invite again', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx, 'share'))],
        const SizedBox(height: 8),
        PPButton(s.accepted ? 'Remove carer' : 'Cancel invite', kind: PPButtonKind.danger, onTap: () => Navigator.pop(ctx, 'remove')),
      ]),
    );
    if (!context.mounted || choice == null) return;
    try {
      switch (choice) {
        case 'pets':
          final picked = await showPPSheet<(String, List<String>?)>(
            context,
            title: 'Which pets?',
            builder: (ctx) => _PetPicker(pets: app.pets.own, initial: s.petIds, button: 'Save'),
          );
          if (picked != null) await app.sharing.changePets(s, picked.$2);
        case 'share':
          final names = s.allPets ? <String>[] : [for (final id in s.petIds!) ?app.pets.byId(id)?.name];
          await SharePlus.instance.share(ShareParams(text: app.sharing.inviteText(app.account.name.isEmpty ? 'I' : app.account.firstName, s.email, names)));
        case 'remove':
          final who = s.carerName ?? s.email;
          if (await confirmPP(context, title: s.accepted ? 'Remove $who?' : 'Cancel the invite?', message: s.accepted ? 'They stop seeing your pets right away. Care they logged stays in the history.' : null, confirm: 'Remove', danger: true)) {
            await app.sharing.remove(s);
          }
      }
    } on SharingError catch (e) {
      if (context.mounted) toastPP(context, e.message);
    }
  }

  // ---------------------------------------------------------------- carer

  Future<void> _stop(BuildContext context, Share s) async {
    if (!await confirmPP(context, title: 'Stop helping ${s.ownerName}?', message: 'Their pets leave your app. They can invite you again.', confirm: 'Stop', danger: true)) return;
    if (!context.mounted) return;
    try {
      await context.appRead.sharing.remove(s);
    } on SharingError catch (e) {
      if (context.mounted) toastPP(context, e.message);
    }
  }
}

/// Email (when inviting) and which pets: all of them (also future ones) or chosen ones.
/// Pops with (email, pet ids or null for all).
class _PetPicker extends StatefulWidget {
  const _PetPicker({required this.pets, required this.button, this.email, this.intro, this.initial});
  final List<Pet> pets;
  final TextEditingController? email;
  final String? intro;
  final List<String>? initial;
  final String button;

  @override
  State<_PetPicker> createState() => _PetPickerState();
}

class _PetPickerState extends State<_PetPicker> {
  late bool all = widget.initial == null;
  late final Set<String> chosen = {...?widget.initial};
  String? problem;

  void _done() {
    final email = widget.email?.text.trim().toLowerCase() ?? '';
    if (widget.email != null && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => problem = 'Enter their email address');
      return;
    }
    if (!all && chosen.isEmpty) {
      setState(() => problem = 'Pick at least one pet');
      return;
    }
    Navigator.pop(context, (email, all ? null : widget.pets.map((p) => p.id).where(chosen.contains).toList()));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.intro != null) ...[Text(widget.intro!, style: PPText.body.copyWith(color: c.ink2)), const SizedBox(height: 14)],
      if (widget.email != null) ...[
        PPField(
          label: 'Their email',
          controller: widget.email,
          autofocus: true,
          hint: 'name@example.com',
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
        ),
        const SizedBox(height: 14),
      ],
      PPGroup(inset: 14, children: [
        PPListRow(
          title: 'All my pets',
          subtitle: 'Also pets you add later',
          trailing: PPSwitch(value: all, onChanged: (v) => setState(() => all = v)),
          onTap: () => setState(() => all = !all),
        ),
        if (!all)
          for (final p in widget.pets)
            PPListRow(
              leading: PetPic(name: p.name, species: p.species, spec: p.avatar, photo: p.photoPath, background: p.photoBg, size: 36),
              title: p.name,
              trailing: PPSwitch(value: chosen.contains(p.id), onChanged: (v) => setState(() => v ? chosen.add(p.id) : chosen.remove(p.id))),
              onTap: () => setState(() => chosen.contains(p.id) ? chosen.remove(p.id) : chosen.add(p.id)),
            ),
      ]),
      if (problem != null) ...[const SizedBox(height: 10), Text(problem!, style: PPText.caption.copyWith(color: c.sos))],
      const SizedBox(height: 16),
      PPButton(widget.button, onTap: _done),
    ]);
  }
}

/// "Sara wants you to help care for Milo": Accept / Decline. On Home and Family and carers.
class ShareInvitesCard extends StatefulWidget {
  const ShareInvitesCard({super.key});

  @override
  State<ShareInvitesCard> createState() => _ShareInvitesCardState();
}

class _ShareInvitesCardState extends State<ShareInvitesCard> {
  String? _busy;

  Future<void> _answer(Share s, bool accept) async {
    setState(() => _busy = s.id);
    try {
      final names = await context.appRead.sharing.answer(s, accept);
      if (!mounted) return;
      toastPP(
        context,
        !accept
            ? 'Invite declined'
            : names.isEmpty
            ? 'You’re now helping ${s.ownerName}. Their pets will show here soon.'
            : '${names.join(', ')} added to your pets',
      );
    } on SharingError catch (e) {
      if (mounted) toastPP(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final invites = context.app.sharing.invites;
    if (invites.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final s in invites)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                PersonPic(name: s.ownerName, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${s.ownerName} wants you to help care for ${s.allPets ? 'their pets' : s.petIds!.length == 1 ? 'their pet' : 'some of their pets'}',
                    style: PPText.bodyStrong.copyWith(color: c.ink),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              Text('You’ll see the pet, its reminders and care, and can log meals, walks, doses and check-ins.', style: PPText.caption.copyWith(color: c.muted)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: PPButton('Decline', kind: PPButtonKind.secondary, height: 44, onTap: _busy != null ? null : () => _answer(s, false))),
                const SizedBox(width: 10),
                Expanded(child: PPButton(_busy == s.id ? 'Accepting…' : 'Accept', height: 44, onTap: _busy != null ? null : () => _answer(s, true))),
              ]),
            ]),
          ),
        ),
    ]);
  }
}
