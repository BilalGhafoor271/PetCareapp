import 'package:material_ui/material_ui.dart';

import '../core/avatar/roaming_pet.dart';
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
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.ground.withValues(alpha: 0), c.ground], stops: const [0, .55])),
              ),
            ),
          ),
          Positioned(left: 16, right: 16, bottom: 26 + MediaQuery.paddingOf(context).bottom * .3, child: PetPerch(ground: true, child: PPTabBar(current: _tab, onSelect: goTo))),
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

/// Floating ink capsule tab bar (design v2): the current tab is a yolk pill with its label,
/// the others are icons only.
class PPTabBar extends StatelessWidget {
  const PPTabBar({super.key, required this.current, required this.onSelect});
  final AppTab current;
  final ValueChanged<AppTab> onSelect;

  static const _items = [
    (AppTab.home, 'Home', PPIcons.home),
    (AppTab.health, 'Health', PPIcons.heart),
    (AppTab.money, 'Money', PPIcons.wallet),
    (AppTab.community, 'Community', PPIcons.users),
    (AppTab.ai, 'Ask', PPIcons.ask),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final reduced = PPMotion.reduced(context);
    final dur = reduced ? Duration.zero : const Duration(milliseconds: 250);
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: c.tab,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x8C140E08), blurRadius: 40, spreadRadius: -16, offset: Offset(0, 18))],
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final (tab, label, icon) in _items)
          _slot(tab == current, Semantics(
            button: true,
            selected: tab == current,
            label: label,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(tab),
              child: ExcludeSemantics(
                child: AnimatedContainer(
                  duration: dur,
                  curve: Curves.easeOut,
                  height: 50,
                  constraints: const BoxConstraints(minWidth: 46),
                  padding: tab == current ? const EdgeInsets.fromLTRB(12, 0, 15, 0) : EdgeInsets.zero,
                  decoration: BoxDecoration(color: tab == current ? PPColors.yolk : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                    PPIcon(icon, size: 22, color: tab == current ? PPColors.onYolk : c.tabFg),
                    if (tab == current) ...[
                      const SizedBox(width: 7),
                      Flexible(child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: PPText.tab.copyWith(color: PPColors.onYolk))),
                    ],
                  ]),
                ),
              ),
            ),
          )),
      ]),
    );
  }

  /// Only the active pill may shrink (its label fades), so icons never get squeezed.
  static Widget _slot(bool active, Widget child) => active ? Flexible(child: child) : child;
}
