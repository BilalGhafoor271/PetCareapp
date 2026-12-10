import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import '../widgets/common.dart';

/// An adoption listing (design 39). Args: String adoptId.
class AdoptDetailScreen extends StatelessWidget {
  const AdoptDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final a = store.adoptById(routeArg(context));
    if (a == null) return const PPSubPage(title: 'Adopt', children: [PPEmpty('This pet has found a home.')]);
    final facts = [('Age', a.age), ('Size', a.size), ('Sex', a.sexLabel)].where((f) => f.$2.isNotEmpty).toList();
    return PPSubPage(
      title: a.name,
      subtitle: a.by,
      gap: 10,
      trailing: PPIconButton(a.saved ? PPIcons.heartFilled : PPIcons.heart, label: a.saved ? 'Saved' : 'Save', color: a.saved ? c.sos : c.ink, onTap: () {
        store.toggleSaved(a.id);
        toastPP(context, a.saved ? 'Saved to favourites' : 'Removed from favourites');
      }),
      bottom: PPGoButton('Ask about adopting ${a.name}', onTap: () {
        final t = store.threadFor(type: 'adopt', peerId: a.id, peerName: a.by, about: a.name);
        Navigator.pushNamed(context, Routes.thread, arguments: t.id);
      }),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(color: c.amberT, borderRadius: BorderRadius.circular(30)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PPBadge('Looking for a home', background: c.surface, color: c.ink2),
            Transform.translate(offset: const Offset(0, -6), child: Center(child: PetShot(name: a.name, species: a.species, spec: a.avatar, size: 210, tint: false))),
            Text(a.name, style: PPText.d2.copyWith(color: c.ink)),
            const SizedBox(height: 4),
            Text('${a.breed} · ${a.age} · ${a.area}', style: PPText.sm.copyWith(color: c.ink2)),
          ]),
        ),
        if (facts.isNotEmpty)
          Row(children: [
            for (var i = 0; i < facts.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: PPCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Text(facts[i].$1, style: PPText.xs.copyWith(color: c.muted)),
                    const SizedBox(height: 4),
                    Text(facts[i].$2, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ),
            ],
          ]),
        PPCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.desc, style: PPText.p.copyWith(color: c.ink)),
            if (a.traits.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final t in a.traits) TickTag(t)]),
            ],
          ]),
        ),
        PPGroup(children: [
          PPListRow(
            leading: PPIconBox(PPIcons.home2, background: c.soft, color: c.ink),
            title: a.by,
            subtitle: [a.area, if (a.distKm > 0) distLabel(context, a.distKm), if (a.replies.isNotEmpty) 'replies in ${a.replies}'].join(' · '),
          ),
        ]),
        const PPNotice('Never pay before meeting the pet in person.', kind: PPNoticeKind.amber, icon: PPIcons.alert),
        Padding(padding: const EdgeInsets.only(top: 6), child: PPLink('Report this listing', onTap: () => showReportSheet(context, kind: 'adopt', ref: a.id, by: a.by))),
      ],
    );
  }
}

/// All chats (design 41): rescues, lost-pet posters, neighbours.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final q = _q.text.trim().toLowerCase();
    final list = store.sortedThreads
        .where((t) => q.isEmpty || [t.peerName, t.pet, t.about, ...t.msgs.map((m) => m.text)].any((s) => s.toLowerCase().contains(q)))
        .toList();
    return PPSubPage(
      title: 'Messages',
      gap: 0,
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 40),
      children: [
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
          child: Row(children: [
            PPIcon(PPIcons.search, size: 18, color: c.ink),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _q,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                cursorColor: c.ink,
                style: PPText.text(15.5, color: c.ink),
                decoration: InputDecoration(
                  hintText: 'Search messages',
                  hintStyle: PPText.text(15.5, color: c.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          PPEmpty(q.isEmpty ? 'No messages yet. Message a rescue or a lost-pet post from its page.' : 'No messages match "${_q.text.trim()}".')
        else
          PPGroup(
            inset: 72,
            children: [
              for (final t in list)
                PPTap(
                  onTap: () => Navigator.pushNamed(context, Routes.thread, arguments: t.id),
                  semanticLabel: t.pet.isEmpty ? t.peerShort : '${t.peerShort}, ${t.pet}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Row(children: [
                      PersonPic(name: t.peerShort, size: 46, petName: t.pet.isEmpty ? null : t.pet, petSpecies: _petSpecies(store, t)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.pet.isEmpty ? t.peerShort : '${t.peerShort} · ${t.pet}', style: PPText.text(15, weight: t.unread > 0 ? 700 : 600, color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(
                            t.last == null ? (t.about.isEmpty ? 'Say hello' : 'About ${t.about}') : '${t.last!.mine ? 'You: ' : ''}${t.last!.text.isEmpty && t.last!.photo != null ? 'Photo' : t.last!.text}',
                            style: PPText.text(12.5, color: c.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      if (t.unread > 0) PPBadge.ink(context, '${t.unread}') else if (t.last != null) Text(agoShort(t.last!.t), style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 12),
        const PPNotice('Never share bank details or passwords in chat.', kind: PPNoticeKind.amber, icon: PPIcons.alert),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Species of the pet shown next to a person (for the photo fallback).
String _petSpecies(CommunityStore s, MsgThread t) => switch (t.peerType) {
      'adopt' => s.adoptById(t.peerId)?.species ?? 'dog',
      'lost' => s.lostById(t.peerId)?.species ?? 'dog',
      'breed' => s.breedById(t.peerId)?.species ?? 'dog',
      _ => 'dog',
    };

/// One chat (design 42). Args: String threadId. Nobody answers automatically: it is a sample conversation.
class ThreadScreen extends StatefulWidget {
  const ThreadScreen({super.key});
  @override
  State<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<ThreadScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  int _lastCount = -1;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String id) async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    if (!await CommunitySafety.check(context, t) || !mounted) return;
    context.appRead.community.send(id, t);
    _text.clear();
  }

  Future<void> _photo(String id) async {
    if (!await CommunitySafety.check(context, '') || !mounted) return;
    final p = await pickCommunityPhoto(context);
    if (p != null && mounted) context.appRead.community.send(id, '', photo: p);
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: PPMotion.standard);
      });

  void _openListing(CommunityStore store, MsgThread t) {
    final route = switch (t.peerType) {
      'adopt' when store.adoptById(t.peerId) != null => Routes.adoptDetail,
      'breed' when store.breedById(t.peerId) != null => Routes.breedDetail,
      'lost' when store.lostById(t.peerId) != null => Routes.lostDetail,
      _ => null,
    };
    if (route != null) Navigator.pushNamed(context, route, arguments: t.peerId);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final t = store.thread(routeArg(context));
    if (t == null) return const PPSubPage(title: 'Messages', children: [PPEmpty('We couldn\'t find that chat.')]);
    if (t.unread > 0) WidgetsBinding.instance.addPostFrameCallback((_) => store.markRead(t.id));
    if (t.msgs.length != _lastCount) {
      _lastCount = t.msgs.length;
      _toBottom();
    }
    final about = t.peerType == 'neighbour' && t.pet.isNotEmpty && t.about.isNotEmpty ? 'About ${t.pet} and ${t.about}' : (t.about.isEmpty ? '' : 'About ${t.about}');
    final lastMine = t.msgs.lastIndexWhere((m) => m.mine);
    final read = lastMine >= 0 && lastMine < t.msgs.length - 1;
    final meet = t.meet;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: SizedBox(
              height: 52,
              child: Row(children: [
                PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.maybePop(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(t.peerShort, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (about.isNotEmpty) Text(about, style: PPText.text(12, color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const SizedBox(width: 10),
                PPTap(
                  onTap: () => _openListing(store, t),
                  semanticLabel: t.pet.isEmpty ? t.peerShort : 'See ${t.pet}',
                  child: PersonPic(name: t.peerShort, size: 42, petName: t.pet.isEmpty ? null : t.pet, petSpecies: _petSpecies(store, t)),
                ),
                PPIconButton(PPIcons.more, label: 'Report or block', background: Colors.transparent, onTap: () => CommunitySafety.actions(context, name: t.peerName, kind: 'thread', ref: t.id, what: 'chat')),
              ]),
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              children: [
                if (t.msgs.isEmpty) Padding(padding: const EdgeInsets.only(top: 40), child: PPEmpty('Say hello to ${t.peerShort.split(' ').first}.')),
                for (var i = 0; i < t.msgs.length; i++) ...[
                  if (i == 0 || t.msgs[i].t.difference(t.msgs[i - 1].t).inMinutes > 60)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 0, 14),
                      child: Text('${Fmt.dayLabel(t.msgs[i].t)} · ${Fmt.time(t.msgs[i].t)}', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
                    )
                  else
                    const SizedBox(height: 8),
                  if (store.hidden.contains('msg|${t.id}|$i'))
                    Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('Message hidden', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)))
                  else if (t.msgs[i].from == 'peer')
                    GestureDetector(
                      onLongPress: () => CommunitySafety.actions(context, name: t.peerName, kind: 'msg', ref: '${t.id}|$i', what: 'message'),
                      child: _Bubble(m: t.msgs[i]),
                    )
                  else
                    _Bubble(m: t.msgs[i]),
                ],
                if (read) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Read', textAlign: TextAlign.right, style: PPText.xs.copyWith(color: c.muted))),
                if (meet != null) ...[
                  const SizedBox(height: 16),
                  PPCard(
                    color: c.sageT,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(children: [
                      PPIconBox(PPIcons.cal, background: c.surface, color: c.ink, solid: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${Fmt.weekday(meet.t)}, ${Fmt.date(meet.t)} · ${Fmt.time(meet.t)}', style: PPText.h4.copyWith(fontSize: 14, color: c.ink)),
                          Text(meet.place, style: PPText.xs.copyWith(color: c.muted)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      PPTap(
                        onTap: () {
                          store.toggleMeetUp(t.id);
                          toastPP(context, meet.added ? 'Saved in this chat' : 'Removed');
                        },
                        semanticLabel: meet.added ? 'Added' : 'Add',
                        selected: meet.added,
                        child: Container(
                          height: 30,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(color: meet.added ? c.btn : c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: meet.added ? Colors.transparent : c.line)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (meet.added) ...[PPIcon(PPIcons.check, size: 14, color: c.btnFg), const SizedBox(width: 4)],
                            Text(meet.added ? 'Added' : 'Add', style: PPText.text(12.5, weight: 600, color: meet.added ? c.btnFg : c.ink)),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ],
              ],
            ),
          ),
          if (store.isBlocked(t.peerName))
            Container(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
              color: c.ground,
              child: Row(children: [
                Expanded(child: Text('You blocked ${t.peerShort}. You can\'t send or get messages.', style: PPText.sm.copyWith(color: c.ink2))),
                PPButton('Unblock', kind: PPButtonKind.outline, height: 40, expand: false, onTap: () => store.unblock(CommunityStore.personKey(t.peerName))),
              ]),
            )
          else
          Container(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 10 + MediaQuery.paddingOf(context).bottom),
            color: c.ground,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                  child: Container(
                    height: 50,
                    padding: const EdgeInsets.only(left: 18, right: 8),
                    decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(t.id),
                          cursorColor: c.ink,
                          style: PPText.text(15.5, color: c.ink),
                          decoration: InputDecoration(
                            hintText: 'Message',
                            hintStyle: PPText.text(15.5, color: c.muted),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      PPTap(onTap: () => _photo(t.id), semanticLabel: 'Send a photo', child: SizedBox(width: 36, height: 36, child: Center(child: PPIcon(PPIcons.image, size: 20, color: c.ink)))),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                PPIconButton(PPIcons.up, label: 'Send', size: 50, iconSize: 22, background: c.btn, color: c.btnFg, border: false, onTap: () => _send(t.id)),
              ]),
              const SizedBox(height: 10),
              Text('Sample conversation · stays on this phone', style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m});
  final Msg m;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    if (m.from == 'sys') {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(m.text, textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)));
    }
    final photo = m.photo != null && File(m.photo!).existsSync() ? m.photo : null;
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width - 40) * .82),
        padding: photo != null && m.text.isEmpty ? const EdgeInsets.all(4) : const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: m.mine ? c.btn : c.surface,
          border: m.mine ? null : Border.all(color: c.line),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(m.mine ? 20 : 6),
            bottomRight: Radius.circular(m.mine ? 6 : 20),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (photo != null) ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.file(File(photo), width: 220, fit: BoxFit.cover)),
          if (m.text.isNotEmpty) Text(m.text, style: PPText.text(14.5, height: 21, color: m.mine ? c.btnFg : c.ink)),
        ]),
      ),
    );
  }
}
