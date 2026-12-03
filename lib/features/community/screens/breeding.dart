import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../community_store.dart';
import '../widgets/common.dart';

/// Breeding section of the Community tab: list your pet, then see possible partners nearby
/// (same species, opposite sex, same breed first). Contact is only through in-app messages.
class BreedSection extends StatefulWidget {
  const BreedSection({super.key, required this.store});
  final CommunityStore store;
  @override
  State<BreedSection> createState() => _BreedSectionState();
}

class _BreedSectionState extends State<BreedSection> {
  bool _sameBreed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = widget.store;
    final pet = context.app.pets.active;
    if (pet == null) return const PPEmpty('Add a pet first to find a breeding partner.');
    final mine = store.myBreedListing(pet.id);
    final blocked = CommunityStore.cannotBreed(name: pet.name, neutered: pet.neutered, ageYears: pet.ageYears);
    final matches = store.matchesFor(species: pet.species, sex: pet.sex, breed: pet.breed, sameBreed: _sameBreed);
    final partner = pet.sex == 'f' ? 'males' : 'females';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // your pet
      PPCard(
        color: mine != null ? c.leafSoft : c.tanSoft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(mine != null ? '${pet.name} is listed' : 'Find a partner for ${pet.name}', style: PPText.bodyStrong.copyWith(color: c.ink)),
          const SizedBox(height: 4),
          Text(
            blocked ?? (mine != null ? 'Other owners can see ${pet.name} and message you.' : 'List ${pet.name} so owners of $partner nearby can message you.'),
            style: PPText.text(15, color: c.ink2),
          ),
          if (blocked == null) ...[
            const SizedBox(height: 12),
            mine != null
                ? PPButton('Manage listing', kind: PPButtonKind.outline, height: 48, onTap: () => Navigator.pushNamed(context, Routes.breedDetail, arguments: mine.id))
                : PPButton('List ${pet.name}', icon: PPIcons.plus, height: 48, onTap: () => listPetForBreeding(context, pet)),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      Text('${pet.speciesLabel} $partner near you', style: PPText.section.copyWith(color: c.ink)),
      const SizedBox(height: 10),
      if (pet.breed.isNotEmpty)
        Row(children: [
          PPChip('All breeds', selected: !_sameBreed, expand: false, height: 38, onTap: () => setState(() => _sameBreed = false)),
          const SizedBox(width: 8),
          Flexible(child: PPChip(pet.breed, selected: _sameBreed, expand: false, height: 38, onTap: () => setState(() => _sameBreed = true))),
        ]),
      const SizedBox(height: 12),
      if (matches.isEmpty) PPEmpty(_sameBreed ? 'No ${pet.breed} $partner nearby yet. Try All breeds.' : 'No $partner nearby yet.'),
      for (final b in matches) ...[
        BreedCard(listing: b, sameBreed: pet.breed.isNotEmpty && b.breed.toLowerCase() == pet.breed.toLowerCase()),
        const SizedBox(height: 12),
      ],
      Text('Meet in a safe public place first. Never pay before meeting.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
    ]);
  }
}

class BreedCard extends StatelessWidget {
  const BreedCard({super.key, required this.listing, this.sameBreed = false});
  final BreedListing listing;
  final bool sameBreed;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final b = listing;
    return PPCard(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.pushNamed(context, Routes.breedDetail, arguments: b.id),
      semanticLabel: '${b.name}, ${b.breed}, ${b.sexLabel}',
      child: Row(children: [
        OtherPetAvatar(b.avatar, size: 60, background: b.sex == 'f' ? c.tanSoft : c.skySoft, label: b.name),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 4, children: [
              PPBadge(b.sexLabel.toUpperCase(), background: b.sex == 'f' ? c.tanSoft : c.skySoft, color: b.sex == 'f' ? c.tanText : c.skyText, height: 22),
              if (sameBreed) PPBadge('SAME BREED', background: c.leafSoft, color: c.leaf, height: 22),
            ]),
            const SizedBox(height: 4),
            Text(b.name, style: PPText.bodyStrong.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text([b.breed, if (b.ageLabel.isNotEmpty) b.ageLabel].join(' · '), style: PPText.caption.copyWith(color: c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${b.area} · ${distLabel(context, b.distKm)}', style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        PPIcon(PPIcons.chev, size: 18, color: c.muted),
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
  final app = context.appRead;
  final store = app.community;
  final ordered = [for (final t in CommunityStore.breedTraits) if (traits.contains(t)) t];
  if (editing != null) {
    store.updateBreeding(editing.id, note: text, traits: ordered);
    toastPP(context, 'Saved');
  } else {
    store.listForBreeding(petId: pet.id, name: pet.name, species: pet.species, breed: pet.breed, sex: pet.sex, ageYears: pet.ageYears, by: app.account.firstName, avatar: pet.avatar, note: text, traits: ordered);
    toastPP(context, '${pet.name} is listed');
  }
}

/// One breeding listing. Args: String breedListingId.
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
    return PPSubPage(
      title: b.name,
      subtitle: b.mine ? 'Your listing' : b.by,
      bottom: b.mine
          ? null
          : PPButton('Message ${b.by}', icon: PPIcons.msg, onTap: () {
              final t = store.threadFor(type: 'breed', peerId: b.id, peerName: b.by, about: b.name);
              Navigator.pushNamed(context, Routes.thread, arguments: t.id);
            }),
      children: [
        PPEnter(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(color: b.sex == 'f' ? c.tanSoft : c.skySoft, borderRadius: BorderRadius.circular(28)),
            child: Column(children: [
              OtherPetAvatar(b.avatar.copyWith(mood: 'happy'), size: 150, background: c.surface, label: b.name),
              const SizedBox(height: 12),
              Text('LOOKING FOR A PARTNER', style: PPText.overline.copyWith(color: b.sex == 'f' ? c.tanText : c.skyText)),
              Text(b.name, style: PPText.screenTitle.copyWith(color: c.ink)),
              Text([b.breed, b.sexLabel, if (b.ageLabel.isNotEmpty) b.ageLabel].join(' · '), style: PPText.caption.copyWith(color: c.ink2)),
            ]),
          ),
        ),
        if (b.note.isNotEmpty) PPCard(child: Text(b.note, style: PPText.body.copyWith(color: c.ink))),
        if (b.traits.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final t in b.traits) PPBadge(t, background: c.leafSoft, color: c.leaf)]),
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            PPListRow(divider: false, leading: PPIconBox(PPIcons.users, background: c.ground, color: c.ink2), title: b.mine ? 'You' : b.by, subtitle: '${b.area} · ${distLabel(context, b.distKm)}'),
            PPListRow(leading: PPIconBox(PPIcons.paw, background: c.ground, color: c.ink2), title: speciesLabel(b.species), subtitle: b.breed.isEmpty ? 'Breed not set' : b.breed),
          ]),
        ),
        PPCard(
          color: c.amberSoft,
          child: Text('Before breeding: both pets should be adult, healthy and vaccinated. Meet first in a safe public place, and never pay before meeting.', style: PPText.text(15, color: c.amberText)),
        ),
        if (b.mine) ...[
          if (pet != null) PPButton('Edit listing', kind: PPButtonKind.outline, icon: PPIcons.edit, onTap: () => listPetForBreeding(context, pet, editing: b)),
          PPButton('Stop listing', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () async {
            if (await confirmPP(context, title: 'Stop listing ${b.name}?', message: 'Other owners won\'t see ${b.name} any more.', confirm: 'Stop listing', danger: true)) {
              store.removeBreeding(b.id);
              if (context.mounted) Navigator.pop(context);
            }
          }),
        ] else
          Center(
            child: PPTap(onTap: () => showReportSheet(context, kind: 'breed', ref: b.id), semanticLabel: 'Report this listing', child: Text('Report this listing', style: PPText.label.copyWith(color: c.muted))),
          ),
      ],
    );
  }
}
