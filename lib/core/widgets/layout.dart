import 'package:material_ui/material_ui.dart';

import '../icons/icons.dart';
import '../theme/colors.dart';
import '../theme/motion.dart';
import '../theme/text.dart';
import 'buttons.dart';

/// Space to leave at the bottom of tab screens so content clears the floating tab bar.
const double kTabBarClearance = 124;

/// Tab screen layout: large title (34/38) that fades into a blurred mini bar when scrolled,
/// optional trailing actions, and a scrolling column of [children] with 16 pt gaps.
class PPTabPage extends StatefulWidget {
  const PPTabPage({super.key, required this.title, required this.children, this.actions = const [], this.header, this.gap = 16, this.bottom, this.titleWidget});
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? header; // replaces the large title row entirely (Home uses this)
  final Widget? titleWidget; // custom title (e.g. AI orb + title)
  final double gap;
  final Widget? bottom; // fixed widget above the tab bar (e.g. AI composer dock)

  @override
  State<PPTabPage> createState() => _PPTabPageState();
}

class _PPTabPageState extends State<PPTabPage> {
  final _scroll = ScrollController();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final s = _scroll.offset > 34;
      if (s != _scrolled) setState(() => _scrolled = s);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final top = MediaQuery.paddingOf(context).top;
    final reduced = PPMotion.reduced(context);
    final dur = reduced ? Duration.zero : const Duration(milliseconds: 320);
    return Stack(children: [
      ListView(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(20, top + 10, 20, kTabBarClearance + (widget.bottom != null ? 110 : 0)),
        children: [
          widget.header ??
              AnimatedOpacity(
                duration: dur,
                opacity: _scrolled ? 0 : 1,
                child: Row(children: [
                  Expanded(child: widget.titleWidget ?? Text(widget.title, style: PPText.largeTitle.copyWith(color: c.ink))),
                  ...widget.actions.expand((a) => [const SizedBox(width: 8), a]),
                ]),
              ),
          for (final w in widget.children) ...[SizedBox(height: widget.gap), w],
        ],
      ),
      // mini bar
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          ignoring: !_scrolled,
          child: AnimatedOpacity(
            duration: dur,
            opacity: _scrolled ? 1 : 0,
            child: Container(
              padding: EdgeInsets.only(top: top + 10, bottom: 12),
              decoration: BoxDecoration(color: c.ground.withValues(alpha: .96), border: Border(bottom: BorderSide(color: c.line))),
              alignment: Alignment.center,
              child: Text(widget.title, style: PPText.h4.copyWith(color: c.ink)),
            ),
          ),
        ),
      ),
      if (widget.bottom != null) Positioned(left: 0, right: 0, bottom: 0, child: widget.bottom!),
    ]);
  }
}

/// Pushed (non-tab) screen: back button, centred title + optional subtitle, scrolling body,
/// optional sticky bottom area (e.g. a CTA). Use for detail screens, flows and forms.
class PPSubPage extends StatelessWidget {
  const PPSubPage({super.key, required this.title, this.subtitle, required this.children, this.bottom, this.trailing, this.gap = 16, this.padding = const EdgeInsets.fromLTRB(20, 2, 20, 40), this.largeTitle = false, this.onBack, this.bottomNote});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final Widget? bottom;
  final Widget? trailing;
  final double gap;
  final EdgeInsets padding;
  final bool largeTitle; // big left-aligned title instead of centred bar title
  final VoidCallback? onBack;
  final String? bottomNote; // small grey line under the bottom button

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // nav bar (design v2 `.nb`): round back button, centred title with an optional small subtitle
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: SizedBox(
              height: 52,
              child: Row(children: [
                PPIconButton(PPIcons.back, label: 'Back', onTap: onBack ?? () => Navigator.of(context).maybePop()),
                const SizedBox(width: 10),
                Expanded(
                  child: largeTitle
                      ? Text(title, style: PPText.d3.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis)
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(title, style: PPText.h4.copyWith(color: c.ink), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                          if (subtitle != null) Text(subtitle!, style: PPText.text(12, color: c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ]),
                ),
                const SizedBox(width: 10),
                trailing ?? const SizedBox(width: 42),
              ]),
            ),
          ),
          Expanded(
            child: ListView(
              padding: padding.copyWith(bottom: padding.bottom + (bottom != null ? 100 : 0) + MediaQuery.paddingOf(context).bottom),
              children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]]],
            ),
          ),
        ]),
      ),
      bottomNavigationBar: bottom == null ? null : PPBottomBar(note: bottomNote, child: bottom!),
    );
  }
}

/// Sticky bottom area ("dock" in the design) with a fade into the page colour, for the main CTA of a flow.
class PPBottomBar extends StatelessWidget {
  const PPBottomBar({super.key, required this.child, this.note});
  final Widget child;
  final String? note;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.ground.withValues(alpha: 0), c.ground], stops: const [0, .3])),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        child,
        if (note != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note!, style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center)),
      ]),
    );
  }
}

/// Cards enter: rise 12 px + fade, 520 ms, staggered by [index] * 80 ms. Plays once.
class PPEnter extends StatefulWidget {
  const PPEnter({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  State<PPEnter> createState() => _PPEnterState();
}

class _PPEnterState extends State<PPEnter> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: PPMotion.enter);

  @override
  void initState() {
    super.initState();
    Future.delayed(PPMotion.stagger * widget.index, () {
      if (mounted) _a.forward();
    });
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (PPMotion.reduced(context)) return widget.child;
    final t = CurvedAnimation(parent: _a, curve: PPMotion.standard);
    return AnimatedBuilder(
      animation: t,
      builder: (_, child) => Opacity(opacity: t.value, child: Transform.translate(offset: Offset(0, PPMotion.rise * (1 - t.value)), child: child)),
      child: widget.child,
    );
  }
}

/// Bottom sheet in the app style (radius 30, drag handle). Returns the sheet's result.
Future<T?> showPPSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder, bool scroll = true}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final c = ctx.pp;
      final body = Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: PPText.d3.copyWith(color: c.ink)),
          const SizedBox(height: 16),
          builder(ctx),
        ]),
      );
      return scroll ? SingleChildScrollView(child: body) : body;
    },
  );
}

/// Confirmation dialog in the app style. Returns true when confirmed.
Future<bool> confirmPP(BuildContext context, {required String title, String? message, String confirm = 'Confirm', bool danger = false}) async {
  final r = await showPPSheet<bool>(context, title: title, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (message != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(message, style: PPText.body.copyWith(color: ctx.pp.ink2))),
        PPButton(confirm, kind: danger ? PPButtonKind.strong : PPButtonKind.primary, onTap: () => Navigator.pop(ctx, true)),
        const SizedBox(height: 8),
        PPButton('Cancel', kind: PPButtonKind.secondary, onTap: () => Navigator.pop(ctx, false)),
      ]));
  return r ?? false;
}

/// Dispose text controllers used in a bottom sheet, after its closing animation has finished
/// (disposing straight away crashes the fields that are still animating out).
void disposeAfterSheet(List<TextEditingController> controllers) {
  Future.delayed(const Duration(seconds: 1), () {
    for (final c in controllers) {
      c.dispose();
    }
  });
}

void toastPP(BuildContext context, String message) => snackPP(context, message, duration: const Duration(seconds: 2));

/// A short message at the bottom. It always hides by itself (a message with a button would
/// otherwise stay forever), can be swiped sideways or tapped away, and on the tab pages it sits
/// above the tab bar so it never blocks changing page.
void snackPP(BuildContext? context, String message,
    {String? action, VoidCallback? onAction, bool? aboveTabs, Duration duration = const Duration(seconds: 3), ScaffoldMessengerState? messenger}) {
  final m = messenger ?? (context == null ? null : ScaffoldMessenger.maybeOf(context));
  if (m == null) return;
  // the tab pages live in the first route; pushed pages and sheets have no tab bar under them
  final tabs = aboveTabs ?? (context != null && (ModalRoute.of(context)?.isFirst ?? false));
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: GestureDetector(behavior: HitTestBehavior.opaque, onTap: m.hideCurrentSnackBar, child: Text(message)),
      duration: duration,
      persist: false,
      dismissDirection: DismissDirection.horizontal,
      margin: EdgeInsets.fromLTRB(16, 0, 16, tabs ? 106 : 16),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
    ));
}
