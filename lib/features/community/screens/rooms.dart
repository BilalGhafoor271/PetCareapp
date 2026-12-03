import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/common.dart';
import '../widgets/post_card.dart';

/// A room: its posts, likes and replies. Args: String roomId.
class RoomScreen extends StatelessWidget {
  const RoomScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final store = context.app.community;
    final room = store.room(routeArg(context));
    if (room == null) return const PPSubPage(title: 'Room', children: [PPEmpty('This room is no longer here.')]);
    final posts = store.roomPosts(room.id);
    return PPSubPage(
      title: room.name,
      subtitle: '${room.members} members',
      bottom: PPButton('Write a post', icon: PPIcons.edit, onTap: () => Navigator.pushNamed(context, Routes.newPost, arguments: room.id)),
      children: [
        PPCard(
          child: Row(children: [
            Expanded(child: Text(room.desc, style: PPText.body.copyWith(color: c.ink2))),
            const SizedBox(width: 10),
            PPPillButton(room.joined ? 'Joined' : 'Join', icon: room.joined ? PPIcons.check : PPIcons.plus, background: room.joined ? c.leafSoft : c.ground, color: room.joined ? c.leaf : c.ink, onTap: () => store.toggleJoin(room.id)),
          ]),
        ),
        if (posts.isEmpty) const PPEmpty('No posts yet. Start the chat!'),
        for (var i = 0; i < posts.length; i++) PPEnter(index: i.clamp(0, 5), child: PostCard(key: ValueKey(posts[i].id), post: posts[i], expanded: true)),
        Text('Be kind. Tips from other owners are not medical advice.', textAlign: TextAlign.center, style: PPText.caption.copyWith(color: c.muted)),
      ],
    );
  }
}

/// Write a post in a room. Args: String roomId.
class NewPostScreen extends StatefulWidget {
  const NewPostScreen({super.key});
  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen> {
  final _text = TextEditingController();
  String? _petId;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _post() {
    final app = context.appRead;
    final roomId = routeArg(context);
    final t = _text.text.trim();
    if (t.length < 3) return toastPP(context, 'Write a little more first');
    final pet = app.pets.byId(_petId) ?? app.pets.active;
    if (pet == null) return toastPP(context, 'Add a pet first');
    app.community.addPost(roomId: roomId, text: t, by: app.account.firstName, petName: pet.name, avatar: pet.avatar);
    Navigator.pop(context);
    toastPP(context, 'Posted');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final room = app.community.room(routeArg(context));
    final pets = app.pets.pets;
    _petId ??= app.pets.active?.id;
    return PPSubPage(
      title: 'New post',
      subtitle: room?.name,
      bottom: ValueListenableBuilder(
        valueListenable: _text,
        builder: (_, v, _) => PPButton('Post', onTap: v.text.trim().length >= 3 ? _post : null),
      ),
      children: [
        if (pets.length > 1) ...[
          Text('Posting as', style: PPText.label.copyWith(color: c.ink)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in pets)
              PPTap(
                onTap: () => setState(() => _petId = p.id),
                selected: _petId == p.id,
                semanticLabel: '${app.account.firstName} and ${p.name}',
                child: AnimatedContainer(
                  duration: PPMotion.select,
                  padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
                  decoration: BoxDecoration(color: _petId == p.id ? c.ink : c.surface, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    PetAvatar(spec: p.avatar, photo: p.photoPath, size: 34, background: colorHex(c.ground), animate: false, label: p.name),
                    const SizedBox(width: 8),
                    Text('${app.account.firstName} and ${p.name}', style: PPText.text(14, weight: 700, color: _petId == p.id ? c.onInk : c.ink)),
                  ]),
                ),
              ),
          ]),
        ],
        PPField(label: 'Your post', controller: _text, hint: 'Ask a question or share a tip', maxLines: 6, autofocus: true),
        Text('Please don\'t share phone numbers or addresses in posts. For health worries, the AI tab can help first.', style: PPText.caption.copyWith(color: c.muted)),
      ],
    );
  }
}
