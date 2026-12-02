import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/widgets/widgets.dart';
import '../../data/app_services.dart';
import 'community_store.dart';
import 'widgets/common.dart';
import 'widgets/post_card.dart';

/// Community tab (design "Community"): Rooms · Lost & found · Adopt, with a messages button.
class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});
  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  String _seg = 'rooms';

  @override
  Widget build(BuildContext context) {
    final store = context.app.community;
    final unread = store.unreadMessages;
    final body = switch (_seg) {
      'lost' => _LostSection(store: store),
      'adopt' => _AdoptSection(store: store),
      _ => _RoomsSection(store: store, onViewLost: () => setState(() => _seg = 'lost')),
    };
    return PPTabPage(
      title: 'Community',
      actions: [
        PPIconButton(PPIcons.msg, label: unread > 0 ? 'Messages, $unread unread' : 'Messages', badge: unread > 0, onTap: () => Navigator.pushNamed(context, Routes.messages)),
      ],
      children: [
        PPSegmented<String>(options: const [('rooms', 'Rooms'), ('lost', 'Lost & found'), ('adopt', 'Adopt')], value: _seg, fontSize: 14, onChanged: (v) => setState(() => _seg = v)),
        KeyedSubtree(key: ValueKey(_seg), child: PPEnter(child: body)),
      ],
    );
  }
}

// ------------------------------------------------------------------ Rooms

class _RoomsSection extends StatelessWidget {
  const _RoomsSection({required this.store, required this.onViewLost});
  final CommunityStore store;
  final VoidCallback onViewLost;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final urgent = store.nearbyLost(limit: 1).where((l) => l.isLost).firstOrNull;
    final live = store.liveJob;
    final rooms = store.rooms.toList()..sort((a, b) => (b.joined ? 1 : 0).compareTo(a.joined ? 1 : 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (urgent != null) ...[
        _LostBanner(l: urgent, onView: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: urgent.id), onAll: onViewLost),
        const SizedBox(height: 16),
      ],
      if (live != null) ...[
        _LiveJobCard(job: live, store: store),
        const SizedBox(height: 16),
      ],
      Row(children: [
        Expanded(child: _Shortcut(icon: PPIcons.house, title: 'Sitters', sub: 'Walkers near you', bg: c.skySoft, fg: c.skyText, onTap: () => Navigator.pushNamed(context, Routes.sitters))),
        const SizedBox(width: 10),
        Expanded(
          child: _Shortcut(
            icon: PPIcons.tag,
            title: 'Pet tag',
            sub: 'QR for the collar',
            bg: c.leafSoft,
            fg: c.leaf,
            onTap: () {
              final p = context.appRead.pets.active;
              if (p == null) return toastPP(context, 'Add a pet first');
              Navigator.pushNamed(context, Routes.tag, arguments: p.id);
            },
          ),
        ),
      ]),
      const SizedBox(height: 22),
      const PPSectionHeader('Your rooms'),
      const SizedBox(height: 10),
      SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: rooms.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _RoomCard(room: rooms[i]),
        ),
      ),
      const SizedBox(height: 22),
      const PPSectionHeader('Popular today'),
      const SizedBox(height: 10),
      for (final p in store.popular()) ...[
        PostCard(post: p, roomName: store.room(p.roomId)?.name, onOpen: () => Navigator.pushNamed(context, Routes.room, arguments: p.roomId)),
        const SizedBox(height: 12),
      ],
      Text('Be kind. Tips from other owners are not medical advice.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
    ]);
  }
}

class _LostBanner extends StatelessWidget {
  const _LostBanner({required this.l, required this.onView, required this.onAll});
  final LostPet l;
  final VoidCallback onView, onAll;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      color: c.redSoft,
      padding: const EdgeInsets.all(14),
      onTap: onView,
      semanticLabel: 'Lost near you: ${l.name}',
      child: Row(children: [
        Ping(child: OtherPetAvatar(l.avatar, size: 56, background: c.surface, label: '${l.name}, missing ${speciesLabel(l.species).toLowerCase()}')),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LOST NEAR YOU · ${distLabel(context, l.distKm).toUpperCase()}', style: PPText.overline.copyWith(color: c.redText)),
            Text(l.name, style: PPText.bodyStrong.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('Last seen ${l.area}, ${Fmt.ago(l.when)}', style: PPText.caption.copyWith(color: c.redText), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: 8),
        PPPillButton('View', background: c.surface, color: c.redText, height: 40, onTap: onView),
      ]),
    );
  }
}

class _LiveJobCard extends StatelessWidget {
  const _LiveJobCard({required this.job, required this.store});
  final SitterJob job;
  final CommunityStore store;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final s = store.sitter(job.sitterId);
    final last = job.updates.firstOrNull;
    return PPCard(
      onTap: () => Navigator.pushNamed(context, Routes.sitterJob, arguments: job.id),
      semanticLabel: 'Live booking with ${s?.name ?? 'your sitter'}',
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        PersonAvatar(s?.initials ?? '?', color: s == null ? c.leaf : hexColor(s.color), size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: c.leaf, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('HAPPENING NOW', style: PPText.overline.copyWith(color: c.leaf)),
            ]),
            Text('${s?.firstName ?? 'Sitter'} with ${job.petNames}', style: PPText.bodyStrong.copyWith(color: c.ink)),
            if (last != null) Text(last.text, style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        PPIcon(PPIcons.chev, size: 18, color: c.muted),
      ]),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.title, required this.sub, required this.bg, required this.fg, required this.onTap});
  final String icon, title, sub;
  final Color bg, fg;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPCard(
      onTap: onTap,
      semanticLabel: title,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        PPIconBox(icon, background: bg, color: fg),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PPText.bodyStrong.copyWith(color: c.ink)),
            Text(sub, style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({required this.room});
  final Room room;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final (Color bg, Color fg) = switch (room.style) {
      0 => (c.ink, c.onInk),
      1 => (c.tanSoft, c.ink),
      2 => (c.skySoft, c.ink),
      _ => (c.leafSoft, c.ink),
    };
    final m = room.members >= 1000 ? '${(room.members / 1000).toStringAsFixed(1)}k' : '${room.members}';
    return PPTap(
      onTap: () => Navigator.pushNamed(context, Routes.room, arguments: room.id),
      semanticLabel: '${room.name}, $m members',
      child: Container(
        width: 150,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(room.name, style: PPText.bodyStrong.copyWith(color: fg, height: 1.25), maxLines: 2, overflow: TextOverflow.ellipsis),
          Row(children: [
            Expanded(child: Text('$m members', style: PPText.caption.copyWith(color: fg.withValues(alpha: .85)))),
            if (room.joined) PPIcon(PPIcons.check, size: 14, color: fg),
          ]),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Lost & found

class _LostSection extends StatefulWidget {
  const _LostSection({required this.store});
  final CommunityStore store;
  @override
  State<_LostSection> createState() => _LostSectionState();
}

class _LostSectionState extends State<_LostSection> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = widget.store;
    final all = store.openLost();
    final list = store.openLost(filter: _filter);
    final pet = context.app.pets.active;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _LostMap(items: all.take(4).toList()),
      const SizedBox(height: 14),
      Row(children: [
        for (final f in const [('all', 'All'), ('lost', 'Lost'), ('found', 'Found')]) ...[
          if (f.$1 != 'all') const SizedBox(width: 8),
          PPChip(f.$2, selected: _filter == f.$1, expand: false, height: 38, onTap: () => setState(() => _filter = f.$1)),
        ],
      ]),
      const SizedBox(height: 12),
      if (list.isEmpty) const PPEmpty('Nothing here right now. Good news!'),
      for (final l in list) ...[
        PPCard(
          padding: const EdgeInsets.all(14),
          onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: l.id),
          semanticLabel: '${l.isLost ? 'Lost' : 'Found'}: ${l.name}',
          child: Row(children: [
            OtherPetAvatar(l.avatar, size: 60, background: l.isLost ? c.redSoft : c.leafSoft, label: l.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [lostBadge(context, l), if (l.mine) ...[const SizedBox(width: 6), PPBadge('YOURS', background: c.ground, color: c.ink2, height: 22)]]),
                const SizedBox(height: 4),
                Text(l.name, style: PPText.bodyStrong.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('${l.area} · ${distLabel(context, l.distKm)} · ${Fmt.ago(l.when)}', style: PPText.caption.copyWith(color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            PPIcon(PPIcons.chev, size: 18, color: c.muted),
          ]),
        ),
        const SizedBox(height: 12),
      ],
      const SizedBox(height: 4),
      PPButton('Report a lost or found pet', kind: PPButtonKind.strong, height: 54, onTap: () => _pickReport(context)),
      const SizedBox(height: 12),
      if (pet != null)
        PPTap(
          onTap: () => Navigator.pushNamed(context, Routes.tag, arguments: pet.id),
          semanticLabel: '${pet.name}\'s QR tag',
          child: Text('${pet.name}\'s QR tag lets anyone who finds ${pet.sex == 'f' ? 'her' : 'him'} call you in one tap.',
              textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted, decoration: TextDecoration.underline, decorationColor: c.line)),
        ),
    ]);
  }

  Future<void> _pickReport(BuildContext context) async {
    final kind = await showPPSheet<String>(
      context,
      title: 'What happened?',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPButton('My pet is lost', kind: PPButtonKind.primary, icon: PPIcons.search, onTap: () => Navigator.pop(ctx, 'lost')),
        const SizedBox(height: 10),
        PPButton('I found a pet', kind: PPButtonKind.outline, icon: PPIcons.heart, onTap: () => Navigator.pop(ctx, 'found')),
      ]),
    );
    if (kind != null && context.mounted) Navigator.pushNamed(context, Routes.reportLost, arguments: kind);
  }
}

/// Simple illustrated map with pins (design: lost & found map).
class _LostMap extends StatelessWidget {
  const _LostMap({required this.items});
  final List<LostPet> items;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final ground = c.isDark ? c.soft : const Color(0xFFDDE7CF);
    final block = c.isDark ? c.line : const Color(0xFFCBDAB9);
    final road = c.isDark ? c.surface : Colors.white;
    const spots = [Alignment(.35, -.55), Alignment(-.62, .35), Alignment(.72, .5), Alignment(-.2, -.7)];
    return Semantics(
      label: 'Map of lost and found pets near you',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 180,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _MapPainter(ground, block, road))),
            Align(
              alignment: const Alignment(0, 0),
              child: Ping(color: c.sky, child: Container(width: 20, height: 20, decoration: BoxDecoration(color: c.sky, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)))),
            ),
            for (var i = 0; i < items.length && i < spots.length; i++)
              Align(
                alignment: spots[i],
                child: PPTap(
                  onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: items[i].id),
                  semanticLabel: items[i].name,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(color: items[i].isLost ? c.red : c.leaf, shape: BoxShape.circle),
                    child: OtherPetAvatar(items[i].avatar, size: 40, background: items[i].isLost ? c.redSoft : c.leafSoft, label: items[i].name),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.ground, this.block, this.road);
  final Color ground, block, road;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = ground);
    final b = Paint()..color = block;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .06, 20, s.width * .2, 50), const Radius.circular(10)), b);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .55, 110, s.width * .17, 50), const Radius.circular(10)), b);
    final r = Paint()
      ..color = road
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, s.height * .67), Offset(s.width, s.height * .39), r..strokeWidth = 14);
    canvas.drawLine(Offset(s.width * .34, 0), Offset(s.width * .49, s.height), r..strokeWidth = 10);
    canvas.drawLine(Offset(s.width * .69, 0), Offset(s.width * .8, s.height), r..strokeWidth = 8);
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.ground != ground || old.road != road;
}

// ------------------------------------------------------------------ Adopt

class _AdoptSection extends StatelessWidget {
  const _AdoptSection({required this.store});
  final CommunityStore store;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final list = store.adopt;
    final rows = <Widget>[];
    for (var i = 0; i < list.length; i += 2) {
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _AdoptCard(a: list[i])),
          const SizedBox(width: 12),
          Expanded(child: i + 1 < list.length ? _AdoptCard(a: list[i + 1]) : const SizedBox()),
        ]),
      ));
      rows.add(const SizedBox(height: 12));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...rows,
      Text('Listings come from rescues and owners. Never pay before meeting the pet in person.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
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
      padding: const EdgeInsets.all(12),
      onTap: () => Navigator.pushNamed(context, Routes.adoptDetail, arguments: a.id),
      semanticLabel: '${a.name}, ${a.age}, ${a.by}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: c.ground, borderRadius: BorderRadius.circular(16)),
          child: Stack(children: [
            Center(child: OtherPetAvatar(a.avatar.copyWith(mood: a.avatar.mood == 'sleepy' ? 'sleepy' : 'happy'), size: 100, background: c.ground, label: a.name)),
            if (a.saved) Positioned(right: 6, top: 0, child: PPIcon(PPIcons.heartFilled, size: 18, color: c.red)),
          ]),
        ),
        const SizedBox(height: 8),
        Text(a.name, style: PPText.bodyStrong.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
        Text('${a.age} · ${a.by}', style: PPText.caption.copyWith(color: c.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}
