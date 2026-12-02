import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/widgets/widgets.dart';
import '../features/ai/ai_tab.dart';
import '../features/community/community_tab.dart';
import '../features/health/health_tab.dart';
import '../features/home/home_tab.dart';
import '../features/money/money_tab.dart';

/// The five tabs (design "Navigation"): Home, Health, Money, Community, AI.
/// Settings opens from the profile button on Home. Switch tabs from anywhere with
/// `ShellScope.of(context)?.goTo(AppTab.health)`.
enum AppTab { home, health, money, community, ai }

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  AppTab _tab = AppTab.home;

  void goTo(AppTab t) {
    if (t == _tab) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = t);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return ShellScope(
      goTo: goTo,
      current: _tab,
      child: Scaffold(
        backgroundColor: c.ground,
        body: Stack(children: [
          IndexedStack(index: _tab.index, children: const [HomeTab(), HealthTab(), MoneyTab(), CommunityTab(), AiTab()]),
          // soft fade behind the floating bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 120,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.ground.withValues(alpha: 0), c.ground.withValues(alpha: .92), c.ground], stops: const [0, .45, 1])),
              ),
            ),
          ),
          Positioned(left: 14, right: 14, bottom: 14 + MediaQuery.paddingOf(context).bottom * .6, child: PPTabBar(current: _tab, onSelect: goTo)),
        ]),
      ),
    );
  }
}

class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.goTo, required this.current, required super.child});
  final void Function(AppTab) goTo;
  final AppTab current;
  static ShellScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellScope>();
  @override
  bool updateShouldNotify(ShellScope old) => old.current != current;
}

/// Floating glass tab bar with a sliding pill (sky blue on the AI tab).
class PPTabBar extends StatelessWidget {
  const PPTabBar({super.key, required this.current, required this.onSelect});
  final AppTab current;
  final ValueChanged<AppTab> onSelect;

  static final _items = [
    (AppTab.home, 'Home', PPIcons.tabHome),
    (AppTab.health, 'Health', PPIcons.tabHealth),
    (AppTab.money, 'Money', PPIcons.tabMoney),
    (AppTab.community, 'Community', PPIcons.tabCommunity),
    (AppTab.ai, 'AI', PPIcons.tabAI),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final reduced = PPMotion.reduced(context);
    final ai = current == AppTab.ai;
    return Container(
      height: 66,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Color(0x241F3A2E), blurRadius: 28, offset: Offset(0, 8))],
      ),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / 5;
        return Stack(children: [
          AnimatedPositioned(
            duration: reduced ? Duration.zero : const Duration(milliseconds: 550),
            curve: const Cubic(0.34, 1.22, 0.64, 1),
            left: current.index * w,
            top: 0,
            bottom: 0,
            width: w,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(color: ai ? c.skySoft : c.leafSoft, borderRadius: BorderRadius.circular(20)),
            ),
          ),
          Row(children: [
            for (final (tab, label, icon) in _items)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: tab == current,
                  label: label,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelect(tab),
                    child: ExcludeSemantics(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AnimatedScale(
                          scale: tab == current && !reduced ? 1.08 : 1,
                          duration: const Duration(milliseconds: 350),
                          curve: const Cubic(0.34, 1.5, 0.64, 1),
                          child: PPIcon(PPIcons.tab(icon, filled: tab == current), size: 24, color: tab == current ? (tab == AppTab.ai ? c.skyText : c.ink) : c.muted),
                        ),
                        const SizedBox(height: 2),
                        Text(label, style: PPText.tab.copyWith(color: tab == current ? (tab == AppTab.ai ? c.skyText : c.ink) : c.muted, fontWeight: tab == current ? FontWeight.w800 : FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}
