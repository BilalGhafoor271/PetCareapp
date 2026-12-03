import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import '../widgets/common.dart';

/// A lost or found report. Args: String lostId.
class LostDetailScreen extends StatelessWidget {
  const LostDetailScreen({super.key});

  String _shareText(BuildContext context, LostPet l) => [
        l.isLost ? 'LOST ${speciesLabel(l.species).toUpperCase()}: ${l.name}' : 'FOUND ${speciesLabel(l.species).toUpperCase()}: ${l.name}',
        '${l.isLost ? 'Last seen' : 'Found'}: ${l.area}, ${Fmt.ago(l.when)}',
        if (l.desc.isNotEmpty) l.desc,
        'Message ${l.mine ? 'me' : l.by} in the PawPilot app',
        'Shared from PawPilot',
      ].join('\n');

  /// Opens the in-app chat with the person who posted.
  void _message(BuildContext context, LostPet l) {
    final t = context.appRead.community.threadFor(type: 'lost', peerId: l.id, peerName: l.by, about: l.name);
    Navigator.pushNamed(context, Routes.thread, arguments: t.id);
  }

  Future<void> _seen(BuildContext context, LostPet l) async {
    final where = TextEditingController();
    final ok = await showPPSheet<bool>(
      context,
      title: l.isLost ? 'Where did you see ${l.name}?' : 'Is this your pet?',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(
          controller: where,
          autofocus: true,
          maxLines: 3,
          hint: l.isLost ? 'e.g. Under a car on Oak Street, 10 minutes ago' : 'e.g. Yes! She has a white patch on her chest',
        ),
        const SizedBox(height: 8),
        Text('We\'ll send this to ${l.by} and add it to the post.', style: PPText.caption.copyWith(color: ctx.pp.muted)),
        const SizedBox(height: 16),
        PPButton('Send to ${l.by.split(' ').first}', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    final text = where.text.trim();
    disposeAfterSheet([where]);
    if (ok != true || text.isEmpty || !context.mounted) return;
    final app = context.appRead;
    final store = app.community;
    store.addSighting(l.id, text, app.account.firstName);
    final t = store.threadFor(type: 'lost', peerId: l.id, peerName: l.by, about: l.name);
    store.send(t.id, l.isLost ? 'I think I saw ${l.name}: $text' : 'About the ${speciesLabel(l.species).toLowerCase()} you found: $text');
    toastPP(context, 'Sent. Thank you for helping!');
  }

  Future<void> _edit(BuildContext context, LostPet l) async {
    final area = TextEditingController(text: l.area);
    final desc = TextEditingController(text: l.desc);
    final ok = await showPPSheet<bool>(
      context,
      title: 'Edit details',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(label: l.isLost ? 'Last seen where?' : 'Found where?', controller: area),
        const SizedBox(height: 12),
        PPField(label: 'Description', controller: desc, maxLines: 3),
        const SizedBox(height: 16),
        PPButton('Save', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    if (ok == true && context.mounted) {
      if (area.text.trim().isEmpty) {
        toastPP(context, 'Please add where');
      } else {
        context.appRead.community.updateLost(l.id, area: area.text, desc: desc.text);
        toastPP(context, 'Saved');
      }
    }
    disposeAfterSheet([area, desc]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final l = store.lostById(routeArg(context));
    if (l == null) return const PPSubPage(title: 'Lost & found', children: [PPEmpty('This post was removed.')]);
    final heroBg = !l.open ? c.leafSoft : (l.isLost ? c.redSoft : c.leafSoft);
    return PPSubPage(
      title: l.isLost ? 'Lost ${speciesLabel(l.species).toLowerCase()}' : 'Found ${speciesLabel(l.species).toLowerCase()}',
      trailing: PPIconButton(PPIcons.share, label: 'Share', background: Colors.transparent, onTap: () => shareText(_shareText(context, l))),
      bottom: !l.open
          ? null
          : l.mine
              ? PPButton(l.isLost ? 'We\'re reunited' : 'The owner has them', kind: PPButtonKind.done, icon: PPIcons.check, onTap: () async {
                  if (await confirmPP(context, title: 'Close this post?', message: 'So happy for you! The post will be marked as reunited.', confirm: 'Yes, close it')) {
                    store.markReunited(l.id);
                    if (context.mounted) toastPP(context, 'Wonderful news!');
                  }
                })
              : PPButton(l.isLost ? 'I\'ve seen this pet' : 'This is my pet', icon: kEyeIcon, onTap: () => _seen(context, l)),
      children: [
        PPEnter(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: heroBg, borderRadius: BorderRadius.circular(28)),
            child: Column(children: [
              l.open && l.isLost
                  ? Ping(child: OtherPetAvatar(l.avatar, size: 130, background: c.surface, label: l.name))
                  : OtherPetAvatar(l.avatar, size: 130, background: c.surface, label: l.name),
              const SizedBox(height: 12),
              lostBadge(context, l),
              const SizedBox(height: 6),
              Text(l.name, textAlign: TextAlign.center, style: PPText.screenTitle.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text('${l.area} · ${distLabel(context, l.distKm)} · ${Fmt.ago(l.when)}', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.ink2)),
            ]),
          ),
        ),
        if (l.desc.isNotEmpty)
          PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.desc, style: PPText.body.copyWith(color: c.ink)),
              const SizedBox(height: 10),
              Text('Posted by ${l.mine ? 'you' : l.by}', style: PPText.caption.copyWith(color: c.muted)),
            ]),
          ),
        if (!l.mine && l.open)
          PPButton('Message ${l.by.split(' ').first}', kind: PPButtonKind.outline, icon: PPIcons.msg, height: 50, onTap: () => _message(context, l)),
        if (l.open && l.isLost && !l.mine)
          PPCard(
            color: c.soft,
            child: Text('If you spot ${l.name}: stay calm, don\'t chase, and note where and when. Then tap the button below.', style: PPText.text(15, color: c.ink2)),
          ),
        if (l.mine && l.open) ...[
          PPCard(
            color: c.skySoft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Share this post', style: PPText.bodyStrong.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text('Send it to friends, neighbours and local groups on WhatsApp or Facebook. The more people see it, the better.', style: PPText.text(15, color: c.ink2)),
              const SizedBox(height: 12),
              PPButton('Share', icon: PPIcons.share, height: 48, onTap: () => shareText(_shareText(context, l))),
            ]),
          ),
          PPCard(
            color: c.amberSoft,
            child: Text(
              l.isLost
                  ? 'Tips: walk your area at quiet times, leave a worn T-shirt and water outside, and ask neighbours to check sheds and garages.'
                  : 'Tips: keep the pet safe indoors with water, check the collar for a tag or QR code, and ask neighbours if they know the pet.',
              style: PPText.text(15, color: c.amberText),
            ),
          ),
        ],
        PPSectionHeader(l.isLost ? 'Sightings' : 'Updates'),
        if (l.sightings.isEmpty)
          PPEmpty(l.isLost ? 'No sightings yet. Share the post to reach more people.' : 'No updates yet.')
        else
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < l.sightings.length; i++)
                PPListRow(
                  divider: i > 0,
                  leading: PPIconBox(PPIcons.pin, background: c.tanSoft, color: c.tanText, size: 36, iconSize: 18),
                  title: l.sightings[i].text,
                  titleStyle: PPText.text(15, weight: 600, color: c.ink),
                  subtitle: '${l.sightings[i].mine ? 'You' : l.sightings[i].by} · ${Fmt.ago(l.sightings[i].t)}',
                ),
            ]),
          ),
        if (l.mine && l.open) PPButton('Edit details', kind: PPButtonKind.outline, icon: PPIcons.edit, onTap: () => _edit(context, l)),
        if (l.mine)
          PPButton('Delete post', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () async {
            if (await confirmPP(context, title: 'Delete this post?', confirm: 'Delete', danger: true)) {
              store.deleteLost(l.id);
              if (context.mounted) Navigator.pop(context);
            }
          })
        else
          Center(
            child: PPTap(
              onTap: () => showReportSheet(context, kind: 'lost', ref: l.id),
              semanticLabel: 'Report this post',
              child: Text('Report this post', style: PPText.label.copyWith(color: c.muted)),
            ),
          ),
      ],
    );
  }
}

/// Report a lost or found pet. Args: 'lost' | 'found'.
class ReportLostScreen extends StatefulWidget {
  const ReportLostScreen({super.key});
  @override
  State<ReportLostScreen> createState() => _ReportLostScreenState();
}

class _ReportLostScreenState extends State<ReportLostScreen> {
  String? _kind;
  String? _petId;
  String _species = 'dog';
  final _name = TextEditingController();
  final _area = TextEditingController();
  final _desc = TextEditingController();
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final app = context.appRead;
    _kind = routeArg(context) == 'found' ? 'found' : 'lost';
    _petId = app.pets.active?.id;
  }

  @override
  void dispose() {
    for (final t in [_name, _area, _desc]) {
      t.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final app = context.appRead;
    final lost = _kind == 'lost';
    final pet = lost ? app.pets.byId(_petId) : null;
    if (lost && pet == null) return toastPP(context, 'Choose which pet is lost');
    if (_area.text.trim().isEmpty) return toastPP(context, lost ? 'Add where you last saw them' : 'Add where you found them');
    final desc = _desc.text.trim().isNotEmpty
        ? _desc.text.trim()
        : lost
            ? [pet!.breed, if (pet.allergies.isNotEmpty) 'Allergic to ${pet.allergies.toLowerCase()}'].where((s) => s.isNotEmpty).join('. ')
            : '';
    final existing = lost ? app.community.lostReportFor(pet!.id) : null;
    if (existing != null) {
      toastPP(context, 'You already have a post for ${pet!.name}');
      Navigator.pushReplacementNamed(context, Routes.lostDetail, arguments: existing.id);
      return;
    }
    final l = app.community.reportLost(
      kind: _kind!,
      name: lost ? pet!.name : (_name.text.trim().isEmpty ? 'Unknown ${speciesLabel(_species).toLowerCase()}' : _name.text.trim()),
      species: lost ? pet!.species : _species,
      area: _area.text.trim(),
      desc: desc,
      by: app.account.firstName,
      phone: '',
      avatar: lost ? pet!.avatar : AvatarSpec.forSpecies(_species).copyWith(acc: 'none', mood: 'calm'),
      petId: pet?.id,
    );
    toastPP(context, 'Post saved. Now share it so people nearby see it.');
    Navigator.pushReplacementNamed(context, Routes.lostDetail, arguments: l.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final lost = _kind == 'lost';
    final pets = app.pets.pets;
    return PPSubPage(
      title: lost ? 'Report a lost pet' : 'Report a found pet',
      bottom: PPButton('Save the post', onTap: _submit),
      children: [
        PPSegmented<String>(options: const [('lost', 'My pet is lost'), ('found', 'I found a pet')], value: _kind!, onChanged: (v) => setState(() => _kind = v)),
        if (lost) ...[
          Text('Which pet?', style: PPText.label.copyWith(color: c.ink)),
          if (pets.isEmpty) const PPEmpty('Add a pet first.'),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final p in pets)
              PPTap(
                onTap: () => setState(() => _petId = p.id),
                selected: _petId == p.id,
                semanticLabel: p.name,
                child: AnimatedContainer(
                  duration: PPMotion.select,
                  width: 96,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: _petId == p.id ? c.ink : c.line, width: _petId == p.id ? 2 : 1)),
                  child: Column(children: [
                    PetAvatar(spec: p.avatar, photo: p.photoPath, size: 60, background: colorHex(c.ground), animate: false, label: p.name),
                    const SizedBox(height: 6),
                    Text(p.name, style: PPText.text(14, weight: 800, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ),
          ]),
        ] else ...[
          Text('What kind of pet?', style: PPText.label.copyWith(color: c.ink)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in const ['dog', 'cat', 'rabbit', 'other']) PPChip(speciesLabel(s), selected: _species == s, expand: false, onTap: () => setState(() => _species = s)),
          ]),
          PPField(label: 'Name on the tag (if any)', controller: _name, hint: 'Leave empty if unknown'),
        ],
        PPField(label: lost ? 'Last seen where?' : 'Found where?', controller: _area, hint: 'e.g. Maple Street park, near the gate'),
        PPField(label: 'Description', controller: _desc, maxLines: 4, hint: lost ? 'Colour, collar, how they act with strangers' : 'Colour, collar, where they are now'),
        PPCard(color: c.soft, child: Text('People reply to you in PawPilot messages. Your phone number is never shown.', style: PPText.text(15, color: c.ink2))),
        if (lost) PPCard(color: c.leafSoft, child: Text('Your pet\'s QR tag also switches to "lost", so anyone who scans it sees a lost banner and can message you.', style: PPText.text(15, color: c.leaf))),
      ],
    );
  }
}
