import 'dart:io';

import 'package:latlong2/latlong.dart' show LatLng;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import '../widgets/common.dart';
import '../widgets/pet_map.dart';
import '../../../core/icons/line_icons.dart';

/// A lost or found report. Args: String lostId.
class LostDetailScreen extends StatelessWidget {
  const LostDetailScreen({super.key});

  String _shareText(BuildContext context, LostPet l) => [
        l.isLost ? 'LOST ${speciesLabel(l.species).toUpperCase()}: ${l.name}' : 'FOUND ${speciesLabel(l.species).toUpperCase()}: ${l.name}',
        '${l.isLost ? 'Last seen' : 'Found'}: ${l.area}, ${Fmt.ago(l.when)}',
        if (l.desc.isNotEmpty) l.desc,
        if (l.phone.isNotEmpty) 'Call ${l.phone}',
        if (l.lat != null && l.lng != null) 'Map: https://www.google.com/maps/search/?api=1&query=${l.lat},${l.lng}',
        'Shared from Petlee',
      ].join('\n');

  /// Calls the person who posted, with the phone's dialler.
  Future<void> _call(BuildContext context, LostPet l) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: l.phone.replaceAll(RegExp(r'[^+0-9]'), ''))).catchError((_) => false);
    if (!ok && context.mounted) toastPP(context, 'Could not start a call. The number is ${l.phone}');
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
        Text('This is added to the post for ${l.by} and everyone to see.', style: PPText.caption.copyWith(color: ctx.pp.muted)),
        const SizedBox(height: 16),
        PPButton('Add to the post', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    final text = where.text.trim();
    disposeAfterSheet([where]);
    if (ok != true || text.isEmpty || !context.mounted) return;
    if (!await CommunitySafety.check(context, text) || !context.mounted) return;
    final app = context.appRead;
    final store = app.community;
    store.addSighting(l.id, text, app.account.firstName);
    toastPP(context, l.phone.isNotEmpty ? 'Added. You can also call ${l.by.split(' ').first}.' : 'Added. Thank you for helping!');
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
      } else if (!await CommunitySafety.check(context, '${area.text} ${desc.text}')) {
        // not saved
      } else if (context.mounted) {
        context.appRead.community.updateLost(l.id, area: area.text, desc: desc.text);
        toastPP(context, 'Saved');
      }
    }
    disposeAfterSheet([area, desc]);
  }

  /// Share a lost/found post into one of the user's rooms (a real post, saved on this phone).
  Future<void> _shareToRoom(BuildContext context, LostPet l) async {
    final app = context.appRead;
    final store = app.community;
    final rooms = store.rooms.where((r) => r.joined).toList();
    final pet = app.pets.active;
    if (pet == null) return toastPP(context, 'Add a pet first');
    final room = await showPPSheet<Room>(
      context,
      title: 'Share to a room',
      builder: (ctx) => rooms.isEmpty
          ? const PPEmpty('Join a room first, then you can share posts there.')
          : PPGroup(children: [for (final r in rooms) PPListRow(leading: PetShot(name: r.face, size: 38), title: r.name, subtitle: r.members > 0 ? '${thousands(r.members)} members' : r.desc, chevron: true, onTap: () => Navigator.pop(ctx, r))]),
    );
    if (room == null || !context.mounted) return;
    final what = l.isLost ? 'Please look out for ${l.name}, lost near ${l.area} ${agoLong(l.when)}.' : 'A ${speciesLabel(l.species).toLowerCase()} was found near ${l.area}. Is it yours or a neighbour\'s?';
    store.addPost(roomId: room.id, text: [what, if (l.desc.isNotEmpty) l.desc].join(' '), by: app.account.firstName, petName: pet.name, avatar: pet.avatar);
    toastPP(context, 'Shared to ${room.name}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final store = app.community;
    final l = store.lostById(routeArg(context));
    if (l == null) return const PPSubPage(title: 'Lost & found', children: [PPEmpty('This post was removed.')]);
    final own = l.petId == null ? null : app.pets.byId(l.petId);
    final kind = speciesLabel(l.species).toLowerCase();
    final first = l.by.split(' ').first;
    final (Color heroBg, Color tagBg, String tag) = !l.open ? (c.mossT, c.moss, 'REUNITED') : (l.isLost ? (c.clayT, c.clay, 'LOST') : (c.mossT, c.moss, 'FOUND'));
    final today = l.sightings.where((s) => Fmt.daysUntil(s.t) == 0).length;
    final sightings = l.sightings.toList()..sort((a, b) => b.t.compareTo(a.t));
    return PPSubPage(
      title: !l.open ? 'Reunited' : (l.isLost ? 'Lost $kind' : 'Found $kind'),
      gap: 10,
      trailing: PPIconButton(PPIcons.upload, label: 'Share', background: Colors.transparent, onTap: () => shareText(_shareText(context, l))),
      bottom: !l.open
          ? null
          : l.mine
              ? PPButton(l.isLost ? 'We\'re reunited' : 'The owner has them', kind: PPButtonKind.done, icon: PPIcons.check, onTap: () async {
                  if (await confirmPP(context, title: 'Close this post?', message: 'So happy for you! The post will be marked as reunited.', confirm: 'Yes, close it')) {
                    store.markReunited(l.id);
                    if (context.mounted) toastPP(context, 'Wonderful news!');
                  }
                })
              : PPGoButton(l.isLost ? 'I\'ve seen this pet' : 'This is my pet', onTap: () => _seen(context, l)),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          decoration: BoxDecoration(color: heroBg, borderRadius: BorderRadius.circular(30)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PPBadge(tag, background: tagBg, color: Colors.white),
            Transform.translate(
              offset: const Offset(0, -10),
              child: Center(child: PetShot(name: l.name, species: l.species, spec: l.avatar, photo: l.photo ?? own?.photoPath, size: 200, tint: false)),
            ),
            Text(l.name, style: PPText.d2.copyWith(color: c.ink)),
            const SizedBox(height: 6),
            DefaultTextStyle(
              style: PPText.sm.copyWith(color: c.ink2),
              child: Wrap(spacing: 12, runSpacing: 4, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [PPIcon(PPIcons.pin, size: 16, color: c.ink2), const SizedBox(width: 6), Text('${l.area} · ${distLabel(context, l.distKm)}')]),
                Row(mainAxisSize: MainAxisSize.min, children: [PPIcon(PPIcons.clock, size: 16, color: c.ink2), const SizedBox(width: 6), Text(agoLong(l.when))]),
              ]),
            ),
          ]),
        ),
        _SpotCard(l: l),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (l.desc.isNotEmpty) ...[Text(l.desc, style: PPText.p.copyWith(color: c.ink)), const SizedBox(height: 12)],
            Row(children: [
              PersonPic(name: l.mine ? app.account.firstName : l.by, size: 28),
              const SizedBox(width: 8),
              Expanded(child: Text(l.mine ? 'Posted by you · ${agoLong(l.when)}' : ['Posted by ${l.by}', if (l.since != null) 'member since ${l.since}'].join(' · '), style: PPText.xs.copyWith(color: c.muted))),
            ]),
          ]),
        ),
        if (l.open)
          Row(children: [
            Expanded(
              child: l.mine || l.phone.isEmpty
                  ? PPButton('Share', kind: PPButtonKind.outline, icon: PPIcons.upload, height: 44, onTap: () => shareText(_shareText(context, l)))
                  : PPButton('Call $first', kind: PPButtonKind.outline, icon: PPIcons.phone, height: 44, onTap: () => _call(context, l)),
            ),
            const SizedBox(width: 10),
            PPTap(
              onTap: () => _shareToRoom(context, l),
              semanticLabel: 'Share to your rooms',
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line2)),
                child: PPIcon(PPIcons.users, size: 18, color: c.ink),
              ),
            ),
          ]),
        if (l.open && !l.mine)
          PPNotice(
            l.isLost
                ? 'If you spot ${l.name}: stay calm, don\'t chase, and note where and when. Then tap the button below.'
                : 'If this is your pet, tap the button below and tell $first something only the owner would know.',
            kind: PPNoticeKind.sky,
            icon: PPIcons.info,
          ),
        if (l.mine && l.open)
          PPNotice(
            l.isLost
                ? 'Share the post with neighbours and local groups. Walk your area at quiet times, leave a worn T-shirt and water outside, and ask neighbours to check sheds and garages.'
                : 'Keep the pet safe indoors with water, check the collar for a tag or QR code, and ask an animal shelter to scan for a microchip.',
            kind: PPNoticeKind.amber,
            icon: PPIcons.info,
          ),
        Sect(l.isLost ? 'Sightings' : 'Updates', trailing: today > 0 ? Text('$today today', style: PPText.xs.copyWith(color: c.muted)) : null),
        if (sightings.isEmpty)
          PPEmpty(l.isLost ? 'No sightings yet. Share the post to reach more people.' : 'No updates yet.')
        else
          PPGroup(children: [
            for (final s in sightings)
              PPListRow(
                leading: PPIconBox(PPIcons.eye, background: c.amberT, color: c.amber),
                title: s.text,
                subtitle: [s.mine ? 'You' : s.by, agoExact(s.t), if (s.km != null) '${distLabel(context, s.km!)} from home'].join(' · '),
              ),
          ]),
        if (l.mine && l.open) PPButton('Edit details', kind: PPButtonKind.outline, icon: PPIcons.edit, height: 44, onTap: () => _edit(context, l)),
        if (l.mine)
          PPButton('Delete post', kind: PPButtonKind.danger, icon: PPIcons.trash, height: 44, onTap: () async {
            if (await confirmPP(context, title: 'Delete this post?', confirm: 'Delete', danger: true)) {
              store.deleteLost(l.id);
              if (context.mounted) Navigator.pop(context);
            }
          })
        else
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(alignment: WrapAlignment.center, spacing: 20, children: [
              PPLink('Report this post', onTap: () => showReportSheet(context, kind: 'lost', ref: l.id, by: l.by)),
              PPLink('Block $first', onTap: () async {
                if (await CommunitySafety.block(context, l.by) && context.mounted) Navigator.pop(context);
              }),
            ]),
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
  String? _photo;
  final _name = TextEditingController();
  final _area = TextEditingController();
  final _desc = TextEditingController();
  final _phone = TextEditingController();
  final _map = PetMapController();
  LatLng? _at; // the pin: where they were last seen / found
  bool _located = false; // the phone's location is known (needed to post)
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final app = context.appRead;
    _kind = routeArg(context) == 'found' ? 'found' : 'lost';
    _petId = app.pets.active?.id;
    _phone.text = app.account.phone;
    _at = mapCentre(app);
    // start the pin where the phone is (asks for location while using the app, once)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final here = await locateMe(context);
      if (here != null && mounted) {
        setState(() {
          _at = here;
          _located = true;
        });
        try {
          _map.move(here, 16);
        } catch (_) {
          // the map isn't on screen yet
        }
      }
    });
  }

  @override
  void dispose() {
    for (final t in [_name, _area, _desc, _phone]) {
      t.dispose();
    }
    _map.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final lost = _kind == 'lost';
    final pet = lost ? context.appRead.pets.byId(_petId) : null;
    if (lost && pet == null) return toastPP(context, 'Choose which pet is lost');
    if (_area.text.trim().isEmpty) return toastPP(context, lost ? 'Add where you last saw them' : 'Add where you found them');
    // every report is saved with where it happened, so the phone's location is needed
    if (!_located) {
      final here = await locateMe(context);
      if (!mounted) return;
      if (here == null) return toastPP(context, 'Turn on location for Petlee in Settings to post. We save where the pet was lost or found.');
      _located = true;
      _at ??= here;
    }
    if (_phone.text.trim().isNotEmpty && !RegExp(r'^[+0-9 ()-]{6,20}$').hasMatch(_phone.text.trim())) return toastPP(context, 'Please check the phone number');
    if (!await CommunitySafety.check(context, '${_name.text} ${_area.text} ${_desc.text}') || !mounted) return;
    final app = context.appRead;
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
    final kindLabel = speciesLabel(_species).toLowerCase();
    final l = app.community.reportLost(
      kind: _kind!,
      name: lost ? pet!.name : (_name.text.trim().isEmpty ? 'Unknown $kindLabel' : _name.text.trim()),
      looks: lost ? (pet!.breed.isEmpty ? pet.speciesLabel.toLowerCase() : pet.breed.toLowerCase()) : (_name.text.trim().isEmpty ? '' : kindLabel),
      species: lost ? pet!.species : _species,
      area: _area.text.trim(),
      desc: desc,
      by: app.account.firstName,
      phone: _phone.text.trim(),
      avatar: lost ? pet!.avatar : AvatarSpec.forSpecies(_species).copyWith(acc: 'none', mood: 'calm'),
      petId: pet?.id,
      photo: lost ? null : _photo,
      lat: _at?.latitude,
      lng: _at?.longitude,
      distKm: _at == null ? 0 : CommunityStore.kmBetween(mapCentre(app).latitude, mapCentre(app).longitude, _at!.latitude, _at!.longitude),
    );
    toastPP(context, 'Posted. Now share it so people nearby see it.');
    Navigator.pushReplacementNamed(context, Routes.lostDetail, arguments: l.id);
  }

  /// A real map with a pin fixed in the middle: drag the map so the pin is on the spot.
  Widget _picker(PPColors c) => Container(
        height: 190,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: c.line)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Positioned.fill(
            child: PetMap(
              centre: _at ?? mapCentre(context.appRead),
              zoom: 16,
              controller: _map,
              onMoved: (p) => _at = p,
            ),
          ),
          IgnorePointer(
            child: Align(
              alignment: Alignment.center,
              child: Transform.translate(offset: const Offset(0, -17), child: PPIcon(PPIcons.pin, size: 36, color: _kind == 'lost' ? c.clay : c.moss)),
            ),
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: MapButton(
              icon: PPLineIcons.nav,
              label: 'Use my location',
              onTap: () async {
                final here = await locateMe(context);
                if (!mounted) return;
                if (here == null) return toastPP(context, 'Turn on location for Petlee in Settings');
                _at = here;
                _located = true;
                _map.move(here, 16);
              },
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final lost = _kind == 'lost';
    final pets = app.pets.pets;
    final chosen = app.pets.byId(_petId);
    Widget label(String t, [String? opt]) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
          child: Row(children: [
            Expanded(child: Text(t, style: PPText.label.copyWith(color: c.ink2))),
            if (opt != null) Text(opt, style: PPText.text(13, color: c.muted)),
          ]),
        );
    return PPSubPage(
      title: lost ? 'Report a lost pet' : 'Report a found pet',
      gap: 0,
      bottom: PPButton('Post to Lost & found', onTap: _submit),
      children: [
        PPSegmented<String>(options: const [('lost', 'My pet is lost'), ('found', 'I found a pet')], value: _kind!, onChanged: (v) => setState(() => _kind = v)),
        if (lost) ...[
          label('Which pet?'),
          if (pets.isEmpty) const PPEmpty('Add a pet first.'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 165 / 66,
            children: [
              for (final p in pets)
                PPTap(
                  onTap: () => setState(() => _petId = p.id),
                  selected: _petId == p.id,
                  semanticLabel: p.name,
                  child: AnimatedContainer(
                    duration: PPMotion.select,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _petId == p.id ? c.btn : c.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _petId == p.id ? Colors.transparent : c.line),
                    ),
                    child: Row(children: [
                      PetShot(name: p.name, species: p.species, spec: p.avatar, photo: p.photoPath, size: 44, tintColor: p.photoBg),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, style: PPText.text(13.5, weight: 700, color: _petId == p.id ? c.btnFg : c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(p.breed.isEmpty ? p.speciesLabel : p.breed,
                              style: PPText.text(11.5, color: (_petId == p.id ? c.btnFg : c.ink).withValues(alpha: .7)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
          label('Last seen where?', 'Move the map to the spot'),
          _picker(c),
          const SizedBox(height: 8),
          PPField(controller: _area, icon: PPIcons.pin, hint: 'e.g. Maple Street park, near the gate'),
          label('Description'),
          PPField(controller: _desc, maxLines: 4, hint: 'Colour, collar, how they act with strangers'),
          const SizedBox(height: 12),
          PPNotice('${chosen?.name ?? 'Your pet'}\'s QR tag will switch to \u201clost\u201d, so anyone who scans it sees a banner and can message you.', kind: PPNoticeKind.moss, icon: PPIcons.qr),
        ] else ...[
          label('What kind of pet?'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in const ['dog', 'cat', 'rabbit', 'other']) PPChip(speciesLabel(s) == 'Pet' ? 'Other' : speciesLabel(s), selected: _species == s, expand: false, onTap: () => setState(() => _species = s)),
          ]),
          label('Photo'),
          PPTap(
            onTap: () async {
              final p = await pickCommunityPhoto(context);
              if (p != null && mounted) setState(() => _photo = p);
            },
            semanticLabel: _photo == null ? 'Add a photo' : 'Change the photo',
            child: _photo != null && File(_photo!).existsSync()
                ? ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.file(File(_photo!), height: 160, width: double.infinity, fit: BoxFit.cover))
                : DashedBox(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      PPIcon(PPIcons.camera, size: 24, color: c.muted),
                      const SizedBox(height: 6),
                      Text('A clear photo helps the owner most', style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                  ),
          ),
          label('Name on the tag', 'If any'),
          PPField(controller: _name, hint: 'Leave empty if unknown'),
          label('Found where?', 'Move the map to the spot'),
          _picker(c),
          const SizedBox(height: 8),
          PPField(controller: _area, icon: PPIcons.pin, hint: 'e.g. Maple Street park, near the gate'),
          label('Description'),
          PPField(controller: _desc, maxLines: 4, hint: 'Colour, collar, where they are now'),
        ],
        label('Your phone number', 'Optional'),
        PPField(controller: _phone, icon: PPIcons.phone, keyboardType: TextInputType.phone, hint: 'So people can call you'),
        const SizedBox(height: 12),
        Text('Everyone using Petlee can see this post and the spot on the map. Your phone number is shown only if you add it.', style: PPText.xs.copyWith(color: c.muted)),
      ],
    );
  }
}

/// Where the pet was last seen (or found), on a real map, with Google Maps for directions.
class _SpotCard extends StatelessWidget {
  const _SpotCard({required this.l});
  final LostPet l;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final centre = mapCentre(context.app);
    final at = spotOf(l, centre);
    final ring = l.isLost ? c.clay : c.moss;
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 170,
          child: PetMap(
            centre: at,
            zoom: 15,
            me: l.mine ? null : centre,
            rings: [MapRing(at, 250, ring)],
            pins: [MapPin(l, at)],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(children: [
            Expanded(
              child: Text(l.isLost ? 'Last seen here' : 'Found here', style: PPText.text(13.5, weight: 500, color: c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            PPButton('Open in Google Maps', kind: PPButtonKind.outline, icon: PPLineIcons.nav, height: 38, expand: false, fontSize: 13, onTap: () => PetMap.openInGoogleMaps(at.latitude, at.longitude)),
          ]),
        ),
      ]),
    );
  }
}

/// The big Lost & found map: every open post around you.
class LostMapScreen extends StatefulWidget {
  const LostMapScreen({super.key});
  @override
  State<LostMapScreen> createState() => _LostMapScreenState();
}

class _LostMapScreenState extends State<LostMapScreen> {
  final _map = PetMapController();
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    // get the newest reports from everyone when the map opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.appRead.community.refreshLost();
    });
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final centre = mapCentre(app);
    final items = app.community.openLost(filter: _filter);
    return Scaffold(
      backgroundColor: c.ground,
      body: Stack(fit: StackFit.expand, children: [
        Positioned.fill(
          child: PetMap(
            centre: centre,
            zoom: 14,
            controller: _map,
            me: centre,
            pins: [for (final l in items) MapPin(l, spotOf(l, centre), size: 50, onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: l.id))],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.maybePop(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line2)),
                      child: Text(
                        items.isEmpty ? 'No pets reported nearby' : '${items.length} ${items.length == 1 ? 'pet' : 'pets'} near you',
                        style: PPText.text(14.5, weight: 600, color: c.ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  MapButton(
                    icon: PPLineIcons.nav,
                    label: 'Back to me',
                    onTap: () async {
                      _map.move(centre, 14); // straight back to where the pets are
                      final here = await locateMe(context);
                      if (here != null && mounted) _map.move(here, 14);
                    },
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  for (final (k, n) in const [('all', 'All'), ('lost', 'Lost'), ('found', 'Found')]) ...[
                    PPChip(n, selected: _filter == k, expand: false, onTap: () => setState(() => _filter = k)),
                    const SizedBox(width: 6),
                  ],
                ]),
              ]),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
          child: PPButton('Report a lost or found pet', icon: PPLineIcons.plus, onTap: () => Navigator.pushNamed(context, Routes.reportLost, arguments: 'lost')),
        ),
      ]),
    );
  }
}
