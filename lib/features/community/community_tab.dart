import 'package:material_ui/material_ui.dart';

import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'community_store.dart';
import 'screens/breeding.dart';
import 'widgets/common.dart';
import 'widgets/post_card.dart';

/// Community tab (design 30–33): Rooms · Lost & found · Adopt · Breeding, with a messages button.
class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});
  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  String _seg = 'rooms';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final unread = store.unreadMessages;
    final body = switch (_seg) {
      'lost' => _LostSection(store: store),
      'adopt' => _AdoptSection(store: store),
      'breed' => BreedSection(store: store),
      _ => _RoomsSection(store: store),
    };
    return PPTabPage(
      title: 'Community',
      gap: 0,
      header: SizedBox(
        height: 64,
        child: Row(children: [
          Expanded(child: Text('Community', style: PPText.d1.copyWith(color: c.ink))),
          PPIconButton(PPIcons.chat, label: unread > 0 ? 'Messages, $unread unread' : 'Messages', badge: unread > 0, onTap: () => Navigator.pushNamed(context, Routes.messages)),
        ]),
      ),
      children: [
        EdgeScroll(children: [
          for (final (k, n) in const [('rooms', 'Rooms'), ('lost', 'Lost & found'), ('adopt', 'Adopt'), ('breed', 'Breeding')])
            PPChip(n, selected: _seg == k, expand: false, onTap: () => setState(() => _seg = k)),
        ]),
        KeyedSubtree(key: ValueKey(_seg), child: PPEnter(child: body)),
      ],
    );
  }
}

// ------------------------------------------------------------------ Rooms (design 30)

class _RoomsSection extends StatelessWidget {
  const _RoomsSection({required this.store});
  final CommunityStore store;

  void _browse(BuildContext context) => showPPSheet(
        context,
        title: 'All rooms',
        builder: (ctx) => ListenableBuilder(
          listenable: ctx.appRead.community,
          builder: (ctx, _) {
            final s = ctx.appRead.community;
            return PPGroup(children: [
              for (final r in s.rooms)
                PPListRow(
                  leading: PetShot(name: r.face, size: 40),
                  title: r.name,
                  subtitle: '${thousands(r.members)} members',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.pushNamed(context, Routes.room, arguments: r.id);
                  },
                  trailing: PPPillButton(
                    r.joined ? 'Joined' : 'Join',
                    icon: r.joined ? PPIcons.check : PPIcons.plus,
                    background: r.joined ? ctx.pp.mossT : ctx.pp.soft,
                    color: r.joined ? ctx.pp.moss : ctx.pp.ink,
                    onTap: () => s.toggleJoin(r.id),
                  ),
                ),
            ]);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final joined = store.rooms.where((r) => r.joined).toList();
    final rooms = joined.isEmpty ? store.rooms : joined;
    final feed = joined.isEmpty ? store.popular() : store.feed();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      const SampleNote(),
      Sect(joined.isEmpty ? 'Rooms to join' : 'Your rooms', action: 'Browse all', onAction: () => _browse(context)),
      EdgeScroll(gap: 10, children: [for (final r in rooms) _RoomCard(room: r)]),
      Sect(joined.isEmpty ? 'Popular today' : 'From your rooms'),
      for (var i = 0; i < feed.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        PostCard(key: ValueKey(feed[i].id), post: feed[i], roomName: store.room(feed[i].roomId)?.name, onOpen: () => Navigator.pushNamed(context, Routes.room, arguments: feed[i].roomId)),
      ],
      if (feed.isEmpty) const PPEmpty('No posts yet. Open a room and say hello.'),
    ]);
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({required this.room});
  final Room room;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final bg = switch (room.style % 4) { 0 => c.amberT, 1 => c.skyT, 2 => c.sageT, _ => c.clayT };
    return PPTap(
      onTap: () => Navigator.pushNamed(context, Routes.room, arguments: room.id),
      semanticLabel: '${room.name}, ${thousands(room.members)} members${room.fresh > 0 ? ', ${room.fresh} new' : ''}',
      child: Container(
        width: 156,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            room.face.isEmpty ? PPIconBox(PPIcons.users, background: c.surface, color: c.ink, size: 44, radius: 22, solid: true) : PetShot(name: room.face, size: 44, tintColor: colorHex(bg)),
            const SizedBox(width: 6),
            const Spacer(),
            if (room.fresh > 0) Flexible(flex: 100, child: PPBadge.ink(context, '${room.fresh} new')),
          ]),
          const SizedBox(height: 12),
          Text(room.name, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text('${thousands(room.members)} members', style: PPText.xs.copyWith(color: c.muted)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Lost & found (design 31)

class _LostSection extends StatefulWidget {
  const _LostSection({required this.store});
  final CommunityStore store;
  @override
  State<_LostSection> createState() => _LostSectionState();
}

class _LostSectionState extends State<_LostSection> {
  String _filter = 'all';
  int _radius = 1; // index into the radius choices

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final mi = app.region.distanceUnit == 'mi';
    final radii = mi ? const [1.0, 2.0, 5.0] : const [2.0, 3.0, 8.0];
    final maxKm = radii[_radius] * (mi ? 1.609344 : 1);
    bool near(LostPet l) => l.distKm <= maxKm + 0.001;
    final all = widget.store.openLost().where(near).toList()..sort((a, b) => a.distKm.compareTo(b.distKm));
    final list = all.where((l) => _filter == 'all' || l.kind == _filter).toList();
    final pet = app.pets.active;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      _LostMap(items: list.take(4).toList(), chip: 'Within ${radii[_radius].toStringAsFixed(0)} ${mi ? 'mi' : 'km'}', onChip: () => setState(() => _radius = (_radius + 1) % radii.length)),
      const SizedBox(height: 12),
      Row(children: [
        for (final (k, n) in const [('all', 'All'), ('lost', 'Lost'), ('found', 'Found')]) ...[
          if (k != 'all') const SizedBox(width: 8),
          PPChip(n, selected: _filter == k, expand: false, onTap: () => setState(() => _filter = k)),
        ],
        const Spacer(),
        PPLink('+ Report', size: 13, onTap: () => Navigator.pushNamed(context, Routes.reportLost, arguments: 'lost')),
      ]),
      const SizedBox(height: 12),
      if (list.isEmpty) const PPEmpty('Nothing here right now. Good news!'),
      for (var i = 0; i < list.length; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        LostCard(l: list[i]),
      ],
      if (pet != null) ...[
        const SizedBox(height: 18),
        Center(child: PPLink('${pet.name}\'s QR tag helps anyone who finds ${pet.sex == 'f' ? 'her' : 'him'} reach you', onTap: () => Navigator.pushNamed(context, Routes.tag, arguments: pet.id))),
      ],
      const SizedBox(height: 18),
      const SampleNote(),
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
    final own = l.petId == null ? null : context.app.pets.byId(l.petId);
    return PPCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: l.id),
      semanticLabel: '${l.isLost ? 'Lost' : 'Found'}: ${l.title}',
      child: Row(children: [
        PetShot(name: l.name, species: l.species, spec: l.avatar, photo: l.photo ?? own?.photoPath, size: 64, radius: 16),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [lostBadge(context, l), if (l.mine) ...[const SizedBox(width: 6), PPBadge.plain(context, 'Yours')]]),
            const SizedBox(height: 4),
            Text(l.title, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${l.area} · ${distLabel(context, l.distKm)} · ${agoLong(l.when)}', style: PPText.xs.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: 8),
        PPIcon(PPIcons.chev, size: 18, color: c.ink),
      ]),
    );
  }
}

/// The neighbourhood map with up to four pet pins, "you are here" and the distance chip.
class _LostMap extends StatelessWidget {
  const _LostMap({required this.items, required this.chip, required this.onChip});
  final List<LostPet> items;
  final String chip;
  final VoidCallback onChip;
  static const _spots = [Offset(196, 58), Offset(56, 108), Offset(100, 30), Offset(272, 128)];

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      height: 210,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, b) {
        final k = b.maxWidth / 350;
        return Stack(children: [
          Positioned.fill(child: Semantics(label: 'Map of lost and found pets near you', child: const MapArt())),
          Positioned(
            left: 158 * k,
            top: 96,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: c.sky,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [BoxShadow(color: c.sky.withValues(alpha: .2), spreadRadius: 8)],
              ),
            ),
          ),
          for (var i = 0; i < items.length && i < _spots.length; i++)
            Positioned(
              left: _spots[i].dx * k,
              top: _spots[i].dy,
              child: PPTap(
                onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: items[i].id),
                semanticLabel: items[i].title,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: items[i].isLost ? c.clay : c.moss, width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 14, spreadRadius: -6, offset: Offset(0, 6))],
                  ),
                  child: PetShot(name: items[i].name, species: items[i].species, spec: items[i].avatar, photo: items[i].photo, size: 38),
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
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  PPIcon(PPIcons.nav, size: 14, color: c.ink),
                  const SizedBox(width: 6),
                  Text(chip, style: PPText.text(12.5, weight: 600, color: c.ink)),
                ]),
              ),
            ),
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
    final list = store.adopt.where((a) => switch (_filter) { 'dog' => a.species == 'dog', 'cat' => a.species == 'cat', 'small' => a.small, _ => true }).toList();
    final first = list.isEmpty ? null : list.first;
    final rest = list.skip(1).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (k, n) in const [('all', 'All'), ('dog', 'Dogs'), ('cat', 'Cats'), ('small', 'Small pets')]) PPChip(n, selected: _filter == k, expand: false, onTap: () => setState(() => _filter = k)),
      ]),
      const SizedBox(height: 12),
      if (first == null) const PPEmpty('No pets in this group right now.'),
      if (first != null)
        PPTap(
          onTap: () => Navigator.pushNamed(context, Routes.adoptDetail, arguments: first.id),
          semanticLabel: '${first.name}, ${first.breed}, ${first.age}',
          child: Container(
            decoration: BoxDecoration(color: c.amberT, borderRadius: BorderRadius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: PetShot(name: first.name, species: first.species, spec: first.avatar, size: 210, tint: false)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(first.name, style: PPText.d3.copyWith(color: c.ink)),
                    const SizedBox(height: 4),
                    Text('${first.breed} · ${first.age} · ${first.by}, ${first.area}', style: PPText.sm.copyWith(color: c.ink2)),
                  ]),
                ),
              ]),
              Positioned(left: 16, top: 16, child: PPBadge.ink(context, 'Featured')),
              Positioned(
                right: 14,
                top: 14,
                child: PPIconButton(first.saved ? PPIcons.heartFilled : PPIcons.heart,
                    label: first.saved ? 'Saved' : 'Save', size: 38, iconSize: 18, color: first.saved ? c.sos : c.ink, onTap: () => store.toggleSaved(first.id)),
              ),
            ]),
          ),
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
      const SampleNote(),
    ]);
  }
}

class _AdoptCard extends StatelessWidget {
  const _AdoptCard({required this.a});
  final AdoptListing a;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      onTap: () => Navigator.pushNamed(context, Routes.adoptDetail, arguments: a.id),
      semanticLabel: '${a.name}, ${a.age}, ${a.by}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          AspectRatio(aspectRatio: 1, child: PetShot(name: a.name, species: a.species, spec: a.avatar, radius: 16)),
          if (a.saved) Positioned(right: 8, top: 8, child: PPIcon(PPIcons.heartFilled, size: 18, color: c.sos)),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${a.age} · ${a.by}', style: PPText.xs.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}
