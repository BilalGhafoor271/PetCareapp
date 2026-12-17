import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/icons/line_icons.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../chat/chat_safety.dart';
import '../community_store.dart';
import 'common.dart' show PPLink;

/// Community safety, as the App Store (guideline 1.2) and Google Play (user-generated content)
/// ask for: rules people agree to before posting, a filter for rude words, reporting, blocking,
/// and a way to contact the team.
class CommunitySafety {
  /// Where reports and safety questions go. Fill in before publishing; the contact rows hide while empty.
  static const supportEmail = '';

  static const rules = [
    ('Be kind', 'No insults, bullying, hate or threats. Disagree politely.'),
    ('Keep it about pets', 'No adult, violent or shocking content.'),
    ('No selling or scams', 'Don\'t sell animals for profit or ask for money. Adoption is never paid upfront to a stranger.'),
    ('Be honest', 'Only post real lost and found pets, and only your own photos.'),
    ('Keep people safe', 'Don\'t share anyone\'s address or phone number. Meet in public places.'),
  ];

  // Common English profanity and slurs. Matched as whole words, ignoring case and repeated letters.
  static const _words = [
    'fuck', 'fucking', 'fucker', 'motherfucker', 'shit', 'bullshit', 'bastard', 'asshole', 'dickhead', 'cunt',
    'slut', 'whore', 'wanker', 'twat', 'retard', 'retarded', 'faggot', 'fag', 'nigger', 'nigga', 'chink', 'spic', 'kike',
    'paki', 'tranny', 'dyke', 'rape', 'rapist', 'kys', 'porn', 'nudes',
  ];
  static final _re = RegExp('\\b(${_words.join('|')})s?\\b', caseSensitive: false);

  /// True when [text] has a rude or hateful word.
  static bool isOffensive(String text) {
    final squashed = text.replaceAllMapped(RegExp(r'(.)\1{2,}'), (m) => m[1]!); // "fuuuck" → "fuck"
    final plain = squashed.replaceAll('@', 'a').replaceAll('\$', 's').replaceAll('0', 'o').replaceAll('1', 'i').replaceAll('3', 'e');
    return _re.hasMatch(text) || _re.hasMatch(plain);
  }

  /// Set once the rules were accepted on this phone (used only for phone-only accounts).
  static const _agreedKey = 'pp:rulesAgreed';

  /// Before anything is posted or sent: the rules (once per account, before its first message or
  /// post after signing up; online accounts keep the answer on the server, so it is not asked
  /// again after logging in or on another phone) and the rude-word check. False = don't post.
  static Future<bool> check(BuildContext context, String text) async {
    final app = context.appRead;
    final store = app.community;
    final hub = app.chats;
    final bool agreed;
    if (hub.online && hub.myUsernameLoaded) {
      // agreed on this phone before it was saved online: save it now, don't ask again
      if (!hub.rulesAgreed && store.rulesOk) unawaited(hub.agreeRules());
      agreed = hub.rulesAgreed || store.rulesOk;
    } else {
      agreed = store.rulesOk || (app.prefs.getBool(_agreedKey) ?? false);
    }
    if (!agreed && !await showRules(context, agree: true)) return false;
    if (!context.mounted) return false;
    if (isOffensive(text)) {
      toastPP(context, 'Please remove the rude words first. Petlee is a kind place.');
      return false;
    }
    return true;
  }

  /// The community rules. With [agree], asks to accept them and returns true when accepted.
  static Future<bool> showRules(BuildContext context, {bool agree = false}) async {
    final ok = await showPPSheet<bool>(
      context,
      title: 'Community rules',
      builder: (ctx) {
        final c = ctx.pp;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Petlee is for pet people helping each other. There is no place for abuse.', style: PPText.p.copyWith(color: c.ink2)),
          const SizedBox(height: 14),
          for (final (t, s) in rules)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: PPIcon(PPLineIcons.check, size: 18, color: c.moss)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: PPText.text(15, weight: 600, color: c.ink)),
                    Text(s, style: PPText.sm.copyWith(color: c.ink2)),
                  ]),
                ),
              ]),
            ),
          Text('Posts with rude words can\'t be sent. You can report or block anyone from the ⋯ menu, and what you report is hidden for you right away. People who break the rules are removed.',
              style: PPText.xs.copyWith(color: c.muted)),
          const SizedBox(height: 16),
          if (agree) ...[
            PPButton('I agree', onTap: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 8),
            PPButton('Not now', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx, false)),
          ] else
            PPButton('Got it', onTap: () => Navigator.pop(ctx, true)),
          if (supportEmail.isNotEmpty) ...[
            const SizedBox(height: 8),
            PPLink('Contact the Petlee team', onTap: () => contact()),
          ],
        ]);
      },
    );
    if (ok == true && agree && context.mounted) {
      final app = context.appRead;
      if (app.chats.online) unawaited(app.chats.agreeRules());
      context.appRead.community.acceptRules();
      await context.appRead.prefs.setBool(_agreedKey, true);
    }
    return ok == true;
  }

  /// Opens an email to the team (only when [supportEmail] is set).
  static Future<void> contact({String subject = 'Petlee community', String body = ''}) async {
    if (supportEmail.isEmpty) return;
    final uri = Uri(scheme: 'mailto', path: supportEmail, query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}');
    await launchUrl(uri);
  }

  /// Ask, then block [name]: everything from them disappears and they can't message you.
  static Future<bool> block(BuildContext context, String name) async {
    final first = name.replaceAll(RegExp(r'\s*\(.*\)$'), '').trim();
    final ok = await confirmPP(context,
        title: 'Block $first?', message: 'You won\'t see $first\'s posts, replies, listings or messages, and $first can\'t message you. You can unblock in Settings, Privacy and data.', confirm: 'Block', danger: true);
    if (!ok || !context.mounted) return false;
    context.appRead.community.block(name);
    toastPP(context, '$first is blocked');
    return true;
  }

  /// "Report" and "Block" for someone else's thing ([kind]/[ref] say what is reported).
  static Future<void> actions(BuildContext context, {required String name, required String kind, required String ref, String what = 'post'}) async {
    final first = name.replaceAll(RegExp(r'\s*\(.*\)$'), '').trim();
    final act = await showPPSheet<String>(
      context,
      title: first,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PPButton('Report $what', kind: PPButtonKind.secondary, icon: PPLineIcons.flag, onTap: () => Navigator.pop(ctx, 'report')),
        const SizedBox(height: 8),
        PPButton('Block $first', kind: PPButtonKind.danger, icon: PPLineIcons.x, onTap: () => Navigator.pop(ctx, 'block')),
      ]),
    );
    if (!context.mounted) return;
    if (act == 'report') {
      await showReportSheet(context, kind: kind, ref: ref, by: name);
    } else if (act == 'block') {
      await block(context, name);
    }
  }

  /// The people the user blocked, with Unblock.
  static Future<void> showBlocked(BuildContext context) => showPPSheet<void>(
        context,
        title: 'Blocked people',
        builder: (ctx) => ListenableBuilder(
          listenable: ctx.appRead.community,
          builder: (ctx, _) {
            final store = ctx.appRead.community;
            final online = ctx.appRead.chats.online;
            if (store.blocked.isEmpty) return online ? const BlockedPeopleList(emptyText: 'You haven\'t blocked anyone.') : const PPEmpty('You haven\'t blocked anyone.');
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (online) ...[const BlockedPeopleList(), const SizedBox(height: 10)],
              PPGroup(inset: 14, children: [
              for (final e in store.blocked.entries)
                PPListRow(
                  title: e.value,
                  trailing: PPButton('Unblock', kind: PPButtonKind.outline, height: 36, expand: false, onTap: () => store.unblock(e.key)),
                ),
              ]),
            ]);
          },
        ),
      );
}

/// Report something: pick a reason, add details. It is hidden for you straight away, and you can
/// block the person too. [by] is who posted it (to offer blocking).
Future<void> showReportSheet(BuildContext context, {required String kind, required String ref, String? by}) async {
  final store = context.appRead.community;
  final hub = context.appRead.chats;
  if (store.reported(kind, ref)) {
    toastPP(context, 'You already reported this');
    return;
  }
  final first = by?.replaceAll(RegExp(r'\s*\(.*\)$'), '').trim() ?? '';
  final canBlock = first.isNotEmpty && !store.isBlocked(by!);
  String? why;
  var alsoBlock = false;
  final note = TextEditingController();
  final sent = await showPPSheet<bool>(
    context,
    title: 'Report',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('It will be hidden for you right away. ${first.isEmpty ? 'The poster' : first} isn\'t told who reported it.', style: PPText.p.copyWith(color: ctx.pp.ink2)),
        const SizedBox(height: 14),
        for (final r in CommunityStore.reportReasons) ...[
          PPChip(r, selected: why == r, showCheck: true, onTap: () => set(() => why = r)),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        PPField(label: 'Details', optional: 'Optional', controller: note, maxLines: 3, hint: 'Anything that helps'),
        if (canBlock) ...[
          const SizedBox(height: 8),
          PPSwitchRow(label: 'Also block $first', subtitle: 'Hide everything from $first', value: alsoBlock, onChanged: (v) => set(() => alsoBlock = v)),
        ],
        const SizedBox(height: 16),
        PPButton('Send report', onTap: why == null ? null : () => Navigator.pop(ctx, true)),
      ]),
    ),
  );
  if (sent == true && why != null) {
    store.report(kind: kind, ref: ref, why: why!, note: note.text);
    // online accounts: the Petlee team gets it too
    if (hub.online) {
      const kinds = {'breed': 'breed', 'lost': 'lost', 'adopt': 'adopt'};
      hub.report(kind: kinds[kind] ?? 'other', ref: ref, reason: why!, note: note.text, snapshot: by ?? '').catchError((_) {});
    }
    if (alsoBlock && by != null) store.block(by);
    if (context.mounted) toastPP(context, alsoBlock ? 'Reported and blocked $first' : 'Reported. It\'s hidden for you now');
    if (CommunitySafety.supportEmail.isNotEmpty) {
      CommunitySafety.contact(subject: 'Report: $why', body: 'What: $kind $ref\nPosted by: ${by ?? '-'}\nDetails: ${note.text.trim()}');
    }
  }
  disposeAfterSheet([note]);
}
