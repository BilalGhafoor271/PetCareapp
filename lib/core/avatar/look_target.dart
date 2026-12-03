import 'package:material_ui/material_ui.dart';

/// Where the pet avatars should look: the last pointer position on screen (mouse cursor, finger
/// or trackpad), in global coordinates. Avatars look back to the front after [idle] without input.
class LookTarget {
  LookTarget._();
  static Offset? _position;
  static DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  static const idle = Duration(milliseconds: 2500);

  /// Time source (tests replace it).
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// The current point to look at, or null when nobody has touched or moved for a while.
  static Offset? get current => clock().difference(_last) > idle ? null : _position;

  /// How long since the last pointer input.
  static Duration get idleFor => clock().difference(_last);

  static void update(Offset globalPosition) {
    _position = globalPosition;
    _last = clock();
  }

  // ---- scrolling: the eyes look against the scroll (page moves up → look down)
  static Offset _scroll = Offset.zero;
  static DateTime _scrollAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const scrollHold = Duration(milliseconds: 600);

  /// [delta] is the scroll offset change in logical pixels (positive = page content moved up/left).
  static void scrolled(Offset delta) {
    // Even a slow scroll (1–2 px per frame) turns the eyes fully.
    _scroll = Offset((delta.dx / 2).clamp(-1.0, 1.0), (delta.dy / 2).clamp(-1.0, 1.0));
    _scrollAt = clock();
  }

  /// While a scroll is moving: a direction in -1..1 for each axis (y > 0 = look down). Otherwise null.
  static Offset? get scrollLook => clock().difference(_scrollAt) > scrollHold ? null : _scroll;
}

/// Wraps the app and records every pointer move, hover, touch and scroll for [LookTarget].
/// Translucent: it never blocks taps or scrolling.
class LookTracker extends StatelessWidget {
  const LookTracker({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => LookTarget.update(e.position),
        onPointerMove: (e) => LookTarget.update(e.position),
        onPointerHover: (e) => LookTarget.update(e.position),
        onPointerUp: (e) => LookTarget.update(e.position),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            final d = n.scrollDelta ?? 0;
            if (d != 0) LookTarget.scrolled(n.metrics.axis == Axis.vertical ? Offset(0, d) : Offset(d, 0));
            return false; // let the notification keep bubbling
          },
          child: child,
        ),
      );
}
