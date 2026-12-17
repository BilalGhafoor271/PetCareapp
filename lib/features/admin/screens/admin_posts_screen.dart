import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../chat/chat_widgets.dart';
import '../../community/lost_pictures.dart';
import '../../community/widgets/common.dart';
import '../admin_api.dart';
import '../admin_widgets.dart';

/// Lost and found posts and breeding listings, newest first, with who posted them and Remove.
class AdminPostsScreen extends StatefulWidget {
  const AdminPostsScreen({super.key});
  @override
  State<AdminPostsScreen> createState() => _AdminPostsScreenState();
}

class _AdminPostsScreenState extends State<AdminPostsScreen> {
  String _kind = 'lost';
  List<AdminPost>? _list;
  String? _problem;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final ask = ++_asked;
    final api = adminApi(context);
    List<AdminPost>? found;
    final problem = await adminLoad(() async => found = await api.posts(_kind));
    if (!mounted || ask != _asked) return;
    setState(() {
      _problem = problem;
      if (found != null) _list = found;
    });
  }

  Future<void> _remove(AdminPost p) async {
    if (!await confirmPP(context, title: 'Remove "${p.title}"?', message: 'The post is taken down for everyone. ${p.userName.isEmpty ? 'The poster' : p.userName} is not told.', confirm: 'Remove', danger: true)) return;
    if (!mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.removePost(_kind, p.id), done: 'Removed')) _load();
  }

  Future<void> _open(AdminPost p) async {
    final removed = await Navigator.pushNamed(context, Routes.adminPost, arguments: (_kind, p.id));
    if (mounted) _load(); // removed, or new sightings/reports
    if (removed == true && mounted) toastPP(context, 'Removed');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPSubPage(
      title: 'Posts',
      gap: 12,
      children: [
        PPSegmented<String>(
          options: const [('lost', 'Lost and found'), ('breed', 'Breeding')],
          value: _kind,
          onChanged: (v) {
            setState(() {
              _kind = v;
              _list = null;
            });
            _load();
          },
        ),
        AdminLoad<AdminPost>(
          data: _list,
          problem: _problem,
          empty: _kind == 'lost' ? 'No lost and found posts.' : 'No breeding listings.',
          builder: (list) => Column(children: [
            for (final p in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PPCard(
                  onTap: () => _open(p),
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      PPBadge(switch (p.kind) { 'lost' => 'Lost', 'found' => 'Found', _ => 'Breeding' }, background: p.kind == 'lost' ? c.clayT : c.soft, color: p.kind == 'lost' ? c.clay : c.ink),
                      if (p.reports > 0) ...[const SizedBox(width: 6), PPBadge('${p.reports} report${p.reports == 1 ? '' : 's'}', background: c.clay, color: Colors.white)],
                      if (p.photo != null) ...[const SizedBox(width: 6), PPBadge('Photo', background: c.soft, color: c.ink2)],
                      const Spacer(),
                      Text(chatTime(p.at), style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                    const SizedBox(height: 8),
                    Text(p.title, style: PPText.text(15.5, weight: 700, color: c.ink)),
                    if (p.place.isNotEmpty) Text(p.place, maxLines: 2, overflow: TextOverflow.ellipsis, style: PPText.sm.copyWith(color: c.ink2)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: PPTap(
                          onTap: p.userId == null ? null : () => Navigator.pushNamed(context, Routes.adminPerson, arguments: p.userId),
                          semanticLabel: 'Posted by ${p.userName}',
                          child: Text.rich(
                            TextSpan(children: [
                              const TextSpan(text: 'by '),
                              TextSpan(text: p.username != null ? '@${p.username}' : p.userName.ifEmpty('someone'), style: TextStyle(fontWeight: FontWeight.w700, color: c.ink, decoration: TextDecoration.underline)),
                              TextSpan(text: ' · ${Fmt.ago(p.at)}'),
                            ]),
                            style: PPText.text(13, color: c.muted),
                          ),
                        ),
                      ),
                      PPPillButton('Remove', icon: PPIcons.trash, background: c.clayT, color: c.clay, onTap: () => _remove(p)),
                    ]),
                  ]),
                ),
              ),
            if (list.length >= 200) const AdminMoreNote('Showing the newest 200.'),
          ]),
        ),
      ],
    );
  }
}

/// One post in full: the picture, everything the poster wrote, who posted it, sightings, reports,
/// and Remove. Args: (String kind 'lost' | 'breed', String id). Pops true when removed.
class AdminPostScreen extends StatefulWidget {
  const AdminPostScreen({super.key});
  @override
  State<AdminPostScreen> createState() => _AdminPostScreenState();
}

class _AdminPostScreenState extends State<AdminPostScreen> {
  (String, String)? _arg;
  AdminPostDetail? _p;
  String? _problem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arg != null) return;
    _arg = ModalRoute.of(context)?.settings.arguments as (String, String)?;
    _load();
  }

  Future<void> _load() async {
    final a = _arg;
    if (a == null) return;
    final api = adminApi(context);
    final problem = await adminLoad(() async {
      final p = await api.post(a.$1, a.$2);
      if (mounted) setState(() => _p = p);
    });
    if (mounted) setState(() => _problem = problem);
  }

  Future<void> _remove(AdminPostDetail p) async {
    final who = p.userName.isEmpty ? 'The poster' : p.userName;
    if (!await confirmPP(context, title: 'Remove "${p.name}"?', message: 'The post is taken down for everyone. $who is not told.', confirm: 'Remove', danger: true)) return;
    if (!mounted) return;
    final api = adminApi(context);
    if (await chatTry(context, () => api.removePost(_arg!.$1, p.id)) && mounted) Navigator.pop(context, true);
  }

  /// The uploaded photo, else the avatar saved with the post, else one of its kind.
  String? _picture(AdminPostDetail p) {
    final key = p.photo;
    if (key != null) {
      final f = LostPhotoCache.instance.fileFor(key);
      if (f != null) return f.path;
    }
    final id = p.avatarId;
    if (id != null && stickerById(id) != null) return 'sticker:$id';
    return defaultSticker(p.species, p.breed)?.path;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final p = _p;
    if (p == null) {
      return PPSubPage(title: 'Post', children: [if (_problem != null) PPNotice(_problem!, kind: PPNoticeKind.sky) else const AdminSpinner()]);
    }
    final breed = p.kind == 'breed';
    final label = switch (p.kind) { 'lost' => 'Lost', 'found' => 'Found', _ => 'Breeding' };
    Widget fact(String label, String value, {VoidCallback? onTap}) => PPTap(
          onTap: onTap,
          semanticLabel: '$label: $value',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 104, child: Text(label, style: PPText.sm.copyWith(color: c.muted))),
              Expanded(
                child: Text(value,
                    textAlign: TextAlign.right,
                    style: PPText.text(14, weight: 600, color: onTap == null ? c.ink : c.moss).copyWith(decoration: onTap == null ? null : TextDecoration.underline)),
              ),
            ]),
          ),
        );
    String when(DateTime d) => '${Fmt.date(d, withYear: true)}, ${Fmt.time(d)}';
    final age = p.ageYears == null ? '' : (p.ageYears! < 1 ? '${(p.ageYears! * 12).round()} months' : '${p.ageYears!.toStringAsFixed(p.ageYears! % 1 == 0 ? 0 : 1)} years');
    return PPSubPage(
      title: p.name,
      subtitle: '$label · ${Fmt.ago(p.at)}',
      gap: 12,
      children: [
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              PPBadge(label, background: p.kind == 'lost' ? c.clayT : c.soft, color: p.kind == 'lost' ? c.clay : c.ink),
              if (p.status == 'reunited') ...[const SizedBox(width: 6), PPBadge('Reunited', background: c.mossT, color: c.moss)],
              if (p.reports.any((r) => r.status == 'open')) ...[
                const SizedBox(width: 6),
                PPBadge('${p.reports.where((r) => r.status == 'open').length} open report${p.reports.where((r) => r.status == 'open').length == 1 ? '' : 's'}', background: c.clay, color: Colors.white),
              ],
            ]),
            const SizedBox(height: 10),
            Center(
              child: ListenableBuilder(
                listenable: lostPictures,
                builder: (context, _) => PetShot(name: p.name, species: p.species, photo: _picture(p), size: 200, radius: 22),
              ),
            ),
            if (p.photo == null) Center(child: Text('No photo added', style: PPText.xs.copyWith(color: c.muted))),
          ]),
        ),
        if (p.description.isNotEmpty || p.traits.isNotEmpty)
          PPCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (p.description.isNotEmpty) Text(p.description, style: PPText.p.copyWith(color: c.ink)),
              if (p.description.isNotEmpty && p.traits.isNotEmpty) const SizedBox(height: 10),
              if (p.traits.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final t in p.traits) PPBadge(t, background: c.mossT, color: c.moss)]),
            ]),
          )
        else
          Text('The poster wrote nothing more.', style: PPText.sm.copyWith(color: c.muted)),
        PPCard(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Column(children: [
            fact('Posted by', p.username != null ? '@${p.username}' : p.userName.ifEmpty('Someone'),
                onTap: p.userId == null ? null : () => Navigator.pushNamed(context, Routes.adminPerson, arguments: p.userId)),
            fact('Pet', [speciesLabel(p.species), if (p.breed.isNotEmpty) p.breed].join(' · ')),
            if (breed) fact('Sex', p.sex == 'f' ? 'Female' : 'Male'),
            if (age.isNotEmpty) fact('Age', age),
            if (p.area.isNotEmpty) fact(p.kind == 'found' ? 'Found at' : 'Last seen', p.area),
            if (p.lat != null && p.lng != null) fact(breed ? 'Roughly at' : 'Location', '${p.lat!.toStringAsFixed(3)}, ${p.lng!.toStringAsFixed(3)}'),
            if (p.phone.isNotEmpty) fact('Phone', p.phone),
            fact('Posted', when(p.at)),
            if (p.updated != null && p.updated!.difference(p.at).inMinutes > 1) fact('Changed', when(p.updated!)),
          ]),
        ),
        if (!breed) ...[
          PPGroupLabel('Sightings · ${p.sightings.length}'),
          if (p.sightings.isEmpty)
            Text('Nobody has added a sighting.', style: PPText.sm.copyWith(color: c.muted))
          else
            PPCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, x) in p.sightings.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(x.by.ifEmpty('Someone'), maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.text(13, weight: 700, color: c.ink2))),
                        Text(Fmt.ago(x.at), style: PPText.xs.copyWith(color: c.muted)),
                      ]),
                      Text(x.text, style: PPText.text(14, color: c.ink)),
                    ]),
                  ),
              ]),
            ),
        ],
        if (p.reports.isNotEmpty) ...[
          PPGroupLabel('Reports about it · ${p.reports.length}'),
          PPCard(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final r in p.reports)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(r.reason, style: PPText.text(14, weight: 700, color: c.ink))),
                      Text(Fmt.ago(r.at), style: PPText.xs.copyWith(color: c.muted)),
                    ]),
                    if (r.note.isNotEmpty) Text('"${r.note}"', maxLines: 3, overflow: TextOverflow.ellipsis, style: PPText.sm.copyWith(color: c.ink2)),
                    Text('By ${r.by.ifEmpty('someone')} · ${r.status}', style: PPText.xs.copyWith(color: c.muted)),
                  ]),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 4),
        PPButton('Remove this post', kind: PPButtonKind.danger, icon: PPIcons.trash, onTap: () => _remove(p)),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
