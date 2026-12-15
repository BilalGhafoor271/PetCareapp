import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../community_store.dart';
import '../../../core/icons/line_icons.dart';
import '../widgets/common.dart';
import '../widgets/post_card.dart';

Color roomTint(BuildContext context, Room r) {
  final c = context.pp;
  return switch (r.style % 4) { 0 => c.amberT, 1 => c.skyT, 2 => c.sageT, _ => c.clayT };
}

/// A room (design 34): its posts, likes and replies. Args: String roomId.
class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key});
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  bool _seen = false;

  Future<void> _more(Room room) async {
    final store = context.appRead.community;
    final act = await showPPSheet<String>(
      context,
      title: room.name,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPButton('Share this room', kind: PPButtonKind.secondary, icon: PPIcons.upload, onTap: () => Navigator.pop(ctx, 'share')),
        const SizedBox(height: 8),
        PPButton('Community rules', kind: PPButtonKind.secondary, icon: PPLineIcons.shield, onTap: () => Navigator.pop(ctx, 'rules')),
        const SizedBox(height: 8),
        room.joined
            ? PPButton('Leave room', kind: PPButtonKind.danger, icon: PPIcons.logout, onTap: () => Navigator.pop(ctx, 'leave'))
            : PPButton('Join room', icon: PPIcons.plus, onTap: () => Navigator.pop(ctx, 'join')),
      ]),
    );
    if (!mounted) return;
    switch (act) {
      case 'share':
        shareText('${room.name} on Petlee: ${room.desc}');
      case 'rules':
        await CommunitySafety.showRules(context);
      case 'leave' || 'join':
        store.toggleJoin(room.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final room = store.room(routeArg(context));
    if (room == null) return const PPSubPage(title: 'Room', children: [PPEmpty('This room is no longer here.')]);
    if (!_seen) {
      _seen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => store.markRoomSeen(room.id));
    }
    final posts = store.roomPosts(room.id);
    return PPSubPage(
      title: room.name,
      subtitle: room.members > 0 ? '${thousands(room.members)} members' : room.desc,
      gap: 10,
      trailing: PPIconButton(PPIcons.more, label: 'More', background: Colors.transparent, onTap: () => _more(room)),
      bottom: PPButton('Write a post', icon: PPIcons.edit, onTap: () => Navigator.pushNamed(context, Routes.newPost, arguments: room.id)),
      children: [
        PPCard(
          color: roomTint(context, room),
          child: Row(children: [
            PetShot(name: room.face, size: 44, tintColor: colorHex(roomTint(context, room))),
            const SizedBox(width: 12),
            Expanded(child: Text(room.desc, style: PPText.sm.copyWith(color: c.ink))),
            const SizedBox(width: 12),
            PPTap(
              onTap: () => store.toggleJoin(room.id),
              semanticLabel: room.joined ? 'Joined. Tap to leave' : 'Join',
              child: room.joined ? PPBadge('Joined', background: c.mossT, color: c.moss, icon: PPIcons.check) : PPBadge.ink(context, 'Join'),
            ),
          ]),
        ),
        if (posts.isEmpty) const PPEmpty('No posts yet. Start the chat!'),
        for (var i = 0; i < posts.length; i++) PostCard(key: ValueKey(posts[i].id), post: posts[i], expanded: i == 0 && posts[i].replies.isNotEmpty),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Be kind. Tips from other owners are not medical advice.', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.muted)),
        ),
      ],
    );
  }
}

/// Write a post in a room (design 35). Args: String roomId.
class NewPostScreen extends StatefulWidget {
  const NewPostScreen({super.key});
  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  String? _petId;
  String? _photo;
  String _area = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final String roomId = routeArg(context);
    final t = _text.text.trim();
    if (t.length < 3) return toastPP(context, 'Write a little more first');
    if (!await CommunitySafety.check(context, t) || !mounted) return;
    final app = context.appRead;
    final pet = app.pets.byId(_petId) ?? app.pets.active;
    if (pet == null) return toastPP(context, 'Add a pet first');
    app.community.addPost(roomId: roomId, text: t, by: app.account.firstName, petName: pet.name, avatar: pet.avatar, photo: _photo, area: _area);
    Navigator.pop(context);
    toastPP(context, 'Posted');
  }

  Future<void> _pickArea() async {
    final ctl = TextEditingController(text: _area);
    final ok = await showPPSheet<bool>(
      context,
      title: 'Which area?',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPField(controller: ctl, autofocus: true, icon: PPIcons.pin, hint: 'e.g. Oak Park'),
        const SizedBox(height: 8),
        Text('Only the area name is shown, never your address.', style: PPText.xs.copyWith(color: ctx.pp.muted)),
        const SizedBox(height: 16),
        PPButton('Done', onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    final v = ctl.text.trim();
    disposeAfterSheet([ctl]);
    if (ok == true && mounted) setState(() => _area = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final room = app.community.room(routeArg(context));
    final pets = app.pets.pets;
    _petId ??= app.pets.active?.id;
    final focused = _focus.hasFocus;
    Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 18, 2, 8), child: Text(t, style: PPText.label.copyWith(color: c.ink2)));
    return PPSubPage(
      title: 'New post',
      subtitle: room?.name,
      gap: 0,
      bottom: ValueListenableBuilder(
        valueListenable: _text,
        builder: (_, v, _) => PPButton('Post', onTap: v.text.trim().length >= 3 ? _post : null),
      ),
      children: [
        if (pets.isNotEmpty) ...[
          label('Posting as'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in pets)
              PPTap(
                onTap: () => setState(() => _petId = p.id),
                selected: _petId == p.id,
                semanticLabel: '${app.account.firstName} and ${p.name}',
                child: AnimatedContainer(
                  duration: PPMotion.select,
                  height: 44,
                  padding: const EdgeInsets.fromLTRB(4, 0, 15, 0),
                  decoration: BoxDecoration(
                    color: _petId == p.id ? c.btn : c.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _petId == p.id ? Colors.transparent : c.line),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    PetShot(name: p.name, species: p.species, spec: p.avatar, photo: p.photoPath, size: 34, tintColor: p.photoBg),
                    const SizedBox(width: 8),
                    Text('${app.account.firstName} and ${p.name}', style: PPText.text(13.5, weight: 600, color: _petId == p.id ? c.btnFg : c.ink)),
                  ]),
                ),
              ),
          ]),
        ],
        label('Your post'),
        GestureDetector(
          onTap: () => _focus.requestFocus(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: focused ? c.ink : c.line),
              boxShadow: focused ? [BoxShadow(color: PPColors.yolk.withValues(alpha: .35), spreadRadius: 4)] : null,
            ),
            child: TextField(
              controller: _text,
              focusNode: _focus,
              autofocus: true,
              maxLines: null,
              minLines: 1,
              keyboardType: TextInputType.multiline,
              cursorColor: c.ink,
              style: PPText.text(15.5, height: 22.5, color: c.ink),
              decoration: InputDecoration(
                hintText: 'Ask a question or share a tip',
                hintStyle: PPText.text(15.5, height: 22.5, color: c.muted),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          PPChip(_photo == null ? 'Photo' : 'Photo added', icon: PPIcons.image, selected: _photo != null, expand: false, onTap: () async {
            if (_photo != null) return setState(() => _photo = null);
            final p = await pickCommunityPhoto(context);
            if (p != null && mounted) setState(() => _photo = p);
          }),
          PPChip(_area.isEmpty ? 'Area' : _area, icon: PPIcons.pin, selected: _area.isNotEmpty, expand: false, onTap: _pickArea),
        ]),
        if (_photo != null && File(_photo!).existsSync()) ...[
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.file(File(_photo!), height: 160, width: double.infinity, fit: BoxFit.cover)),
        ],
        const SizedBox(height: 16),
        const PPNotice('Please don\'t share phone numbers or home addresses. For health worries, Petlee AI can help first.', kind: PPNoticeKind.plain, icon: PPIcons.lock),
      ],
    );
  }
}
