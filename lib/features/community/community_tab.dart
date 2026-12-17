import 'package:material_ui/material_ui.dart';

import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import '../chat/screens/chats_screens.dart';
import 'community_store.dart';
import 'lost_pictures.dart';
import 'screens/breeding.dart';
import 'widgets/common.dart';
import 'widgets/pet_map.dart';
import '../../core/icons/line_icons.dart';

/// Community tab: Chats (communities and groups) · Lost and found · Adopt · Breeding, with a messages button.
class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});
  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  String _seg = 'chats';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final body = switch (_seg) {
      'lost' => _LostSection(store: store),
      'adopt' => _AdoptSection(store: store),
      'breed' => BreedSection(store: store),
      _ => const ChatsSection(),
    };
    return PPTabPage(
      title: 'Community',
      gap: 0,
      header: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: SizedBox(
          height: 48,
          child: Row(children: [
            Expanded(child: Text('Community', style: PPText.display(32, height: 35.2, weight: 600, spacing: -0.64, color: c.ink))),
            ListenableBuilder(
              listenable: context.app.chats,
              builder: (context, _) {
                final unread = context.app.chats.unreadDirect + store.unreadMessages;
                return PPIconButton(PPLineIcons.chat, label: unread > 0 ? 'Messages, $unread unread' : 'Messages', badge: unread > 0, square: true, onTap: () => Navigator.pushNamed(context, Routes.messages));
              },
            ),
          ]),
        ),
      ),
      children: [
        EdgeScroll(children: [
          for (final (k, n) in const [('chats', 'Chats'), ('lost', 'Lost and found'), ('adopt', 'Adopt'), ('breed', 'Breeding')])
            CommChip(n, selected: _seg == k, onTap: () => setState(() => _seg = k)),
        ]),
        KeyedSubtree(key: ValueKey(_seg), child: PPEnter(child: body)),
      ],
    );
  }
}

// ------------------------------------------------------------------ Lost and found (design 31)

class _LostSection extends StatefulWidget {
  const _LostSection({required this.store});
  final CommunityStore store;
  @override
  State<_LostSection> createState() => _LostSectionState();
}

class _LostSectionState extends State<_LostSection> {
  int _radius = 1; // index into the radius choices

  @override
  void initState() {
    super.initState();
    // get the newest reports from everyone when this section opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.store.refreshLost();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final mi = app.region.distanceUnit == 'mi';
    final radii = mi ? const [1.0, 2.0, 5.0] : const [2.0, 3.0, 8.0];
    final maxKm = radii[_radius] * (mi ? 1.609344 : 1);
    final centre = mapCentre(app);
    bool near(LostPet l) => distanceKm(l, centre) <= maxKm + 0.001;
    final list = widget.store.openLost().where(near).toList()..sort((a, b) => distanceKm(a, centre).compareTo(distanceKm(b, centre)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      _LostMap(items: list, radiusKm: maxKm, chip: 'Within ${radii[_radius].toStringAsFixed(0)} ${mi ? 'mi' : 'km'}', onChip: () => setState(() => _radius = (_radius + 1) % radii.length)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: PPButton('My pet is lost', height: 48, onTap: () => Navigator.pushNamed(context, Routes.reportLost, arguments: 'lost'))),
        const SizedBox(width: 10),
        Expanded(child: PPButton('I found a pet', kind: PPButtonKind.outline, height: 48, onTap: () => Navigator.pushNamed(context, Routes.reportLost, arguments: 'found'))),
      ]),
      Sect('Near you', top: 22, trailing: list.isEmpty ? null : Text('${list.length}', style: PPText.xs.copyWith(color: c.muted))),
      if (list.isEmpty)
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Column(children: [
            PPIcon(PPLineIcons.paw, size: 28, color: c.muted),
            const SizedBox(height: 10),
            Text('No lost or found pets near you', style: commName(context), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text('Good news! When someone nearby reports a pet, it shows here and on the map.', style: commSub(context), textAlign: TextAlign.center),
          ]),
        ),
      for (var i = 0; i < list.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        LostCard(l: list[i]),
      ],
      const SizedBox(height: 18),
    ]);
  }
}

/// A lost or found report in a list (design `lostCard`).
class LostCard extends StatelessWidget {
  const LostCard({super.key, required this.l});
  final LostPet l;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return CommCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: l.id),
      semanticLabel: '${l.isLost ? 'Lost' : 'Found'}: ${l.title}',
      child: Row(children: [
        LostPic(l, size: 64, radius: 12),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [lostBadge(context, l), if (l.mine) ...[const SizedBox(width: 6), const CommTag('Yours')]]),
            const SizedBox(height: 6),
            Text(l.title, style: commName(context), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${l.area} · ${distLabel(context, l.distKm)} · ${agoLong(l.when)}', style: commSub(context), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: 8),
        PPIcon(PPLineIcons.chev, size: 16, color: c.muted),
      ]),
    );
  }
}


/// The real map of lost and found pets around you (design `map`), with the search circle.
class _LostMap extends StatelessWidget {
  const _LostMap({required this.items, required this.chip, required this.onChip, required this.radiusKm});
  final List<LostPet> items;
  final String chip;
  final VoidCallback onChip;
  final double radiusKm;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final centre = mapCentre(app);
    return Container(
      height: 220,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, b) {
        return Stack(children: [
          Positioned.fill(
            child: Semantics(
              label: 'Map of lost and found pets near you',
              child: PetMap(
                key: ValueKey('${centre.latitude},${centre.longitude},$radiusKm'),
                centre: centre,
                zoom: zoomFor(radiusKm, centre.latitude, b.maxHeight),
                me: centre,
                rings: [MapRing(centre, radiusKm * 1000, c.sky)],
                pins: [for (final l in items) MapPin(l, spotOf(l, centre), onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: l.id))],
              ),
            ),
          ),
          Positioned(
            right: 10,
            top: 10,
            child: PPTap(
              onTap: onChip,
              semanticLabel: '$chip. Tap to change',
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line2)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  PPIcon(PPLineIcons.nav, size: 14, color: c.ink2),
                  const SizedBox(width: 6),
                  Text(chip, style: PPText.text(13, weight: 500, color: c.ink)),
                ]),
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: MapButton(icon: PPLineIcons.layers, label: 'Open the big map', onTap: () => Navigator.pushNamed(context, Routes.lostMap)),
          ),
        ]);
      }),
    );
  }
}

// ------------------------------------------------------------------ Adopt (design 32)

class _AdoptSection extends StatefulWidget {
  const _AdoptSection({required this.store});
  final CommunityStore store;
  @override
  State<_AdoptSection> createState() => _AdoptSectionState();
}

class _AdoptSectionState extends State<_AdoptSection> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = widget.store;
    final list = store.visibleAdopt.where((a) => switch (_filter) { 'dog' => a.species == 'dog', 'cat' => a.species == 'cat', 'small' => a.small, _ => true }).toList();
    final first = list.isEmpty ? null : list.first;
    final rest = list.skip(1).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (k, n) in const [('all', 'All'), ('dog', 'Dogs'), ('cat', 'Cats'), ('small', 'Small pets')]) CommChip(n, selected: _filter == k, onTap: () => setState(() => _filter = k)),
      ]),
      const SizedBox(height: 12),
      if (first == null) const PPEmpty('No pets in this group right now'),
      if (first != null)
        CommCard(
          padding: const EdgeInsets.all(8),
          onTap: () => Navigator.pushNamed(context, Routes.adoptDetail, arguments: first.id),
          semanticLabel: '${first.name}, ${first.breed}, ${first.age}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(children: [
              Container(
                height: 220,
                decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(12)),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.bottomCenter,
                child: PetShot(name: first.name, species: first.species, spec: first.avatar, size: 210, tint: false),
              ),
              Positioned(left: 10, top: 10, child: CommTag('Featured', background: c.btn, color: c.btnFg)),
              Positioned(
                right: 8,
                top: 8,
                child: CommIconButton(first.saved ? PPLineIcons.heartFilled : PPLineIcons.heart,
                    label: first.saved ? 'Saved' : 'Save', size: 38, color: first.saved ? c.sos : c.ink2, onTap: () => store.toggleSaved(first.id)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(first.name, style: PPText.display(24, weight: 600, spacing: -0.48, color: c.ink)),
                const SizedBox(height: 4),
                Text('${first.breed} · ${first.age} · ${first.by}, ${first.area}', style: PPText.text(14, weight: 400, color: c.ink2)),
              ]),
            ),
          ]),
        ),
      for (var i = 0; i < rest.length; i += 2) ...[
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _AdoptCard(a: rest[i])),
          const SizedBox(width: 10),
          Expanded(child: i + 1 < rest.length ? _AdoptCard(a: rest[i + 1]) : const SizedBox()),
        ]),
      ],
      const SizedBox(height: 18),
    ]);
  }
}

class _AdoptCard extends StatelessWidget {
  const _AdoptCard({required this.a});
  final AdoptListing a;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return CommCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      onTap: () => Navigator.pushNamed(context, Routes.adoptDetail, arguments: a.id),
      semanticLabel: '${a.name}, ${a.age}, ${a.by}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          AspectRatio(aspectRatio: 1, child: PetShot(name: a.name, species: a.species, spec: a.avatar, radius: 12)),
          if (a.saved) Positioned(right: 8, top: 8, child: PPIcon(PPLineIcons.heartFilled, size: 18, color: c.sos)),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name, style: commName(context), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${a.age} · ${a.by}', style: commSub(context), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}
