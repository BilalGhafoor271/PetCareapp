import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/routes.dart';
import '../../engine/no_vet.dart';
import 'ai_store.dart';

/// Why Ask Petlee couldn't answer online (the app then answers with the built-in engine).
enum AiCloudProblem { offline, limit, busy, signin, failed }

class AiCloudError implements Exception {
  const AiCloudError(this.problem);
  final AiCloudProblem problem;
  @override
  String toString() => 'AiCloudError($problem)';
}

/// The AI's answer: the text, plus what the app shows around it.
class AiCloudReply {
  AiCloudReply({required this.text, this.urgency, this.chips = const [], this.actions = const [], this.remember = const [], this.left});
  final String text;
  final String? urgency; // 'emergency' | 'today' | 'soon' | 'monitor' (null: not a health problem)
  final List<String> chips;
  final List<ChatAction> actions;
  final List<String> remember; // new facts about the pet, for AI memory
  final int? left; // messages left today
}

/// Ask Petlee online: the AI model (GLM 5.3 Flash, DeepSeek as fallback, via OpenRouter) through the `ask-petlee` Edge Function (the key stays on the
/// server). The answer streams in; [onText] gets the text so far each time more arrives.
class AiCloud {
  AiCloud(this.db);
  final SupabaseClient? db; // null: no online account

  /// Tests: answers without the network.
  @visibleForTesting
  static Future<AiCloudReply> Function(String record, List<Map<String, String>> turns, void Function(String soFar) onText)? fake;

  /// Whether tests replaced the server ([fake]).
  static bool get faked => fake != null;

  /// The last messages of the chat, oldest first, ending with the question (as the API wants them).
  /// The messages of the current conversation: after the last "new conversation" divider, and not
  /// older than a 3-hour pause (an older problem would otherwise colour every new question).
  static List<ChatMsg> currentTopic(List<ChatMsg> history, {DateTime? now}) {
    var start = history.length;
    var later = now ?? DateTime.now();
    while (start > 0) {
      final m = history[start - 1];
      if (m.isTopic || later.difference(m.date) > const Duration(hours: 3)) break;
      later = m.date;
      start--;
    }
    return history.sublist(start);
  }

  static List<Map<String, String>> turnsFor(List<ChatMsg> history, String question, {int keep = 12, DateTime? now}) => [
        for (final m in currentTopic(history, now: now).where((m) => m.text.trim().isNotEmpty).toList().reversed.take(keep).toList().reversed)
          {'role': m.fromAi ? 'assistant' : 'user', 'content': _plain(m)},
        {'role': 'user', 'content': question},
      ];

  // an earlier answer (text plus its steps), cleaned so the AI doesn't copy old SOS or vet lines
  static String _plain(ChatMsg m) {
    final t = [m.text, for (final (i, s) in m.bullets.indexed) '${i + 1}. $s'].join('\n');
    return m.fromAi ? tidy(t) : t;
  }

  static final _sos = RegExp(r'\bSOS\b|emergency button|button in the app|in the app now|helpline|\b(get|seek|find|arrang\w*)\b[^.]{0,25}\b(help|care|treatment)\b|hands-on care|\bgo now\b|urgent (help|care|attention)|(emergency|immediate|urgent|medical) (help|care|treatment)|hospital|clinic|be seen|professional|poison[- ]control|poison line|directed you', caseSensitive: false);
  // an empty "Medicine: none needed" line on a general question
  static final _noMedicine = RegExp(r'^\W*medicine:?\W*(none|no medicine|not)\b[^.]*\b(needed|required|necessary)\b', caseSensitive: false);
  static final _item = RegExp(r'^(\s*)(\d+)([.)])(\s+)');

  /// The AI's text without lines that send the owner to a vet or to the SOS button (the app gives
  /// first aid and home care; it shows its own buttons). Numbered steps are renumbered after.
  static String tidy(String text) {
    bool banned(String x) => mentionsVet(x) || _sos.hasMatch(x) || _noMedicine.hasMatch(x);
    final lines = <String>[];
    for (final l in text.split('\n')) {
      if (_noMedicine.hasMatch(l)) continue; // the whole "Medicine: none needed" line goes
      if (!banned(l)) {
        lines.add(l);
        continue;
      }
      // keep the sentences of the line that are fine; in a bad sentence, only drop the bad clause
      // ("…bloat, which is life-threatening and needs emergency care." keeps "…bloat, which is life-threatening.")
      String part(String sentence) {
        if (!banned(sentence)) return sentence;
        final t = sentence.trimRight();
        final end = RegExp(r'[.!?]$').hasMatch(t) ? t[t.length - 1] : '.';
        final body = RegExp(r'[.!?]$').hasMatch(t) ? t.substring(0, t.length - 1) : t;
        final out = StringBuffer();
        var from = 0, sep = '';
        for (final m in RegExp(r',\s+|;\s+|\s+and\s+|\s+[—–]\s+').allMatches(body).cast<RegExpMatch?>().followedBy([null])) {
          final clause = body.substring(from, m?.start ?? body.length);
          if (!banned(clause)) out.write(out.isEmpty ? clause : '$sep$clause');
          if (m == null) break;
          sep = m.group(0)!;
          from = m.end;
        }
        final s = out.toString().trim();
        // what is left must still say something (a bare label or two words is dropped)
        return s.replaceAll(RegExp(r'\*\*[^*]+\*\*'), '').trim().split(RegExp(r'\s+')).length < 2 || banned(s) ? '' : '$s$end';
      }

      final kept = l.split(RegExp(r'(?<=[.!?])\s+')).map(part).where((x) => x.trim().isNotEmpty).join(' ');
      if (kept.replaceAll(RegExp(r'^\s*(\d+[.)]|[-*•])\s*$'), '').trim().isNotEmpty) lines.add(kept);
    }
    var n = 0;
    final out = [
      for (final l in lines)
        () {
          final m = _item.firstMatch(l);
          if (m == null) {
            if (l.trim().isNotEmpty) n = 0;
            return l;
          }
          n++;
          return '${m.group(1)}$n${m.group(3)}${m.group(4)}${l.substring(m.end)}';
        }(),
    ];
    final t = _plainDashes(out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim());
    return t.isEmpty ? _plainDashes(text.trim()) : t;
  }

  // a long dash between words reads as a pause: a comma is easier to read ("sweet potato, gentle on ...")
  static String _plainDashes(String t) => t.replaceAll(RegExp(r'\s+[—–]\s+|(?<=\w)—(?=\w)'), ', ');

  Future<AiCloudReply> ask({required String record, required List<Map<String, String>> turns, required void Function(String soFar) onText}) async {
    final f = fake;
    if (f != null) return f(record, turns, onText);
    final text = StringBuffer();
    Map<String, dynamic>? meta;
    int? left;
    await _call({'record': record, 'messages': turns}, (o) {
      if (o['t'] is String) {
        text.write(o['t']);
        onText(tidy(text.toString()));
      } else if (o['meta'] is Map) {
        meta = (o['meta'] as Map).cast<String, dynamic>();
      } else if (o['done'] == true) {
        left = (o['left'] as num?)?.toInt();
      }
    });
    if (text.toString().trim().isEmpty) throw const AiCloudError(AiCloudProblem.failed);
    return reply(text.toString(), meta, left: left);
  }

  /// Calls the Edge Function and hands each line of its answer to [onLine].
  Future<void> _call(Map<String, dynamic> body, void Function(Map<dynamic, dynamic> line) onLine) async {
    final db = this.db;
    if (db == null) throw const AiCloudError(AiCloudProblem.offline);
    final FunctionResponse res;
    try {
      res = await db.functions.invoke('ask-petlee', body: body).timeout(const Duration(seconds: 20));
    } on FunctionException catch (e) {
      throw AiCloudError(switch (e.status) { 429 => AiCloudProblem.limit, 401 => AiCloudProblem.signin, _ => AiCloudProblem.failed });
    } on TimeoutException {
      throw const AiCloudError(AiCloudProblem.offline);
    } catch (_) {
      throw const AiCloudError(AiCloudProblem.offline);
    }
    final data = res.data;
    if (data is! Stream<List<int>>) throw const AiCloudError(AiCloudProblem.failed);
    try {
      final lines = data.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 30));
      await for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final o = jsonDecode(line);
        if (o is! Map) continue;
        if (o['error'] != null) throw AiCloudError(o['error'] == 'busy' ? AiCloudProblem.busy : AiCloudProblem.failed);
        onLine(o);
      }
    } on AiCloudError {
      rethrow;
    } catch (_) {
      throw const AiCloudError(AiCloudProblem.offline);
    }
  }

  /// Turns the AI's text and meta line into a reply ([actionFor] keeps only known buttons).
  static AiCloudReply reply(String text, Map<String, dynamic>? meta, {int? left}) {
    List<String> strings(Object? v, int max, int len) =>
        [for (final x in (v is List ? v : const [])) if (x is String && x.trim().isNotEmpty) x.trim().length > len ? x.trim().substring(0, len) : x.trim()].take(max).toList();
    final urgency = meta?['urgency'];
    return AiCloudReply(
      text: tidy(text.trim()),
      urgency: const {'emergency', 'today', 'soon', 'monitor'}.contains(urgency) ? urgency as String : null,
      chips: strings(meta?['chips'], 3, 60),
      actions: [for (final a in strings(meta?['actions'], 2, 40)) ?actionFor(a)],
      remember: strings(meta?['remember'], 5, 80),
      left: left,
    );
  }

  /// An app button from the AI's action id (unknown ids are dropped).
  static ChatAction? actionFor(String id) {
    if (id.startsWith('guide:')) {
      final g = id.substring(6);
      return _guides.contains(g) ? ChatAction('${_guideNames[g] ?? 'First aid'} first aid', Routes.guide, arg: g, kind: 'danger') : null;
    }
    return switch (id) {
      'sos' => ChatAction('Call for help (SOS)', Routes.sos, kind: 'danger'),
      'first_aid' => ChatAction('First aid guides', Routes.firstAid),
      'symptom_check' => ChatAction('Body map', Routes.bodyMap),
      'body_map' => ChatAction('Body map', Routes.bodyMap),
      'reminders' => ChatAction('Reminders', Routes.reminders),
      _ => null,
    };
  }

  static const _guides = {
    'cpr', 'choke', 'poison', 'heat', 'bleed', 'seizure', 'bloat', 'block', 'stasis', 'burn', 'fracture', 'sting', 'breath', 'collapse', 'trauma', //
    'swallow', 'eye', 'sugar', 'predator', 'tick',
  };
  static const _guideNames = {
    'cpr': 'CPR', 'choke': 'Choking', 'poison': 'Poisoning', 'heat': 'Heatstroke', 'bleed': 'Bleeding', 'seizure': 'Seizure', 'bloat': 'Bloat', //
    'block': 'Can\'t pee', 'stasis': 'Gut stasis', 'burn': 'Burn', 'fracture': 'Broken bone', 'sting': 'Sting', 'breath': 'Breathing', //
    'collapse': 'Collapse', 'trauma': 'Injury', 'swallow': 'Swallowed object', 'eye': 'Eye', 'sugar': 'Low blood sugar', 'predator': 'Attack', 'tick': 'Tick',
  };
}
