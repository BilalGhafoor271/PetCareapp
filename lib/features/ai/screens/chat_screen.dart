import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/roaming_pet.dart';
import '../../../core/format.dart';
import '../../../core/icons/line_icons.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../ai_cloud.dart';
import '../ai_store.dart';
import '../check_result.dart';
import '../pet_record.dart';
import '../ai_reach.dart';
import '../widgets/ai_widgets.dart';

/// Ask Petlee. Signed in online, the AI model (GLM 5.3 Flash with a DeepSeek fallback, through the `ask-petlee` Edge Function) answers
/// with the pet's whole record from the app ([petRecord]), streaming as it writes. Offline or after
/// the daily limit it says so, with SOS and First aid (which work offline) one tap away.
/// Conversations are kept per pet when "AI memory" is on (Settings), otherwise only for this visit.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.first});
  final String? first;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctl = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMsg> _session = []; // used when AI memory is off
  bool _typing = false;
  bool _started = false;
  String? _streaming; // the AI's answer so far, while it writes
  int? _left; // the AI messages left today
  AiCloudProblem? _problem; // why the last question got no answer (shown until the next one)

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final arg = widget.first ?? ModalRoute.of(context)?.settings.arguments as String?;
      if (arg != null && arg.trim().isNotEmpty) {
        // a question from outside the chat (AI tab, Home, body map) is a new conversation
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _newTopic();
          _send(arg);
        });
      }
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _memoryOn => context.appRead.account.aiMemory;

  List<ChatMsg> _messages(AppServices app) {
    final pet = app.pets.active;
    if (pet == null || !app.account.aiMemory) return _session;
    return app.ai.messages(pet.id);
  }

  void _add(ChatMsg m) {
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet != null && _memoryOn) {
      app.ai.addMessage(pet.id, m);
    } else {
      setState(() => _session.add(m));
    }
    _toEnd();
  }

  void _newTopic() {
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet != null && _memoryOn) {
      app.ai.newTopic(pet.id);
    } else if (_session.isNotEmpty && !_session.last.isTopic) {
      setState(() => _session.add(ChatMsg.topic()));
    }
    setState(() => _problem = null);
    _toEnd();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  void _send(String raw) {
    final text = raw.trim();
    if (text.isEmpty || _typing) return;
    final app = context.appRead;
    final pet = app.pets.active;
    _ctl.clear();
    _add(ChatMsg(id: newId('m'), fromAi: false, text: text, date: DateTime.now()));
    if (pet == null) return;
    if (!aiReachable(app)) {
      // online, but the login is gone: that's not an internet problem
      setState(() => _problem = app.cloud != null && app.cloud!.user == null ? AiCloudProblem.signin : AiCloudProblem.offline);
      _toEnd();
      return;
    }
    setState(() {
      _typing = true;
      _problem = null;
    });
    _toEnd();
    unawaited(_askAi(AiCloud(app.cloud?.client), text));
  }

  Future<void> _askAi(AiCloud cloud, String text) async {
    final app = context.appRead;
    final pet = app.pets.active!;
    final before = _messages(app);
    // the question is already in the chat: send the earlier messages, then the question
    final history = before.isNotEmpty && !before.last.fromAi && before.last.text == text ? before.sublist(0, before.length - 1) : before;
    try {
      final r = await cloud.ask(
        record: petRecord(app, pet),
        turns: AiCloud.turnsFor(history, text),
        onText: (soFar) {
          if (!mounted) return;
          setState(() => _streaming = soFar);
          _toEnd();
        },
      );
      if (!mounted) return;
      if (_memoryOn) {
        for (final f in r.remember) {
          app.ai.remember(pet.id, f);
        }
      }
      setState(() {
        _typing = false;
        _streaming = null;
        _left = r.left;
      });
      // the AI's answer as written (no badge, headings or reordering), with its follow-ups and guide buttons
      _add(
        ChatMsg(
          id: newId('m'),
          fromAi: true,
          text: r.text,
          date: DateTime.now(),
          chips: r.chips,
          actions: [
            for (final a in r.actions)
              if (a.route != Routes.sos) a,
          ],
        ),
      );
    } on AiCloudError catch (e) {
      if (!mounted) return;
      setState(() {
        _typing = false;
        _streaming = null;
        _problem = e.problem;
        if (e.problem == AiCloudProblem.limit) _left = 0;
      });
      _toEnd();
    }
  }

  /// Body map from inside the chat: the picked spots and signs come back as the next question.
  Future<void> _bodyMap() async {
    if (_typing) return;
    final text = await Navigator.pushNamed<Object?>(context, Routes.bodyMap, arguments: 'chat');
    if (mounted && text is String && text.trim().isNotEmpty) _send(text);
  }

  void _action(ChatMsg m, ChatAction a) {
    if (a.kind == 'triage' && m.triage != null) {
      Navigator.pushNamed(context, Routes.triage, arguments: TriageResult.fromJson(m.triage!));
    } else if (a.route == Routes.bodyMap) {
      _bodyMap();
    } else {
      Navigator.pushNamed(context, a.route, arguments: a.arg);
    }
  }

  Future<void> _menu() async {
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    await showPPSheet(
      context,
      title: 'Petlee AI',
      builder: (ctx) {
        final mem = app.ai.memory(pet.id);
        final c = ctx.pp;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(app.account.aiMemory ? 'What I remember about ${pet.name}' : 'AI memory is off. Chats are not saved.', style: PPText.label.copyWith(color: c.ink2)),
            const SizedBox(height: 4),
            if (app.account.aiMemory && mem.isEmpty) Text('Nothing yet. Tell me things like "${pet.name} is allergic to beef".', style: PPText.xs.copyWith(color: c.ink3)),
            if (app.account.aiMemory) BulletList(mem),
            const SizedBox(height: 16),
            PPButton(
              'AI settings',
              kind: PPButtonKind.secondary,
              icon: PPIcons.sliders,
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, Routes.aiSettings);
              },
            ),
            const SizedBox(height: 8),
            PPButton(
              'Clear this chat',
              kind: PPButtonKind.danger,
              onTap: () {
                app.ai.clearChat(pet.id);
                setState(_session.clear);
                Navigator.pop(ctx);
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final msgs = _messages(app);
    final name = pet?.name ?? 'your pet';
    final he = pet?.sex == 'f' ? 'she' : 'he';
    final lastAi = AiCloud.currentTopic(msgs).lastWhere(
      (m) => m.fromAi,
      orElse: () => ChatMsg(id: '', fromAi: true, text: '', date: DateTime.now()),
    );
    final chips = _typing ? const <String>[] : (msgs.isEmpty || msgs.last.isTopic ? ['$name is vomiting', 'First aid for choking', 'How much exercise?'] : lastAi.chips);
    final petLine = pet == null ? '' : [pet.name, if (pet.ageLabel.isNotEmpty) pet.ageLabel, if (pet.weightKg != null) Fmt.weight(pet.weightKg!, app.account.weightUnit)].join(' · ');

    final items = <Widget>[];
    for (var i = 0; i < msgs.length; i++) {
      final m = msgs[i];
      if (m.isTopic) {
        if (i < msgs.length - 1 || !_typing) items.add(const _TopicDivider());
        continue;
      }
      if (i == 0 || m.date.difference(msgs[i - 1].date).inMinutes > 30) {
        items.add(
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 2 : 6, bottom: 14),
            child: Text(
              '${Fmt.dayLabel(m.date)} · ${Fmt.time(m.date)}',
              textAlign: TextAlign.center,
              style: PPText.xs.copyWith(color: c.ink3),
            ),
          ),
        );
      }
      items.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: m.fromAi ? _AiBubble(m, petLine: petLine, he: he, onAction: (a) => _action(m, a)) : _UserBubble(m.text),
        ),
      );
    }

    // the walking pet would stand on top of the answers here
    return NoRoamingPet(
      child: Scaffold(
        backgroundColor: c.ground,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // nav bar (design `.nb`)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Petlee AI', style: PPText.h4.copyWith(color: c.ink), maxLines: 1),
                            Text(
                              'About $name',
                              style: PPText.text(12, color: c.ink3),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      PPIconButton(PPIcons.plus, key: const Key('ai-chat-new'), label: 'New conversation', background: Colors.transparent, onTap: msgs.isEmpty || msgs.last.isTopic ? null : _newTopic),
                      const SizedBox(width: 6),
                      PPIconButton(PPIcons.sliders, label: 'Chat options', background: Colors.transparent, onTap: _menu),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
                  children: [
                    if (msgs.isEmpty) _Welcome(name: name),
                    ...items,
                    if (_streaming != null && _streaming!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _AiBubble(
                          ChatMsg(id: 'live', fromAi: true, text: _streaming!.trim(), date: DateTime.now()),
                          petLine: petLine,
                          he: he,
                          onAction: (_) {},
                        ),
                      )
                    else if (_typing)
                      const _Typing()
                    else if (_problem != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _AiBubble(
                          ChatMsg(
                            id: 'problem',
                            fromAi: true,
                            text: aiProblemText(_problem!),
                            date: DateTime.now(),
                            actions: [
                              ChatAction('SOS: get help', Routes.sos, kind: 'danger'),
                              ChatAction('First aid guides', Routes.firstAid),
                            ],
                          ),
                          petLine: petLine,
                          he: he,
                          onAction: (a) => Navigator.pushNamed(context, a.route),
                        ),
                      ),
                  ],
                ),
              ),
              // dock
              Container(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + MediaQuery.paddingOf(context).bottom),
                color: c.ground,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (chips.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          child: Row(
                            children: [
                              for (final q in chips)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: SmallChip(q, onTap: () => _send(q)),
                                ),
                            ],
                          ),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        PPIconButton(PPLineIcons.target, key: const Key('ai-chat-bodymap'), label: 'Body map', size: 52, iconSize: 22, color: c.ink, onTap: _bodyMap),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 52),
                            padding: const EdgeInsets.fromLTRB(18, 0, 6, 0),
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(color: c.line),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const Key('ai-chat-input'),
                                    controller: _ctl,
                                    onSubmitted: _send,
                                    textInputAction: TextInputAction.send,
                                    minLines: 1,
                                    maxLines: 4,
                                    cursorColor: c.ink,
                                    style: PPText.text(15.5, color: c.ink),
                                    decoration: InputDecoration(
                                      isCollapsed: true,
                                      border: InputBorder.none,
                                      hintText: 'Ask about $name',
                                      hintStyle: PPText.text(15.5, color: c.ink3),
                                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                                    ),
                                  ),
                                ),
                                PPIconButton(PPIcons.mic, label: 'Dictate', background: Colors.transparent, color: c.ink2, onTap: () => toastPP(context, "Tap the mic on your keyboard to dictate.")),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PPIconButton(
                          PPIcons.up,
                          key: const Key('ai-chat-send'),
                          label: 'Send',
                          size: 52,
                          iconSize: 22,
                          background: c.btn,
                          color: c.btnFg,
                          border: false,
                          onTap: () => _send(_ctl.text),
                        ),
                      ],
                    ),
                    if (_left != null && _left! <= 5)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _left! <= 0 ? 'Daily AI limit reached. Ask Petlee works again tomorrow.' : '$_left AI message${_left == 1 ? '' : 's'} left today',
                          textAlign: TextAlign.center,
                          style: PPText.xs.copyWith(color: c.ink3),
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The AI's answer. A health answer comes as labelled lines (Likely, Do now, Medicine, Feed,
/// Watch for) and is shown as a small home-care card: the likely cause as a headline, numbered
/// steps, the medicine in a green box and what to watch for in an amber box. Anything else is
/// shown as written: paragraphs, its own numbered lines and **bold**. Nothing is moved or added.
class AnswerText extends StatelessWidget {
  const AnswerText(this.text, {super.key});
  final String text;

  static final _item = RegExp(r'^\s*(\d+[.)]|[-•*])\s+');
  static final _label = RegExp(r'^\s*\*\*\s*(Likely|Do now|Medicine|Feed|Watch for)\s*:?\s*\*\*\s*:?\s*(.*)$', caseSensitive: false);

  /// "**Bold** words" as spans.
  static List<TextSpan> spans(String line, TextStyle base) {
    final out = <TextSpan>[];
    final parts = line.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      out.add(TextSpan(text: parts[i], style: i.isOdd && i < parts.length - 1 ? _bold(base, 700) : null));
    }
    return out;
  }

  /// The app font is variable: the weight is set as a 'wght' variation too.
  static TextStyle _bold(TextStyle s, int w) => s.copyWith(fontWeight: FontWeight.values[w ~/ 100 - 1], fontVariations: [FontVariation('wght', w.toDouble())]);

  @override
  Widget build(BuildContext context) {
    // split into sections: (label or null, lines)
    final sections = <(String?, List<String>)>[];
    for (final raw in text.trim().split('\n')) {
      final m = _label.firstMatch(raw);
      if (m != null) {
        sections.add((m.group(1)!.toLowerCase(), [if (m.group(2)!.trim().isNotEmpty) m.group(2)!.trim()]));
      } else if (raw.trim().isEmpty) {
        if (sections.isNotEmpty && sections.last.$1 == null) sections.last.$2.add('');
      } else {
        // steps stay with "Do now"; any other line after a labelled one starts plain text again
        final last = sections.isEmpty ? null : sections.last;
        if (last != null && last.$1 == 'do now' && _item.hasMatch(raw)) {
          last.$2.add(raw);
        } else if (last != null && last.$1 == null) {
          last.$2.add(raw);
        } else {
          sections.add((null, [raw]));
        }
      }
    }
    final labelled = sections.any((x) => x.$1 != null);
    final kids = <Widget>[];
    for (final (label, lines) in sections) {
      final w = labelled ? _section(context, label, lines) : _plain(context, lines);
      if (w == null) continue;
      if (kids.isNotEmpty) kids.add(SizedBox(height: label == null || label == 'do now' ? 12 : 10));
      kids.add(w);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids);
  }

  Widget? _section(BuildContext context, String? label, List<String> lines) {
    final c = context.pp;
    final style = PPText.p.copyWith(color: c.ink);
    final body = lines.where((l) => l.trim().isNotEmpty).toList();
    if (body.isEmpty) return null;
    Widget eyebrow(String t, Color color, [String? icon]) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            if (icon != null) ...[PPIcon(icon, size: 15, color: color), const SizedBox(width: 6)],
            Text(t, style: PPText.eyebrow.copyWith(color: color)),
          ]),
        );
    Widget box(Color bg, Widget child) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
          child: child,
        );
    Widget rich(String t, [TextStyle? st]) => Text.rich(TextSpan(style: st ?? style, children: spans(t, st ?? style)));
    switch (label) {
      case 'likely':
        return rich(body.join(' '), _bold(PPText.p.copyWith(color: c.ink), 650));
      case 'do now':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          eyebrow('DO NOW', c.ink2),
          for (final l in body) _plain(context, [l])!,
        ]);
      case 'medicine':
        return box(c.mossT, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [eyebrow('MEDICINE', c.moss, PPIcons.pill), rich(body.join(' '))]));
      case 'feed':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [eyebrow('FEED', c.ink2, PPIcons.bowl), rich(body.join(' '))]);
      case 'watch for':
        return box(c.amberT, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [eyebrow('WATCH FOR', c.amber, PPIcons.alert), rich(body.join(' '))]));
      default:
        return _plain(context, lines);
    }
  }

  /// Lines as written: paragraphs, numbered or bulleted lines with a hanging indent, **bold**.
  Widget? _plain(BuildContext context, List<String> lines) {
    final c = context.pp;
    final style = PPText.p.copyWith(color: c.ink);
    final rows = <Widget>[];
    var gap = false;
    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        gap = true;
        continue;
      }
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap ? 10 : 4));
      gap = false;
      final m = _item.firstMatch(line);
      final heading = line.replaceAll(RegExp(r'^#+\s*'), '');
      if (m == null) {
        rows.add(Text.rich(TextSpan(style: style, children: spans(heading, style))));
      } else {
        final mark = m.group(1)!;
        rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 22, child: Text(RegExp(r'\d').hasMatch(mark) ? mark.replaceAll(')', '.') : '•', style: _bold(style, 600))),
          Expanded(child: Text.rich(TextSpan(style: style, children: spans(line.substring(m.end), style)))),
        ]));
      }
    }
    if (rows.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

/// First visit: a short hello from Petlee AI in the reply style.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, top: 6),
      child: _AiRow(
        child: PPCard(
          radius: 22,
          child: Text("Ask me anything about $name. I know $name's health record in Petlee, and I can help with symptoms, food and first aid. I'm not a vet.", style: PPText.p.copyWith(color: c.ink)),
        ),
      ),
    );
  }
}

/// Logo on the left, reply on the right.
class _AiRow extends StatelessWidget {
  const _AiRow({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(padding: EdgeInsets.only(top: 2), child: PetleeMark(size: 28)),
      const SizedBox(width: 8),
      Expanded(child: child),
    ],
  );
}

class _UserBubble extends StatelessWidget {
  const _UserBubble(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Align(
      alignment: Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: .82,
        alignment: Alignment.centerRight,
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: c.btn,
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6)),
            ),
            child: Text(text, style: PPText.text(14.5, height: 21, color: c.btnFg)),
          ),
        ),
      ),
    );
  }
}

/// Chat urgency tag (design: "Likely OK at home").
const _chatUrgency = {'monitor': 'Likely OK at home', 'soon': 'Watch closely', 'today': 'Needs care today', 'emergency': 'Emergency'};

class _AiBubble extends StatelessWidget {
  const _AiBubble(this.m, {required this.onAction, required this.petLine, required this.he});
  final ChatMsg m;
  final ValueChanged<ChatAction> onAction;
  final String petLine;
  final String he;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final u = m.urgency;
    final tri = m.triage == null ? null : TriageResult.fromJson(m.triage!);
    final watch = tri == null || u == 'emergency'
        ? const <String>[]
        : tri.goNowIf.take(2).map((s) => lowerFirst(s.replaceAll(RegExp(r'\bthey\b', caseSensitive: false), he).replaceAll(RegExp(r'\.$'), ''))).toList();
    final noteStyle = PPText.text(12.5, height: 18.1, color: c.amber);
    return _AiRow(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.line),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(22), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (u != null) ...[
              Row(
                children: [
                  urgencyBadge(context, u, text: _chatUrgency[u] ?? urgencyLabel(u)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      petLine,
                      textAlign: TextAlign.right,
                      style: PPText.xs.copyWith(color: c.ink3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            AnswerText(m.fromAi ? AiCloud.tidy(m.text) : m.text),
            if (m.bullets.isNotEmpty) ...[
              if (u != null && u != 'emergency') ...[const SizedBox(height: 12), Text(u == 'today' ? 'Do this today' : 'For the next 24 hours', style: PPText.h4.copyWith(color: c.ink))],
              BulletList(m.bullets),
            ],
            if (watch.isNotEmpty) ...[
              const SizedBox(height: 12),
              PPNotice(
                '',
                icon: PPIcons.alert,
                child: Text.rich(
                  TextSpan(
                    style: noteStyle,
                    children: [
                      TextSpan(
                        text: 'Get help fast',
                        style: noteStyle.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ' if ${joinOr(watch)}.'),
                    ],
                  ),
                ),
              ),
            ],
            if (m.actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in m.actions)
                    SmallChip(
                      a.kind == 'triage' ? 'Full check' : a.label,
                      icon: a.kind == 'danger' ? PPIcons.phone : (a.kind == 'triage' ? PPIcons.arrow : null),
                      color: a.kind == 'danger' ? c.sos : null,
                      onTap: () => onAction(a),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Typing extends StatefulWidget {
  const _Typing();
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Semantics(
      label: 'Petlee AI is typing',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: PetleeMark(size: 28)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.line),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(20)),
            ),
            child: AnimatedBuilder(
              animation: _a,
              builder: (_, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Opacity(
                        opacity: PPMotion.reduced(context) ? .6 : (.3 + .7 * (1 - ((_a.value * 3 - i) % 3).clamp(0, 1))).clamp(.3, 1),
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: c.ink3, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "New conversation": Petlee doesn't use the messages above it.
class _TopicDivider extends StatelessWidget {
  const _TopicDivider();

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final line = Expanded(child: Container(height: 1, color: c.line));
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 16),
      child: Row(children: [
        line,
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('New conversation', style: PPText.xs.copyWith(color: c.ink3))),
        line,
      ]),
    );
  }
}
