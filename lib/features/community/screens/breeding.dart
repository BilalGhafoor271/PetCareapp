import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../../chat/chat_widgets.dart';
import '../community_store.dart';
import '../widgets/common.dart';
import '../../../core/icons/line_icons.dart';

/// Breeding section of the Community tab (design 33): your pet's status, then possible partners nearby
/// (same species, opposite sex, same breed first), then every other listing. Without a pet, every
/// listing. Contact is only through in-app messages.
class BreedSection extends StatefulWidget {
  const BreedSection({super.key, required this.store});
  final CommunityStore store;
  @override
  State<BreedSection> createState() => _BreedSectionState();
}

class _BreedSectionState extends State<BreedSection> {
  String _breed = ''; // '' = all breeds

  @override
  void initState() {
    super.initState();
    // everyone's listings, fresh from online (no-op in the demo account)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.store.refreshBreeding();
    });
  }

  static String _base(String breed) => breed.replaceAll(RegExp(r'\s+mix$', caseSensitive: false), '').trim();

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = widget.store;
    final pet = context.app.pets.active;
    if (pet == null) {
      final everyone = store.othersListings();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 12),
        CommCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: PPIcon(PPLineIcons.info, size: 20, color: c.muted)),
            const SizedBox(width: 12),
            Expanded(child: Text('Add a pet to list it and see its best matches first. You can still browse every listing.', style: PPText.text(14, weight: 400, height: 20, color: c.ink2))),
          ]),
        ),
        Sect('Pets listed for breeding'),
        if (everyone.isEmpty) const PPEmpty('No pets listed yet'),
        for (var i = 0; i < everyone.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          BreedCard(listing: everyone[i]),
        ],
        const SizedBox(height: 18),
      ]);
    }
    final mine = store.myBreedListing(pet.id);
    final blocked = CommunityStore.cannotBreed(name: pet.name, neutered: pet.neutered, ageYears: pet.ageYears);
    final all = store.matchesFor(species: pet.species, sex: pet.sex, breed: pet.breed);
    final partner = pet.sex == 'f' ? 'males' : 'females';
    final he = pet.sex == 'f' ? 'she' : 'he';
    // breed chips: the pet's own breed family first, then what is nearby
    final chips = <String>[
      if (pet.breed.isNotEmpty) _base(pet.breed),
      if (pet.breed.isNotEmpty && _base(pet.breed) != pet.breed) pet.breed,
    ];
    for (final b in all) {
      final x = _base(b.breed);
      if (x.isNotEmpty && !chips.any((y) => y.toLowerCase() == x.toLowerCase())) chips.add(x);
    }
    bool fits(BreedListing b) {
      if (_breed.isEmpty) return true;
      final mix = _breed.toLowerCase().endsWith(' mix');
      return mix ? b.breed.toLowerCase() == _breed.toLowerCase() : b.breed.toLowerCase().contains(_breed.toLowerCase());
    }

    final matches = all.where(fits).toList();
    final rest = [for (final b in store.othersListings()) if (!matches.contains(b)) b];
    final String title, text;
    if (blocked != null) {
      title = '${pet.name} can\'t be listed';
      text = pet.neutered
          ? '${pet.name} is neutered, so $he won\'t appear in breeding search. You can still browse.'
          : '${pet.name} is under a year old, so $he won\'t appear in breeding search yet. You can still browse.';
    } else if (mine != null) {
      title = '${pet.name} is listed';
      text = 'Other owners can see ${pet.name} and message you in Petlee.';
    } else {
      title = 'Find a partner for ${pet.name}';
      text = 'List ${pet.name} so owners of $partner nearby can message you.';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      if (mine != null && blocked == null)
        MyBreedCard(listing: mine, pet: pet, partner: partner)
      else
      CommCard(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: PPIcon(mine != null ? PPLineIcons.check : PPLineIcons.info, size: 20, color: mine != null ? c.moss : c.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: commName(context)),
              const SizedBox(height: 4),
              Text(text, style: PPText.text(14, weight: 400, height: 20, color: c.ink2)),
              if (blocked == null) ...[
                const SizedBox(height: 12),
                mine != null
                    ? PPButton('Manage listing', kind: PPButtonKind.outline, height: 44, radius: 14, expand: false, onTap: () => Navigator.pushNamed(context, Routes.breedDetail, arguments: mine.id))
                    : PPButton('List ${pet.name}', icon: PPLineIcons.plus, height: 44, radius: 14, expand: false, onTap: () => listPetForBreeding(context, pet)),
              ],
            ]),
          ),
        ]),
      ),
      Sect('${pet.speciesLabel} $partner near you'),
      EdgeScroll(children: [
        CommChip('All breeds', selected: _breed.isEmpty, onTap: () => setState(() => _breed = '')),
        for (final b in chips) CommChip(b, selected: _breed == b, onTap: () => setState(() => _breed = b)),
      ]),
      const SizedBox(height: 12),
      if (matches.isEmpty)
        PPEmpty(_breed.isEmpty
            ? 'No ${pet.speciesLabel.toLowerCase()} $partner listed yet. They show up here as soon as someone lists one.'
            : 'No $_breed $partner listed yet. Try all breeds.'),
      for (var i = 0; i < matches.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        BreedCard(listing: matches[i], sameBreed: pet.breed.isNotEmpty && matches[i].breed.toLowerCase() == pet.breed.toLowerCase()),
      ],
      // everyone else's listings too, so nothing listed is ever hidden
      if (rest.isNotEmpty) ...[
        Sect('Other pets listed'),
        for (var i = 0; i < rest.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          BreedCard(listing: rest[i]),
        ],
      ],
      const SizedBox(height: 18),
    ]);
  }
}

/// The user's own listing, as other owners see it in their list, and whether it is online.
class MyBreedCard extends StatefulWidget {
  const MyBreedCard({super.key, required this.listing, required this.pet, required this.partner});
  final BreedListing listing;
  final Pet pet;
  final String partner; // 'males' | 'females'
  @override
  State<MyBreedCard> createState() => _MyBreedCardState();
}

class _MyBreedCardState extends State<MyBreedCard> {
  bool _sending = false;

  Future<void> _retry() async {
    setState(() => _sending = true);
    await context.appRead.community.resendBreeding(widget.listing.id);
    if (!mounted) return;
    setState(() => _sending = false);
    if (!widget.listing.synced) toastPP(context, 'Still no connection. It goes live as soon as you are online.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final b = widget.listing;
    final live = b.synced;
    final details = [if (b.breed.isNotEmpty) b.breed, b.sexLabel, if (b.ageLabel.isNotEmpty) b.ageLabel].join(' · ');
    return CommCard(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.pushNamed(context, Routes.breedDetail, arguments: b.id),
      semanticLabel: 'Your listing: ${b.name}, $details, ${live ? 'live' : 'not online yet'}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('YOUR LISTING', maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(11.5, weight: 800, color: c.muted).copyWith(letterSpacing: 0.8))),
          const SizedBox(width: 8),
          _status(c, live),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PetShot(name: b.name, species: b.species, spec: b.avatar, photo: breedPicture(context, b), size: 84, radius: 16, tintColor: widget.pet.photoBg),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.name, style: PPText.text(20, weight: 800, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(details, style: commSub(context), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              Text(
                live ? 'Owners of ${widget.partner.replaceAll('s', '')} ${widget.pet.speciesLabel.toLowerCase()}s can find ${b.name} and message you.' : 'Saved on this phone. It goes live when you are online.',
                style: PPText.text(13, height: 18, color: c.ink2),
              ),
            ]),
          ),
        ]),
        if (b.note.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('"${b.note}"', maxLines: 2, overflow: TextOverflow.ellipsis, style: PPText.text(14, height: 20, color: c.ink).copyWith(fontStyle: FontStyle.italic)),
        ],
        if (b.traits.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final t in b.traits) TickTag(t)]),
        ] else if (b.note.isEmpty) ...[
          const SizedBox(height: 10),
          Text('Add a few words and health ticks so owners trust your listing.', style: PPText.text(12.5, color: c.muted)),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: PPButton('Edit', kind: PPButtonKind.outline, icon: PPLineIcons.edit, height: 42, radius: 14, onTap: () => listPetForBreeding(context, widget.pet, editing: b)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: live
                ? PPButton('View', kind: PPButtonKind.secondary, height: 42, radius: 14, onTap: () => Navigator.pushNamed(context, Routes.breedDetail, arguments: b.id))
                : PPButton(_sending ? 'Sending…' : 'Try again', kind: PPButtonKind.secondary, height: 42, radius: 14, onTap: _sending ? null : _retry),
          ),
        ]),
      ]),
    );
  }

  Widget _status(PPColors c, bool live) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: live ? c.mossT : c.amberT, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: live ? c.moss : c.amber, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(child: Text(live ? 'Live for everyone' : 'Not online yet', maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(12, weight: 700, color: live ? c.moss : c.amber))),
        ]),
      );
}

/// A listing's picture: the user's own pet's photo, else the avatar saved with the listing (from the
/// pet's home page), else a drawing.
String? breedPicture(BuildContext context, BreedListing b) {
  final own = b.mine ? context.app.pets.byId(b.petId)?.photoPath : null;
  if (own != null) return upgradeStickerPath(own);
  final id = b.avatarId;
  return id != null && stickerById(id) != null ? 'sticker:$id' : null;
}

/// A possible partner in the list.
class BreedCard extends StatelessWidget {
  const BreedCard({super.key, required this.listing, this.sameBreed = false});
  final BreedListing listing;
  final bool sameBreed;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final b = listing;
    return CommCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      onTap: () => Navigator.pushNamed(context, Routes.breedDetail, arguments: b.id),
      semanticLabel: '${b.name}, ${b.breed}, ${b.sexLabel}',
      child: Row(children: [
        PetShot(name: b.name, species: b.species, spec: b.avatar, photo: breedPicture(context, b), size: 72, radius: 12),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.name, style: commName(context), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text([b.breed, if (b.ageLabel.isNotEmpty) b.ageLabel].join(' · '), style: commSub(context), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            Row(children: [
              PPIcon(PPLineIcons.pin, size: 14, color: c.muted),
              const SizedBox(width: 6),
              Expanded(child: Text('${b.area} · ${distLabel(context, b.distKm)}', style: commSub(context), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          CommTag(b.sexLabel),
          if (sameBreed) ...[const SizedBox(height: 4), CommTag('Same breed', background: c.mossT, color: c.moss)],
        ]),
      ]),
    );
  }
}

/// Sheet to list (or edit) a pet for breeding: a short note and a few health/temperament ticks.
Future<void> listPetForBreeding(BuildContext context, Pet pet, {BreedListing? editing}) async {
  final note = TextEditingController(text: editing?.note ?? '');
  final traits = <String>{...?editing?.traits};
  final ok = await showPPSheet<bool>(
    context,
    title: editing == null ? 'List ${pet.name} for breeding' : 'Edit listing',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final c = ctx.pp;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(label: 'About ${pet.name}', controller: note, maxLines: 3, hint: 'e.g. Friendly, healthy and loves other dogs.'),
        const SizedBox(height: 14),
        Text('Tick what is true', style: PPText.label.copyWith(color: c.ink)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in CommunityStore.breedTraits)
            PPChip(t, expand: false, showCheck: true, selected: traits.contains(t), onTap: () => set(() => traits.contains(t) ? traits.remove(t) : traits.add(t))),
        ]),
        const SizedBox(height: 16),
        PPButton(editing == null ? 'List ${pet.name}' : 'Save', onTap: () => Navigator.pop(ctx, true)),
      ]);
    }),
  );
  final text = note.text;
  disposeAfterSheet([note]);
  if (ok != true || !context.mounted) return;
  if (!await CommunitySafety.check(context, text) || !context.mounted) return;
  final app = context.appRead;
  final store = app.community;
  final ordered = [for (final t in CommunityStore.breedTraits) if (traits.contains(t)) t];
  if (editing != null) {
    store.updateBreeding(editing.id, note: text, traits: ordered);
    toastPP(context, 'Saved');
  } else {
    store.listForBreeding(petId: pet.id, name: pet.name, species: pet.species, breed: pet.breed, sex: pet.sex, ageYears: pet.ageYears, by: app.account.firstName, avatar: pet.avatar,
        avatarId: stickerIdOf(upgradeStickerPath(pet.photoPath)) ?? defaultSticker(pet.species, pet.breed)?.id, note: text, traits: ordered);
    toastPP(context, '${pet.name} is listed');
  }
}

/// One breeding listing (design 40). Args: String breedListingId.
class BreedDetailScreen extends StatelessWidget {
  const BreedDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final store = app.community;
    final b = store.breedById(routeArg(context));
    if (b == null) return const PPSubPage(title: 'Breeding', children: [PPEmpty('This listing was removed.')]);
    final pet = b.mine ? app.pets.byId(b.petId) : null;
    final who = b.mine ? app.account.firstName : b.by;
    return PPSubPage(
      title: b.name,
      subtitle: b.mine ? 'Your listing' : 'Listed by ${b.by}',
      gap: 10,
      bottom: b.mine
          ? null
          : PPGoButton('Message ${b.by}', onTap: () {
              final owner = b.userId;
              if (owner != null && app.chats.online) {
                openDirectChat(context, context.appRead.chats, owner);
                return;
              }
              final t = store.threadFor(type: 'breed', peerId: b.id, peerName: b.by, about: b.name);
              Navigator.pushNamed(context, Routes.thread, arguments: t.id);
            }),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(color: b.sex == 'f' ? c.clayT : c.skyT, borderRadius: BorderRadius.circular(30)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PPBadge('Looking for a partner', background: c.surface, color: c.ink2),
            Transform.translate(
              offset: const Offset(0, -6),
              child: Center(child: PetShot(name: b.name, species: b.species, spec: b.avatar, photo: breedPicture(context, b), size: 210, tint: false)),
            ),
            Text(b.name, style: PPText.d2.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text([b.breed, b.sexLabel, if (b.ageLabel.isNotEmpty) b.ageLabel].join(' · '), style: PPText.sm.copyWith(color: c.ink2)),
          ]),
        ),
        if (b.note.isNotEmpty || b.traits.isNotEmpty)
          PPCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (b.note.isNotEmpty) Text(b.note, style: PPText.p.copyWith(color: c.ink)),
              if (b.note.isNotEmpty && b.traits.isNotEmpty) const SizedBox(height: 12),
              if (b.traits.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final t in b.traits) TickTag(t)]),
            ]),
          ),
        PPGroup(children: [
          PPListRow(leading: PersonPic(name: who, size: 38), title: b.mine ? 'You' : b.by, subtitle: '${b.area} · ${distLabel(context, b.distKm)}'),
          PPListRow(leading: PPIconBox(PPLineIcons.paw, background: c.soft, color: c.ink), title: speciesLabel(b.species), subtitle: b.breed.isEmpty ? 'Breed not set' : b.breed),
        ]),
        const PPNotice('Before breeding, both pets should be adult, healthy and vaccinated. Meet first in a safe public place, and never pay before meeting.', kind: PPNoticeKind.amber, icon: PPLineIcons.alert),
        if (b.mine) ...[
          if (pet != null) PPButton('Edit listing', kind: PPButtonKind.outline, icon: PPLineIcons.edit, height: 44, onTap: () => listPetForBreeding(context, pet, editing: b)),
          PPButton('Stop listing', kind: PPButtonKind.danger, icon: PPLineIcons.trash, height: 44, onTap: () async {
            if (await confirmPP(context, title: 'Stop listing ${b.name}?', message: 'Other owners won\'t see ${b.name} any more.', confirm: 'Stop listing', danger: true)) {
              store.removeBreeding(b.id);
              if (context.mounted) Navigator.pop(context);
            }
          }),
        ] else
          Padding(padding: const EdgeInsets.only(top: 6), child: PPLink('Report this listing', onTap: () => showReportSheet(context, kind: 'breed', ref: b.id, by: b.by))),
      ],
    );
  }
}
