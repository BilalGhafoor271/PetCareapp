import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import '../widgets/common.dart';

/// An adoption listing. Args: String adoptId.
class AdoptDetailScreen extends StatelessWidget {
  const AdoptDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final a = store.adoptById(routeArg(context));
    if (a == null) return const PPSubPage(title: 'Adopt', children: [PPEmpty('This pet has found a home.')]);
    return PPSubPage(
      title: a.name,
      subtitle: a.by,
      trailing: PPIconButton(a.saved ? PPIcons.heartFilled : PPIcons.heart, label: a.saved ? 'Saved' : 'Save', background: Colors.transparent, color: a.saved ? c.red : c.ink, onTap: () => store.toggleSaved(a.id)),
      bottom: PPButton('Ask about adopting ${a.name}', icon: PPIcons.msg, onTap: () {
        final t = store.threadFor(type: 'adopt', peerId: a.id, peerName: a.by, about: a.name);
        Navigator.pushNamed(context, Routes.thread, arguments: t.id);
      }),
      children: [
        PPEnter(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(color: c.amberSoft, borderRadius: BorderRadius.circular(28)),
            child: Column(children: [
              OtherPetAvatar(a.avatar.copyWith(mood: 'happy'), size: 150, background: c.surface, label: a.name),
              const SizedBox(height: 12),
              Text('LOOKING FOR A HOME', style: PPText.overline.copyWith(color: c.amberText)),
              Text(a.name, style: PPText.screenTitle.copyWith(color: c.ink)),
              Text('${a.breed} · ${a.age} · ${a.area}', style: PPText.caption.copyWith(color: c.ink2)),
            ]),
          ),
        ),
        PPCard(child: Text(a.desc, style: PPText.body.copyWith(color: c.ink))),
        if (a.traits.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final t in a.traits) PPBadge(t, background: c.leafSoft, color: c.leaf)]),
        PPCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            PPListRow(divider: false, leading: PPIconBox(PPIcons.house, background: c.ground, color: c.ink2), title: a.by, subtitle: a.area),
            PPListRow(leading: PPIconBox(PPIcons.paw, background: c.ground, color: c.ink2), title: speciesLabel(a.species), subtitle: a.breed),
          ]),
        ),
        Text('Never pay before meeting the pet in person.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
        Center(
          child: PPTap(onTap: () => showReportSheet(context, kind: 'adopt', ref: a.id), semanticLabel: 'Report this listing', child: Text('Report this listing', style: PPText.label.copyWith(color: c.muted))),
        ),
      ],
    );
  }
}

String _peerIcon(String type) => switch (type) { 'sitter' => PPIcons.house, 'adopt' => PPIcons.heart, 'lost' => PPIcons.search, _ => PPIcons.users };

/// All chats (sitters, rescues, lost-pet posters, neighbours).
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final list = store.sortedThreads;
    return PPSubPage(
      title: 'Messages',
      children: [
        if (list.isEmpty)
          const PPEmpty('No messages yet. Message a sitter or rescue from their page.')
        else
          PPCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < list.length; i++)
                PPListRow(
                  divider: i > 0,
                  minHeight: 68,
                  onTap: () => Navigator.pushNamed(context, Routes.thread, arguments: list[i].id),
                  leading: PPIconBox(_peerIcon(list[i].peerType), background: list[i].unread > 0 ? c.tanSoft : c.ground, color: list[i].unread > 0 ? c.tanText : c.ink2, size: 44, radius: 22),
                  title: list[i].peerName,
                  titleStyle: PPText.text(16, weight: list[i].unread > 0 ? 800 : 700, color: c.ink),
                  subtitle: list[i].last == null ? (list[i].about.isEmpty ? 'Say hello' : 'About ${list[i].about}') : '${list[i].last!.mine ? 'You: ' : ''}${list[i].last!.text}',
                  trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (list[i].last != null) Text(Fmt.ago(list[i].last!.t), style: PPText.caption.copyWith(color: c.muted, fontSize: 12)),
                    if (list[i].unread > 0)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: const Color(0xFFD93A2B), borderRadius: BorderRadius.circular(999)),
                        child: Text('${list[i].unread}', style: PPText.text(12, weight: 800, color: Colors.white)),
                      ),
                  ]),
                ),
            ]),
          ),
        Text('Keep payments in PawPilot and never share bank details in chat.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
      ],
    );
  }
}

/// One chat. Args: String threadId. The other side replies with a canned message after a moment (demo).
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

  void _send(String id) {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    context.appRead.community.send(id, t);
    _text.clear();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: PPMotion.standard);
      });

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
    final sitter = t.peerType == 'sitter' ? store.sitter(t.peerId) : null;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(children: [
              PPIconButton(PPIcons.back, label: 'Back', square: true, background: Colors.transparent, onTap: () => Navigator.maybePop(context)),
              const SizedBox(width: 6),
              sitter != null ? PersonAvatar(sitter.initials, color: hexColor(sitter.color), size: 36) : PPIconBox(_peerIcon(t.peerType), background: c.surface, color: c.ink2, size: 36, radius: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.peerName, style: PPText.headline.copyWith(color: c.ink, fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (t.about.isNotEmpty) Text('About ${t.about}', style: PPText.caption.copyWith(color: c.muted, fontSize: 12)),
                ]),
              ),
              if (sitter != null) PPPillButton('Profile', onTap: () => Navigator.pushNamed(context, Routes.sitter, arguments: sitter.id)),
              if (t.peerType == 'adopt' && store.adoptById(t.peerId) != null) PPPillButton('Pet', onTap: () => Navigator.pushNamed(context, Routes.adoptDetail, arguments: t.peerId)),
              if (t.peerType == 'lost' && store.lostById(t.peerId) != null) PPPillButton('Post', onTap: () => Navigator.pushNamed(context, Routes.lostDetail, arguments: t.peerId)),
            ]),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              children: [
                if (t.msgs.isEmpty) Padding(padding: const EdgeInsets.only(top: 40), child: PPEmpty('Say hello to ${t.peerName.split(' ').first}.')),
                for (var i = 0; i < t.msgs.length; i++) ...[
                  if (i == 0 || t.msgs[i].t.difference(t.msgs[i - 1].t).inMinutes > 60)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('${Fmt.dayLabel(t.msgs[i].t)} · ${Fmt.time(t.msgs[i].t)}', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted, fontSize: 12)),
                    ),
                  _Bubble(m: t.msgs[i]),
                ],
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
            decoration: BoxDecoration(color: c.ground, border: Border(top: BorderSide(color: c.line))),
            child: Row(children: [
              Expanded(child: PPField(controller: _text, hint: 'Message', textInputAction: TextInputAction.send, onSubmitted: (_) => _send(t.id))),
              const SizedBox(width: 8),
              ValueListenableBuilder(
                valueListenable: _text,
                builder: (_, v, _) => PPIconButton(PPIcons.send, label: 'Send', background: v.text.trim().isEmpty ? c.surface : c.tan, color: c.ink, onTap: () => _send(t.id)),
              ),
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
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(m.text, textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)));
    }
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: PPEnter(
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .76),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: m.mine ? c.ink : c.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(m.mine ? 18 : 6),
              bottomRight: Radius.circular(m.mine ? 6 : 18),
            ),
          ),
          child: Text(m.text, style: PPText.text(15.5, color: m.mine ? c.onInk : c.ink)),
        ),
      ),
    );
  }
}
