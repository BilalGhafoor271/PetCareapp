import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/pet_avatar.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../widgets/account_widgets.dart';

typedef _ScreenLink = (String label, String keywords, String route, String icon);

/// Global search: pets, screens, first-aid guides and conditions.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  String _query = '';

  static final List<_ScreenLink> _screens = [
    ('Symptom check', 'sick ill symptoms vomit diarrhea check ai', Routes.symptomCheck, PPIcons.spark),
    ("Where's the problem?", 'body map pain where hurt', Routes.bodyMap, PPIcons.spark),
    ('First aid', 'first aid emergency help', Routes.firstAid, PPIcons.aid),
    ('Emergency (SOS)', 'sos emergency urgent poison helpline', Routes.sos, PPIcons.alarm),
    ('Can my pet eat this?', 'food safe toxic eat chocolate grapes', Routes.food, PPIcons.food),
    ('Photo check', 'photo picture skin eye camera', Routes.photoScan, PPIcons.camera),
    ('Care plan', 'care plan routine', Routes.carePlan, PPIcons.plan),
    ('Past AI checks', 'ai history checks', Routes.aiHistory, PPIcons.history),
    ('Ask PawPilot AI', 'chat ask question ai', Routes.chat, PPIcons.msg),
    ('Reminders', 'reminders due vaccine medicine', Routes.reminders, PPIcons.bell),
    ('Weight', 'weight scale kg lb', Routes.weight, PPIcons.pulse),
    ('Health log', 'log check-in history mood', Routes.healthLog, PPIcons.history),
    ('Daily care checklist', 'care tasks feed walk water', Routes.careTasks, PPIcons.check),
    ('Add a medicine', 'medicine pill meds', Routes.medicine, PPIcons.pill),
    ('Add a vaccine', 'vaccine shot booster rabies', Routes.vaccine, PPIcons.shot),
    ('Add an expense', 'expense cost money bill spend', Routes.expense, PPIcons.receipt),
    ('Emergency fund', 'fund savings emergency money', Routes.fund, PPIcons.shield),
    ('Budget', 'budget monthly money', Routes.budget, PPIcons.card),
    ('Messages', 'messages chat inbox', Routes.messages, PPIcons.msg),
    ('Pet sitters', 'sitter walker boarding', Routes.sitters, PPIcons.walk),
    ('Notifications', 'notifications inbox alerts', Routes.inbox, PPIcons.bell),
    ('Settings', 'settings profile account', Routes.settings, PPIcons.gear),
    ('Family sharing', 'family share invite', Routes.family, PPIcons.users),
    ('Reminder settings', 'notifications reminders time', Routes.notifications, PPIcons.bell),
    ('AI settings', 'ai memory photos privacy', Routes.aiSettings, PPIcons.spark),
    ('Units and region', 'region currency country units kg lb', Routes.region, PPIcons.globe),
    ('Privacy and data', 'privacy export delete data', Routes.privacy, PPIcons.lock),
    ('PawPilot Plus', 'plus subscription premium', Routes.plus, PPIcons.star),
    ('Payments', 'payments cards receipts', Routes.payments, PPIcons.card),
  ];

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool _match(String text) {
    final q = _query.toLowerCase();
    final t = text.toLowerCase();
    return q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(t.contains);
  }

  Widget _group(String title, List<Widget> rows, int index) => rows.isEmpty
      ? const SizedBox.shrink()
      : PPEnter(
          key: ValueKey('$title-${rows.length}'),
          index: index,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PPGroupLabel(title),
              const SizedBox(height: 8),
              RowsCard(children: rows),
            ],
          ),
        );

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final app = context.app;
    final has = _query.trim().isNotEmpty;

    final pets = has ? app.pets.pets.where((p) => _match('${p.name} ${p.breed} ${p.speciesLabel}')).toList() : app.pets.pets;
    final screens = has ? _screens.where((s) => _match('${s.$1} ${s.$2}')).take(8).toList() : _screens.take(6).toList();
    final guides = has ? app.content.guides.where((g) => _match('${g['t']} ${g['id']}')).take(6).toList() : const <Map<String, dynamic>>[];
    final conditions = has ? app.engine.all.where((x) => _match('${x.name} ${x.keywords.join(' ')}')).take(8).toList() : const [];

    final empty = has && pets.isEmpty && screens.isEmpty && guides.isEmpty && conditions.isEmpty;

    return PPSubPage(
      title: 'Search',
      children: [
        PPField(controller: _q, hint: 'Search pets, guides, symptoms…', autofocus: true, textInputAction: TextInputAction.search, onChanged: (v) => setState(() => _query = v)),
        if (empty) PPCard(child: PPEmpty('Nothing found for "${_query.trim()}". Try a simpler word, like "vomit" or "vaccine".')),
        _group('Pets', [
          for (final (i, p) in pets.indexed)
            PPListRow(
              divider: i > 0,
              leading: PetAvatar(spec: p.avatar, size: 40, animate: false, label: p.name),
              title: p.name,
              subtitle: [if (p.breed.isNotEmpty) p.breed else p.speciesLabel, if (p.ageLabel.isNotEmpty) p.ageLabel].join(' · '),
              chevron: true,
              onTap: () => Navigator.pushNamed(context, Routes.petBasics, arguments: p.id),
            ),
        ], 0),
        _group(has ? 'Screens' : 'Jump to', [
          for (final (i, s) in screens.indexed)
            PPListRow(
              divider: i > 0,
              leading: PPIconBox(s.$4, background: s.$3.startsWith('/ai') ? c.skySoft : c.soft, color: s.$3.startsWith('/ai') ? c.skyText : c.ink2, size: 36, radius: 11, iconSize: 18),
              title: s.$1,
              chevron: true,
              onTap: () => Navigator.pushNamed(context, s.$3),
            ),
        ], 1),
        _group('First aid', [
          for (final (i, g) in guides.indexed)
            PPListRow(
              divider: i > 0,
              leading: PPIconBox(PPIcons.aid, background: c.redSoft, color: c.redText, size: 36, radius: 11, iconSize: 18),
              title: g['t'] as String? ?? '',
              subtitle: g['sev'] as String?,
              chevron: true,
              onTap: () => Navigator.pushNamed(context, Routes.guide, arguments: g['id']),
            ),
        ], 2),
        _group('Conditions', [
          for (final (i, x) in conditions.indexed)
            PPListRow(
              divider: i > 0,
              leading: PPIconBox(PPIcons.heart, background: c.leafSoft, color: c.leaf, size: 36, radius: 11, iconSize: 18),
              title: x.shortName,
              subtitle: switch (x.urgency) {
                'emergency' => 'Emergency',
                'today' => 'Act today',
                'soon' => 'Watch closely',
                _ => 'Often fine at home',
              },
              chevron: true,
              onTap: () => Navigator.pushNamed(context, Routes.condition, arguments: x.id),
            ),
        ], 3),
        if (!has) const FootNote('Search works offline, on this phone.'),
      ],
    );
  }
}
