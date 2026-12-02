import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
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
    await showPPSheet(context, title: 'PawPilot AI', builder: (ctx) {
      final mem = app.ai.memory(pet.id);
      final c = ctx.pp;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(app.account.aiMemory ? 'What I remember about ${pet.name}' : 'AI memory is off. Chats are not saved.', style: PPText.label.copyWith(color: c.ink)),
        const SizedBox(height: 8),
        if (app.account.aiMemory && mem.isEmpty) Text('Nothing yet. Tell me things like "${pet.name} is allergic to beef".', style: PPText.caption.copyWith(color: c.muted)),
        if (app.account.aiMemory) BulletList(mem),
        const SizedBox(height: 16),
        Text('Runs fully on your phone. Nothing is sent online.', style: PPText.caption.copyWith(color: c.muted)),
        const SizedBox(height: 16),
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
    final lastAi = msgs.lastWhere((m) => m.fromAi, orElse: () => ChatMsg(id: '', fromAi: true, text: '', date: DateTime.now()));
    final chips = _typing ? const <String>[] : (msgs.isEmpty ? ['$name is vomiting', 'Is chocolate safe?', 'First aid for choking', 'How much exercise?'] : lastAi.chips);

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(children: [
              PPIconButton(PPIcons.back, label: 'Back', square: true, background: Colors.transparent, onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 4),
              const AiOrb(size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('PawPilot AI', style: PPText.headline.copyWith(color: c.ink, fontSize: 16)),
                  Text('About $name · offline', style: PPText.caption.copyWith(color: c.skyText, fontSize: 12)),
                ]),
              ),
              PPIconButton(PPIcons.gear, label: 'Chat options', background: Colors.transparent, onTap: _menu),
            ]),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              children: [
                if (msgs.isEmpty) _Welcome(name: name),
                for (final m in msgs) Padding(padding: const EdgeInsets.only(bottom: 12), child: m.fromAi ? _AiBubble(m, onAction: (a) => _action(m, a)) : _UserBubble(m.text)),
                if (_typing) const _Typing(),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 10 + MediaQuery.paddingOf(context).bottom),
            decoration: BoxDecoration(color: c.ground, border: Border(top: BorderSide(color: c.line))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (_live.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const AiLabel('Sounds like'),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final s in _live)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: SkyChip(s.condition.shortName, height: 34, onTap: () => Navigator.pushNamed(context, Routes.condition, arguments: s.id)),
                            ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              if (chips.isNotEmpty && _live.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [for (final q in chips) Padding(padding: const EdgeInsets.only(right: 8), child: SkyChip(q, height: 36, onTap: () => _send(q)))]),
                  ),
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 5, 5, 5),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.isDark ? c.skySoft : const Color(0xFFCFE0F3), width: 1.5)),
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
                      style: PPText.text(16, color: c.ink),
                      decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: 'Ask about $name', hintStyle: PPText.text(16, color: c.muted), contentPadding: const EdgeInsets.symmetric(vertical: 12)),
                    ),
                  ),
                  PPIconButton(PPIcons.send, key: const Key('ai-chat-send'), label: 'Send', background: c.sky, color: Colors.white, onTap: () => _send(_ctl.text)),
                ]),
              ),
              const SizedBox(height: 6),
              const AiDisclaimer(text: 'AI guidance, not a diagnosis. Works offline.'),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: PPAiNote(
        title: 'PAWPILOT AI',
        child: Text('Hi! Tell me what is going on with $name. I can check symptoms, foods and first aid, right on your phone.'),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 290),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: c.ink, borderRadius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6))),
          child: Text(text, style: PPText.text(16, height: 22, color: c.onInk)),
        ),
      ),
    );
  }
}

class _AiBubble extends StatelessWidget {
  const _AiBubble(this.m, {required this.onAction});
  final ChatMsg m;
  final ValueChanged<ChatAction> onAction;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Container(width: 30, height: 30, decoration: BoxDecoration(color: c.sky, shape: BoxShape.circle), alignment: Alignment.center, child: PPIcon(PPIcons.spark, size: 16, color: Colors.white)),
      const SizedBox(width: 8),
      Flexible(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: c.surface, borderRadius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomRight: Radius.circular(20), bottomLeft: Radius.circular(6))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const AiLabel('AI'),
              if (m.urgency != null) ...[const Spacer(), urgencyBadge(context, m.urgency!)],
            ]),
            const SizedBox(height: 6),
            Text(m.text, style: PPText.text(16, height: 22, color: c.ink)),
            if (m.bullets.isNotEmpty) BulletList(m.bullets, dot: c.sky),
            if (m.actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in m.actions)
                  PPPillButton(
                    a.label,
                    icon: a.kind == 'danger' ? PPIcons.alarm : PPIcons.arrow,
                    background: a.kind == 'danger' ? c.redSoft : c.skySoft,
                    color: a.kind == 'danger' ? c.redText : c.skyText,
                    onTap: () => onAction(a),
                  ),
              ]),
            ],
          ]),
        ),
      ),
    ]);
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
      label: 'PawPilot AI is typing',
      child: Row(children: [
        Container(width: 30, height: 30, decoration: BoxDecoration(color: c.sky, shape: BoxShape.circle), alignment: Alignment.center, child: PPIcon(PPIcons.spark, size: 16, color: Colors.white)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Opacity(
                    opacity: PPMotion.reduced(context) ? .6 : (.3 + .7 * (1 - ((_a.value * 3 - i) % 3).clamp(0, 1))).clamp(.3, 1),
                    child: Container(width: 8, height: 8, decoration: BoxDecoration(color: c.skyText, shape: BoxShape.circle)),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
