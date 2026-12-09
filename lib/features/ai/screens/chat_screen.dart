import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../../../engine/no_vet.dart';
import '../../../engine/symptom_engine.dart';
import '../../../engine/triage.dart';
import '../ai_brain.dart';
import '../ai_store.dart';
import '../widgets/ai_widgets.dart';

/// Offline assistant chat. Every answer comes from the bundled engine, food list and guides.
/// Conversations are kept per pet when "AI memory" is on (Settings), otherwise only for this visit.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.first, this.replyDelay = const Duration(milliseconds: 700)});
  final String? first;
  final Duration replyDelay;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctl = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMsg> _session = []; // used when AI memory is off
  bool _typing = false;
  bool _started = false;
  Timer? _debounce, _reply;
  List<ScoredCondition> _live = const [];
  late final AiBrain _brain = AiBrain(SymptomEngine.instance);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final arg = widget.first ?? ModalRoute.of(context)?.settings.arguments as String?;
      if (arg != null && arg.trim().isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _send(arg));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _reply?.cancel();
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

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  void _onChanged(String t) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final pet = context.appRead.pets.active;
      setState(() => _live = pet == null ? const [] : _brain.liveSuggest(t, pet.species, ageYears: pet.ageYears));
    });
  }

  void _send(String raw) {
    final text = raw.trim();
    if (text.isEmpty || _typing) return;
    final app = context.appRead;
    final pet = app.pets.active;
    _ctl.clear();
    _debounce?.cancel();
    setState(() => _live = const []);
    _add(ChatMsg(id: newId('m'), fromAi: false, text: text, date: DateTime.now()));
    if (pet == null) return;
    if (_memoryOn) {
      for (final f in _brain.factsIn(text)) {
        app.ai.remember(pet.id, f);
      }
    }
    setState(() => _typing = true);
    _toEnd();
    final reply = _brain.reply(text, petInfo(pet), region: regionOf(app), memory: _memoryOn ? app.ai.memory(pet.id) : const [], remember: _memoryOn);
    _reply = Timer(widget.replyDelay, () {
      if (!mounted) return;
      setState(() => _typing = false);
      _add(reply);
    });
  }

  void _action(ChatMsg m, ChatAction a) {
    if (a.kind == 'triage' && m.triage != null) {
      Navigator.pushNamed(context, Routes.triage, arguments: TriageResult.fromJson(m.triage!));
    } else {
      Navigator.pushNamed(context, a.route, arguments: a.arg);
    }
  }

  Future<void> _menu() async {
    final app = context.appRead;
    final pet = app.pets.active;
    if (pet == null) return;
    await showPPSheet(context, title: 'Petlee AI', builder: (ctx) {
      final mem = app.ai.memory(pet.id);
      final c = ctx.pp;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(app.account.aiMemory ? 'What I remember about ${pet.name}' : 'AI memory is off. Chats are not saved.', style: PPText.label.copyWith(color: c.ink2)),
        const SizedBox(height: 4),
        if (app.account.aiMemory && mem.isEmpty) Text('Nothing yet. Tell me things like "${pet.name} is allergic to beef".', style: PPText.xs.copyWith(color: c.ink3)),
        if (app.account.aiMemory) BulletList(mem),
        const SizedBox(height: 16),
        Text('Runs fully on your phone. Nothing is sent online.', style: PPText.xs.copyWith(color: c.ink3)),
        const SizedBox(height: 16),
        PPButton('AI settings', kind: PPButtonKind.secondary, icon: PPIcons.sliders, onTap: () {
          Navigator.pop(ctx);
          Navigator.pushNamed(context, Routes.aiSettings);
        }),
        const SizedBox(height: 8),
        PPButton('Clear this chat', kind: PPButtonKind.danger, onTap: () {
          app.ai.clearChat(pet.id);
          setState(_session.clear);
          Navigator.pop(ctx);
        }),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = context.pp;
    final pet = app.pets.active;
    final msgs = _messages(app);
    final name = pet?.name ?? 'your pet';
    final he = pet?.sex == 'f' ? 'she' : 'he';
    final lastAi = msgs.lastWhere((m) => m.fromAi, orElse: () => ChatMsg(id: '', fromAi: true, text: '', date: DateTime.now()));
    final chips = _typing ? const <String>[] : (msgs.isEmpty ? ['$name is vomiting', 'Is chocolate safe?', 'First aid for choking', 'How much exercise?'] : lastAi.chips);
    final petLine = pet == null ? '' : [pet.name, if (pet.ageLabel.isNotEmpty) pet.ageLabel, if (pet.weightKg != null) Fmt.weight(pet.weightKg!, app.account.weightUnit)].join(' · ');

    final items = <Widget>[];
    for (var i = 0; i < msgs.length; i++) {
      final m = msgs[i];
      if (i == 0 || m.date.difference(msgs[i - 1].date).inMinutes > 30) {
        items.add(Padding(
          padding: EdgeInsets.only(top: i == 0 ? 2 : 6, bottom: 14),
          child: Text('${Fmt.dayLabel(m.date)} · ${Fmt.time(m.date)}', textAlign: TextAlign.center, style: PPText.xs.copyWith(color: c.ink3)),
        ));
      }
      items.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: m.fromAi ? _AiBubble(m, petLine: petLine, he: he, onAction: (a) => _action(m, a)) : _UserBubble(m.text),
      ));
    }

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // nav bar (design `.nb`)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: SizedBox(
              height: 52,
              child: Row(children: [
                PPIconButton(PPIcons.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Petlee AI', style: PPText.h4.copyWith(color: c.ink), maxLines: 1),
                    Text('About $name · works offline', style: PPText.text(12, color: c.ink3), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const SizedBox(width: 10),
                PPIconButton(PPIcons.sliders, label: 'Chat options', background: Colors.transparent, onTap: _menu),
              ]),
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
              children: [
                if (msgs.isEmpty) _Welcome(name: name),
                ...items,
                if (_typing) const _Typing(),
              ],
            ),
          ),
          // dock
          Container(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + MediaQuery.paddingOf(context).bottom),
            color: c.ground,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (_live.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(children: [
                      Text('Sounds like', style: PPText.text(12, weight: 700, color: c.ink3)),
                      for (final s in _live)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: SmallChip(s.condition.shortName, onTap: () => Navigator.pushNamed(context, Routes.condition, arguments: s.id)),
                        ),
                    ]),
                  ),
                ),
              if (chips.isNotEmpty && _live.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(children: [for (final q in chips) Padding(padding: const EdgeInsets.only(right: 8), child: SmallChip(q, onTap: () => _send(q)))]),
                  ),
                ),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: const EdgeInsets.fromLTRB(18, 0, 6, 0),
                    decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(26), border: Border.all(color: c.line)),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          key: const Key('ai-chat-input'),
                          controller: _ctl,
                          onChanged: _onChanged,
                          onSubmitted: _send,
                          textInputAction: TextInputAction.send,
                          minLines: 1,
                          maxLines: 4,
                          cursorColor: c.ink,
                          style: PPText.text(15.5, color: c.ink),
                          decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: 'Ask about $name', hintStyle: PPText.text(15.5, color: c.ink3), contentPadding: const EdgeInsets.symmetric(vertical: 15)),
                        ),
                      ),
                      PPIconButton(PPIcons.mic, label: 'Dictate', background: Colors.transparent, color: c.ink2, onTap: () => toastPP(context, "Tap the mic on your keyboard to dictate.")),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                PPIconButton(PPIcons.up, key: const Key('ai-chat-send'), label: 'Send', size: 52, iconSize: 22, background: c.btn, color: c.btnFg, border: false, onTap: () => _send(_ctl.text)),
              ]),
              const SizedBox(height: 10),
              const AiDisclaimer(text: 'General guidance, not a diagnosis. Works offline.'),
            ]),
          ),
        ]),
      ),
    );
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
          child: Text('Hi! Tell me what is going on with $name. I can check symptoms, foods and first aid, right on your phone.', style: PPText.p.copyWith(color: c.ink)),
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
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 2), child: PetleeMark(size: 28)),
        const SizedBox(width: 8),
        Expanded(child: child),
      ]);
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
            decoration: BoxDecoration(color: c.btn, borderRadius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6))),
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
    final watch = tri == null || u == 'emergency' ? const <String>[] : cleanList(tri.goNowIf).take(2).map((s) => lowerFirst(s.replaceAll(RegExp(r'\bthey\b', caseSensitive: false), he).replaceAll(RegExp(r'\.$'), ''))).toList();
    final noteStyle = PPText.text(12.5, height: 18.1, color: c.amber);
    return _AiRow(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.line),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(22), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(22)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (u != null) ...[
            Row(children: [
              urgencyBadge(context, u, text: _chatUrgency[u] ?? urgencyLabel(u)),
              const SizedBox(width: 8),
              Expanded(child: Text(petLine, textAlign: TextAlign.right, style: PPText.xs.copyWith(color: c.ink3), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 12),
          ],
          Text(m.text, style: PPText.p.copyWith(color: c.ink)),
          if (m.bullets.isNotEmpty) ...[
            if (u != null && u != 'emergency') ...[
              const SizedBox(height: 12),
              Text(u == 'today' ? 'Do this today' : 'For the next 24 hours', style: PPText.h4.copyWith(color: c.ink)),
            ],
            BulletList(m.bullets),
          ],
          if (watch.isNotEmpty) ...[
            const SizedBox(height: 12),
            PPNotice('', icon: PPIcons.alert, child: Text.rich(TextSpan(style: noteStyle, children: [
              TextSpan(text: 'Get help fast', style: noteStyle.copyWith(fontWeight: FontWeight.w700)),
              TextSpan(text: ' if ${joinOr(watch)}.'),
            ]))),
          ],
          if (m.actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in m.actions)
                SmallChip(
                  a.kind == 'triage' ? 'Full check' : a.label,
                  icon: a.kind == 'danger' ? PPIcons.phone : (a.kind == 'triage' ? PPIcons.arrow : null),
                  color: a.kind == 'danger' ? c.sos : null,
                  onTap: () => onAction(a),
                ),
            ]),
          ],
        ]),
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
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 2), child: PetleeMark(size: 28)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: c.surface, border: Border.all(color: c.line), borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(20))),
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Opacity(
                    opacity: PPMotion.reduced(context) ? .6 : (.3 + .7 * (1 - ((_a.value * 3 - i) % 3).clamp(0, 1))).clamp(.3, 1),
                    child: Container(width: 7, height: 7, decoration: BoxDecoration(color: c.ink3, shape: BoxShape.circle)),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
