import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderIndexedStack, RenderOffstage;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_services.dart';
import 'avatar_catalog.dart';
import 'look_target.dart';
import 'sticker_rig.dart';

/// A spot the roaming pet can jump onto and sit on: buttons, and the tab bar it walks along
/// ([ground]). Wrap a widget in it to make it a perch; it costs nothing when no pet is roaming.
class PetPerch extends StatefulWidget {
  const PetPerch({super.key, required this.child, this.ground = false, this.standOn = true, this.solid = false});
  final Widget child;

  /// The pet walks along the top of a ground perch (the tab bar) instead of sitting on it.
  final bool ground;

  /// False for something the pet must not stand on.
  final bool standOn;

  /// A big block (e.g. the Home banner with the big pet): a surface just below it only counts where
  /// there is room for most of the pet under it, so the pet is never squashed up against it.
  final bool solid;

  @override
  State<PetPerch> createState() => PetPerchState();
}

/// Inside this, nothing is a perch: the roaming pet does not stand on it (e.g. the Home banner,
/// which already shows the big pet).
class NoPetPerches extends InheritedWidget {
  const NoPetPerches({super.key, required super.child});

  @override
  bool updateShouldNotify(NoPetPerches old) => false;
}

class PetPerchState extends State<PetPerch> {
  static final Set<PetPerchState> all = {};
  ModalRoute<Object?>? _route;
  ValueListenable<TickerModeData>? _ticker;
  bool _blocked = false;

  bool get ground => widget.ground;
  bool get standOn => widget.standOn;
  bool get solid => widget.solid;

  @override
  void initState() {
    super.initState();
    all.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _ticker = TickerMode.getValuesNotifier(context);
    _blocked = context.getInheritedWidgetOfExactType<NoPetPerches>() != null;
  }

  @override
  void dispose() {
    all.remove(this);
    super.dispose();
  }

  Duration? _stamp;
  Rect? _rect;

  /// Where it is on screen, or null when it is on a hidden tab, under another page or sheet, or not
  /// laid out yet. Worked out once per frame.
  Rect? get rect {
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    if (_stamp == now) return _rect;
    _stamp = now;
    return _rect = _measure();
  }

  Rect? _measure() {
    if (_blocked || !mounted || !(_ticker?.value.enabled ?? true) || !(_route?.isCurrent ?? true)) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    // hidden tabs stay alive in an IndexedStack (and offstage things too): those are not visible
    RenderObject child = box;
    var parent = box.parent;
    while (parent != null) {
      if (parent is RenderOffstage && parent.offstage) return null;
      if (parent is RenderIndexedStack) {
        var i = 0, at = -1;
        parent.visitChildren((c) {
          if (identical(c, child)) at = i;
          i++;
        });
        if (at != parent.index) return null;
      }
      child = parent;
      parent = parent.parent;
    }
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A flat surface the pet can stand on: the top edge of a card, tile or button ([perch]), or the
/// floor (the top of the tab bar, or the bottom of the screen) when [perch] is null. [left] and
/// [right] are where the pet's feet can go; [edgeL] and [edgeR] are the real edges (for the ball).
class _Surface {
  const _Surface(this.perch, this.y, this.left, this.right, this.edgeL, this.edgeR);
  final PetPerchState? perch;
  final double y, left, right, edgeL, edgeR;
  bool get floor => perch == null;
  double clampX(double x) => x.clamp(left, right);
}

class _Particle {
  _Particle(this.p, this.v, this.life, this.color, this.r, {this.gravity = 0, this.grow = 0, this.star = false});
  Offset p, v;
  double age = 0;
  final double life, r, gravity, grow;
  final Color color;
  final bool star;
}

class _Ball {
  _Ball(this.x, this.y);
  double x, y, vx = 0, vy = 0, spin = 0, life = 0;
  bool air = true;
  PetPerchState? on;
  int nudges = 0;
}

class _Bone {
  _Bone(this.x, this.y, this.vx, this.vy);
  double x, y, vx, vy, t = 0;
  bool air = true;
}

class _Butterfly {
  _Butterfly(this.p);
  Offset p;
  double t = 0;
  bool leaving = false;
}

enum _Mode { walk, idle, crouch, air, act, held }

/// Little shows it puts on.
enum _Act { eat, bark, dig, nudge, butterfly, sneeze, nap, shake, hiccup, wobble, pet, happy }

/// The walking companion (the walking version of an avatar, [PetSticker.rig]), living in the app
/// like a real pet. It only comes out when it is turned on in Settings > Walking companion, where
/// you also pick which one; until then the app has no roaming pet. It obeys simple platform
/// physics: it only stands on something (the floor, or the top of a card, tile or button), waddles
/// along it, and gets to other surfaces by jumping with gravity (in steps when they are high up).
/// If what it stands on scrolls away or the tab changes, it falls onto whatever is below.
///
/// When it stops it plays: chases a ball that rolls and drops off cards, snaps at a butterfly,
/// digs up a bone, eats from a bowl, sneezes, naps with a
/// snot bubble, shakes itself dry, gets the hiccups, wobbles at a card's edge, and gets the zoomies.
/// When it eats it lowers its head and neck into the bowl (legs and body stay put), like a real pet. Tap it for a happy jump, hold it to pet it, or drag it to
/// pick it up and throw it. Hidden while the keyboard is open, and while its
/// pieces are still downloading.
class RoamingPet extends StatefulWidget {
  const RoamingPet({super.key});

  @override
  State<RoamingPet> createState() => _RoamingPetState();
}

/// While one of these is on screen the roaming pet stays away (e.g. the Ask Petlee chat, where it
/// would stand on top of the answers).
class NoRoamingPet extends StatefulWidget {
  const NoRoamingPet({super.key, required this.child});
  final Widget child;

  /// How many are on screen now.
  static final count = ValueNotifier<int>(0);

  @override
  State<NoRoamingPet> createState() => _NoRoamingPetState();
}

class _NoRoamingPetState extends State<NoRoamingPet> {
  @override
  void initState() {
    super.initState();
    // after this frame: changing it during a build would rebuild the pet mid-frame
    WidgetsBinding.instance.addPostFrameCallback((_) => NoRoamingPet.count.value++);
  }

  @override
  void dispose() {
    final c = NoRoamingPet.count;
    WidgetsBinding.instance.addPostFrameCallback((_) => c.value = math.max(0, c.value - 1));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _RoamingPetState extends State<RoamingPet> with SingleTickerProviderStateMixin {
  static const size = 64.0;
  static const walkSpeed = 50.0, runSpeed = 210.0; // points per second
  static const gravity = 2400.0; // points per second²
  static const maxRise = 300.0, maxGap = 230.0; // the furthest it can jump up / across
  static const crouchTime = .16;

  /// Build with --dart-define=PET_DEMO=true to make it show every trick in turn (for recordings).
  static const _demo = bool.fromEnvironment('PET_DEMO');
  int _demoStep = 0;
  final _visited = <PetPerchState?, double>{}; // when it last stood on each surface

  static const _barks = {
    'dog': ['Woof!', 'Woof woof!', 'Arf!'],
    'cat': ['Meow!', 'Mrrow!'],
    'rabbit': ['Squeak!', 'Eep!'],
  };
  static const _hello = ['Hey! Over here!', 'Play with me!', 'Did you log today?', 'Miss me?'];

  late final Ticker _ticker = createTicker(_tick);
  final _rand = math.Random();
  Duration _lastTick = Duration.zero;
  String _species = 'dog';
  Size _screen = Size.zero;
  EdgeInsets _pad = EdgeInsets.zero;

  // where it stands: a surface and its feet position
  PetPerchState? _on;
  bool _placed = false;
  double _x = 0, _y = 0;
  double _vx = 0, _vy = 0; // in the air
  bool _flail = false; // falling or thrown (not a planned jump)

  _Mode _mode = _Mode.idle;
  _Act _act = _Act.happy;
  double _modeTime = 0, _modeFor = 1, _life = 0;
  double _targetX = 0, _speed = 0, _dir = 1, _phase = 0;
  double _gait = 0; // goes up by 1 per stride (both feet), with the distance walked
  double _legs = 0, _tuck = 0; // a rigged avatar's legs: 0 standing .. 1 walking; 0 .. 1 tucked up

  /// How far one stride (each paw once) takes the pet, in points: a dog's long, unhurried steps
  /// (about 2 a second walking, 4 running).
  double get _stride => _run ? 54 : 26;
  double _flipX = 1; // mirrors a side-on sticker to face the way it goes
  PetSticker? _sticker;
  bool _run = false, _chasing = false, _toEdge = false, _justActed = false, _kicked = false;
  double _sinceHello = 0, _land = 1, _landHard = 0, _skid = 0, _actMark = -1;
  final List<(PetPerchState?, double)> _route = []; // jumps still to make: (surface, landing x)

  // props and effects
  double _bowlX = 0;
  _Ball? _ball;
  _Bone? _bone;
  _Butterfly? _fly;
  final List<_Particle> _fx = [];
  String? _bubble;
  double _bubbleT = 9, _heartT = 9;

  // dragging
  Offset _dragV = Offset.zero;
  double _swing = 0;

  @override
  void initState() {
    super.initState();
    _ticker.start();
    StickerLibrary.instance.addListener(_avatarsChanged);
    NoRoamingPet.count.addListener(_avatarsChanged);
  }

  // an avatar finished downloading: show the pet
  void _avatarsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    StickerLibrary.instance.removeListener(_avatarsChanged);
    NoRoamingPet.count.removeListener(_avatarsChanged);
    _ticker.dispose();
    super.dispose();
  }

  double _between(double a, double b) => a + _rand.nextDouble() * (b - a);
  T _any<T>(List<T> l) => l[_rand.nextInt(l.length)];
  String get _bark => _any(_barks[_species] ?? _barks['dog']!);

  /// A cat doesn't bark: its call is one soft meow (no lunging, no bark lines).
  bool get _meows => _species == 'cat';

  void _say(String s) {
    _bubble = s;
    _bubbleT = 0;
  }

  void _setMode(_Mode m, [double forSeconds = 0]) {
    _mode = m;
    _modeTime = 0;
    _modeFor = forSeconds;
  }

  // ---------------------------------------------------------------- surfaces

  _Surface _floor() {
    for (final p in PetPerchState.all) {
      if (!p.ground) continue;
      final r = p.rect;
      if (r != null) return _Surface(null, r.top, r.left + 24, r.right - 24, 0, _screen.width);
    }
    final y = _screen.height - _pad.bottom - 4;
    return _Surface(null, y, size * .5, _screen.width - size * .5, 0, _screen.width);
  }

  Duration? _surfStamp;
  List<_Surface> _surfCache = const [];

  /// Everything it can stand on right now (worked out once per frame): the floor, and the top
  /// edges of visible cards, tiles and buttons, minus the stretches with something right on top
  /// of them (a card just above leaves no room; the Home banner needs a whole pet's height).
  List<_Surface> _surfaces(_Surface floor) {
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    if (_surfStamp == now && _surfCache.isNotEmpty) return _surfCache;
    _surfStamp = now;
    final boxes = <(PetPerchState, Rect)>[
      for (final p in PetPerchState.all)
        if (!p.ground)
          if (p.rect case final r?) (p, r),
    ];
    final out = <_Surface>[floor];
    for (final (p, r) in boxes) {
      // its head must stay below the status bar, where iOS frosts everything over
      if (!p.standOn || r.width < 44 || r.top < _pad.top + size + 4 || r.top > floor.y - 30) continue;
      if (r.left < -2 || r.right > _screen.width + 2) continue;
      final inset = math.min(r.width * .5, size * .36);
      var free = [(r.left + inset, r.right - inset)];
      for (final (q, o) in boxes) {
        if (identical(q, p)) continue;
        // the card it sits in, or the same box twice (a button inside a tap area), is no obstacle
        if (o.left <= r.left + 1 && o.right >= r.right - 1 && o.top <= r.top + 1 && o.bottom >= r.bottom - 1) continue;
        final clear = q.solid ? size * .7 : 10.0;
        if (o.bottom <= r.top - clear || o.top >= r.top - 2) continue;
        final bl = o.left - size * .32, br = o.right + size * .32;
        free = [
          for (final (a, b) in free)
            if (br <= a || bl >= b) (a, b) else ...[if (bl > a) (a, bl), if (br < b) (br, b)],
        ];
      }
      if (free.isEmpty) continue;
      var best = free.first;
      for (final f in free) {
        if (f.$2 - f.$1 > best.$2 - best.$1) best = f;
      }
      out.add(_Surface(p, r.top, best.$1, best.$2, r.left, r.right));
    }
    return _surfCache = out;
  }

  _Surface? _surfaceFor(PetPerchState? p, _Surface floor) {
    if (p == null) return floor;
    for (final s in _surfaces(floor)) {
      if (identical(s.perch, p)) return s;
    }
    return null;
  }

  /// The first surface met when dropping from [y0] to [y1] at [x] (one-way platforms).
  static _Surface? _landing(List<_Surface> all, double x, double y0, double y1) {
    _Surface? best;
    for (final s in all) {
      if (!s.floor && (x < s.edgeL + 4 || x > s.edgeR - 4)) continue;
      if (y0 <= s.y + .5 && y1 >= s.y && (best == null || s.y < best.y)) best = s;
    }
    return best;
  }

  /// The surface right below a point (for the shadow).
  static double _groundBelow(List<_Surface> all, double x, double y) {
    var g = double.infinity;
    for (final s in all) {
      if (!s.floor && (x < s.edgeL || x > s.edgeR)) continue;
      if (s.y >= y - .5 && s.y < g) g = s.y;
    }
    return g;
  }

  static bool _reach(_Surface a, _Surface b) {
    final gap = math.max(0.0, math.max(b.left - a.right, a.left - b.right));
    return gap <= maxGap && a.y - b.y <= maxRise;
  }

  /// The shortest chain of jumps from [from] to [to] (not including [from]), or null.
  static List<_Surface>? _path(List<_Surface> all, _Surface from, _Surface to) {
    final start = all.indexWhere((s) => s.perch == from.perch);
    final goal = all.indexWhere((s) => s.perch == to.perch);
    if (start < 0 || goal < 0) return null;
    final prev = <int, int>{start: -1};
    final queue = [start];
    while (queue.isNotEmpty) {
      final i = queue.removeAt(0);
      if (i == goal) break;
      for (var j = 0; j < all.length; j++) {
        if (prev.containsKey(j) || !_reach(all[i], all[j])) continue;
        prev[j] = i;
        queue.add(j);
      }
    }
    if (!prev.containsKey(goal)) return null;
    final out = <_Surface>[];
    for (var i = goal; i != start; i = prev[i]!) {
      out.insert(0, all[i]);
    }
    return out;
  }

  // ---------------------------------------------------------------- effects

  void _puff(Offset at, {int n = 1, Color color = const Color(0xFFC9B79C)}) {
    for (var i = 0; i < n; i++) {
      _fx.add(_Particle(at + Offset(_between(-12, 12), _between(-2, 1)), Offset(_between(-30, 30), _between(-10, -3)), .4, color, 2, grow: 6));
    }
  }

  void _spray(Offset at, Color color, {int n = 6, double speed = 220, double up = 260, double r = 2.6}) {
    for (var i = 0; i < n; i++) {
      final a = _between(-math.pi, 0);
      _fx.add(_Particle(at, Offset(math.cos(a) * speed * _between(.4, 1), math.sin(a) * up * _between(.5, 1)), _between(.5, .8), color, r * _between(.7, 1.2), gravity: 900));
    }
  }

  void _sparkle(Offset at, {int n = 8}) {
    for (var i = 0; i < n; i++) {
      final a = _rand.nextDouble() * 2 * math.pi;
      _fx.add(_Particle(at, Offset(math.cos(a), math.sin(a)) * _between(40, 110), .6, i.isEven ? const Color(0xFFF5C443) : Colors.white, 4, star: true));
    }
  }

  // ---------------------------------------------------------------- decisions

  void _walk(double x, {bool run = false}) {
    _targetX = x;
    _run = run;
    _setMode(_Mode.walk);
  }

  /// Walks to the point on [here] closest to the next landing spot, to jump from there.
  void _walkToTakeoff(_Surface here, {bool run = false}) {
    final (_, landX) = _route.first;
    _walk(here.clampX(landX - (landX - _x).sign * 6), run: run);
  }

  bool _goTo(List<_Surface> all, _Surface here, _Surface goal, {bool run = false}) {
    final path = _path(all, here, goal);
    if (path == null || path.isEmpty) return false;
    _route
      ..clear()
      ..addAll([for (final s in path) (s.perch, _between(s.left, s.right))]);
    _walkToTakeoff(here, run: run);
    return true;
  }

  /// Somewhere to go next, anywhere on the screen: places that are far away and that it has not
  /// visited for a while are the most tempting, so over time it gets round every part of the page.
  _Surface _explore(List<_Surface> all, _Surface here, List<_Surface> others) {
    final h = _screen.height;
    double weight(_Surface s) {
      if (_path(all, here, s) == null) return 0;
      final far = 1 + 3 * ((s.y - here.y).abs() / h) + ((s.left + s.right) / 2 - _x).abs() / _screen.width;
      final since = _life - (_visited[s.perch] ?? -60);
      return far * (since / 40).clamp(.08, 1.0);
    }

    final ws = [for (final s in others) weight(s)];
    var total = ws.fold(0.0, (a, b) => a + b);
    if (total <= 0) return _any(others);
    var r = _rand.nextDouble() * total;
    for (var i = 0; i < others.length; i++) {
      r -= ws[i];
      if (r <= 0) return others[i];
    }
    return others.last;
  }

  /// Stopped on a surface: decide what to do next.
  void _decide(_Surface floor, _Surface here) {
    final all = _surfaces(floor);
    _run = false;
    _chasing = false;
    _toEdge = false;
    if (_ball != null) return _chaseBall(all, here);
    final wide = here.floor || here.edgeR - here.edgeL > 130;
    final roomL = _x - here.left, roomR = here.right - _x;
    final options = <(double, VoidCallback)>[
      (
        _justActed ? 4.0 : 2.2,
        () {
          final others = all.where((s) => s.perch != here.perch).toList();
          if (others.isEmpty || !_goTo(all, here, _explore(all, here, others))) {
            _walk(_between(here.left, here.right));
          }
        },
      ),
      (.4, () => _walk(_between(here.left, here.right))),
      if (here.floor)
        (
          .35,
          () {
            _say('Zoomies!');
            _walk(_x < (here.left + here.right) / 2 ? here.right : here.left, run: true);
          },
        ),
      if (wide) (.45, () => _startAct(_Act.eat, here)),
      (.4, () => _startAct(_Act.bark, here)),
      if (wide) (.35, () => _startAct(_Act.dig, here)),
      (
        .55,
        () {
          // a ball appears in front of it
          final side = roomR > roomL ? 1.0 : -1.0;
          _ball = _Ball(here.clampX(_x + side * 40), _y - 60)..vy = -100;
          _say(_species == 'cat' ? 'Yarn!' : 'Ball!');
          _setMode(_Mode.idle, .3);
        },
      ),
      (.45, () => _startAct(_Act.butterfly, here)),
      (.35, () => _startAct(_Act.sneeze, here)),
      (.25, () => _startAct(_Act.nap, here)),
      (.35, () => _startAct(_Act.shake, here)),
      (.3, () => _startAct(_Act.hiccup, here)),
      if (!here.floor)
        (
          .5,
          () {
            // walk right up to the edge, and peek over
            _dir = roomR > roomL ? 1 : -1;
            _toEdge = true;
            _walk(_dir > 0 ? here.edgeR - 8 : here.edgeL + 8);
          },
        ),
    ];
    _justActed = false;
    if (_demo) {
      final i = _demoStep++;
      return (i.isEven ? options.first : options[1 + (i ~/ 2) % (options.length - 1)]).$2();
    }
    var total = 0.0;
    for (final (w, _) in options) {
      total += w;
    }
    var r = _rand.nextDouble() * total;
    for (final (w, go) in options) {
      r -= w;
      if (r <= 0) return go();
    }
    options.last.$2();
  }

  void _chaseBall(List<_Surface> all, _Surface here) {
    final ball = _ball!;
    _dir = (ball.x - _x).abs() > 2 ? (ball.x - _x).sign : _dir;
    if (ball.air) return _setMode(_Mode.idle, .12); // watch it fly
    final floor = all.first;
    final bs = _surfaceFor(ball.on, floor);
    if (bs == null) return _setMode(_Mode.idle, .12);
    if (bs.perch == here.perch) {
      final spot = here.clampX(ball.x - (ball.x - _x).sign * 18);
      final there = (spot - _x).abs() < 2; // as close as it can get (the ball is past where it can stand)
      if ((ball.x - _x).abs() < 26 || (there && (ball.x - _x).abs() < 44)) return _startAct(_Act.nudge, here);
      if (there) {
        // out of reach at the very end: give up instead of running on the spot
        _endBall('Aww…');
        _setMode(_Mode.idle, .8);
        return;
      }
      _chasing = true;
      _walk(spot, run: true);
      return;
    }
    if (!_goTo(all, here, bs, run: true)) {
      _endBall('Aww…');
      _setMode(_Mode.idle, .8);
    }
  }

  void _endBall(String say) {
    final b = _ball;
    if (b == null) return;
    _sparkle(Offset(b.x, b.y - 6));
    _ball = null;
    _say(say);
    _heartT = 0;
  }

  void _startAct(_Act a, _Surface here) {
    _act = a;
    _sinceHello = 0;
    _actMark = -1;
    _kicked = false;
    switch (a) {
      case _Act.eat:
        final side = (_x - here.left) > (here.right - _x) ? -1.0 : 1.0;
        _dir = side;
        _bowlX = _x + side * _bowlAhead();
        _setMode(_Mode.act, 4);
      case _Act.bark:
        _setMode(_Mode.act, 1.8);
      case _Act.dig:
        _dir = (_x - here.left) > (here.right - _x) ? -1.0 : 1.0;
        _setMode(_Mode.act, 3.6);
      case _Act.nudge:
        _setMode(_Mode.act, .45);
      case _Act.butterfly:
        _fly = _Butterfly(Offset(_x < _screen.width / 2 ? _screen.width + 20 : -20, _y - 140));
        _setMode(_Mode.act, 6.5);
      case _Act.sneeze:
        _setMode(_Mode.act, 2.3);
      case _Act.nap:
        _say('Yaaawn…');
        _setMode(_Mode.act, 7.5);
      case _Act.shake:
        _setMode(_Mode.act, 1.7);
      case _Act.hiccup:
        _setMode(_Mode.act, 2.8);
      case _Act.wobble:
        _say('Whoa!');
        _setMode(_Mode.act, 2.4);
      case _Act.pet:
        _setMode(_Mode.act, 30); // until let go
      case _Act.happy:
        _say(_bark);
        _heartT = 0;
        _setMode(_Mode.act, .9);
    }
  }

  // ---------------------------------------------------------------- physics

  /// Jumps toward ([perch], [x]) along a gravity arc.
  void _launch(double toX, double toY) {
    final low = math.min(_y, toY);
    // as high as it needs, but its head stays below the status bar
    final apex = math.min(low - 4, math.max(_pad.top + size + 2, low - 28 - (toX - _x).abs() * .12));
    final up = math.sqrt(2 * gravity * math.max(1, _y - apex));
    final t = up / gravity + math.sqrt(2 * math.max(1.0, toY - apex) / gravity);
    _vx = (toX - _x) / t;
    _vy = -up;
    if ((toX - _x).abs() > 2) _dir = (toX - _x).sign;
    _on = null;
    _flail = false;
    _setMode(_Mode.air);
  }

  void _drop({bool flail = true}) {
    _on = null;
    _vx = 0;
    _vy = 0;
    _flail = flail;
    _route.clear();
    _setMode(_Mode.air);
  }

  void _tick(Duration now) {
    final dt = _lastTick == Duration.zero ? 0.0 : ((now - _lastTick).inMicroseconds / 1e6).clamp(0.0, .05);
    _lastTick = now;
    if (!mounted) return;
    final mq = MediaQuery.of(context);
    _screen = mq.size;
    _pad = mq.padding;
    if (_screen.isEmpty) return;
    final floor = _floor();

    if (!_placed) {
      _placed = true;
      _x = _between(floor.left, floor.right);
      _y = floor.y;
      _setMode(_Mode.idle, 1);
    }
    _life += dt;
    _modeTime += dt;
    _land = math.min(1, _land + dt / .5);
    _bubbleT += dt;
    _heartT += dt;
    _sinceHello += dt;
    _skid = math.max(0, _skid - dt);
    // a rigged avatar's legs ease into and out of the walk, and tuck up for a jump
    final legsTo = _mode == _Mode.walk && _skid <= 0 && _speed > 2 ? (_speed / (_run ? runSpeed : walkSpeed)).clamp(0.0, 1.0) : 0.0;
    _legs += (legsTo - _legs) * math.min(1, dt * 10);
    _tuck += ((_mode == _Mode.air ? (_flail ? .5 : 1.0) : 0.0) - _tuck) * math.min(1, dt * 12);
    // a sticker drawn side-on turns round to face the way it goes
    _flipX += (_flipTo - _flipX) * math.min(1, dt * 14);

    // effects
    for (var i = _fx.length - 1; i >= 0; i--) {
      final f = _fx[i];
      f.age += dt;
      if (f.age >= f.life) {
        _fx.removeAt(i);
        continue;
      }
      f.v += Offset(0, f.gravity * dt);
      f.p += f.v * dt;
    }

    final all = _surfaces(floor);
    _stepBall(dt, all, floor);
    _stepBone(dt, all);
    _stepButterfly(dt);

    switch (_mode) {
      case _Mode.held:
        break;
      case _Mode.air:
        _stepAir(dt, all, floor);
      default:
        final here = _surfaceFor(_on, floor);
        if (here == null) {
          _say('Whoa!');
          _drop();
        } else {
          _y = here.y;
          if (!_toEdge && !(_mode == _Mode.act && _act == _Act.wobble)) _x = here.clampX(_x);
          _stepGround(dt, all, floor, here);
        }
    }
    setState(() {});
  }

  void _stepAir(double dt, List<_Surface> all, _Surface floor) {
    final y0 = _y;
    _vy += gravity * dt;
    _x += _vx * dt;
    _y += _vy * dt;
    // walls and ceiling
    final minX = size * .5, maxX = _screen.width - size * .5;
    if (_x < minX || _x > maxX) {
      _x = _x.clamp(minX, maxX);
      _vx = -_vx * .35;
    }
    if (_y - size < _pad.top) {
      _y = _pad.top + size;
      _vy = math.max(_vy, 0);
    }
    if (_vy <= 0) return;
    // a planned hop lands only where it was aiming, passing in front of anything on the way down
    // (so it can hop off the front of a wide card); a fall or a throw lands on whatever is below
    final aim = !_flail && _route.isNotEmpty ? _surfaceFor(_route.first.$1, floor) : null;
    final s = _landing(aim != null && _y < aim.y + 30 ? [aim] : all, _x, y0, _y) ?? (_y >= floor.y ? floor : null);
    if (s == null) return;
    // landed
    final impact = _vy;
    _y = s.y;
    _on = s.perch;
    _visited[s.perch] = _life;
    _x = s.clampX(_x);
    _land = 0;
    _landHard = (impact / 1600).clamp(.35, 1.0);
    _puff(Offset(_x, _y), n: impact > 900 ? 5 : 3);
    if (_flail && impact > 1000) _say('Oof!');
    if (_vx.abs() > 260 && _flail) {
      _skid = .45;
      _targetX = s.clampX(_x + _vx * .22);
      _speed = _vx.abs();
      _dir = _vx.sign;
    }
    _vx = 0;
    _vy = 0;
    _flail = false;
    if (_route.isNotEmpty && _route.first.$1 == s.perch) {
      _route.removeAt(0);
    } else {
      _route.clear();
    }
    if (_route.isNotEmpty) {
      _walkToTakeoff(s, run: _ball != null);
    } else if (_skid > 0) {
      _walk(_targetX, run: true);
    } else {
      _setMode(_Mode.idle, _ball != null ? .15 : _between(.4, 1.0));
    }
  }

  void _stepGround(double dt, List<_Surface> all, _Surface floor, _Surface here) {
    if (LookTarget.idleFor.inSeconds >= 9 && _sinceHello > 16 && _mode == _Mode.idle && _ball == null) {
      _say(_any(_hello));
      _startAct(_Act.bark, here);
    }
    switch (_mode) {
      case _Mode.walk:
        if (_chasing) {
          final b = _ball;
          if (b == null || b.air || b.on != here.perch) {
            _chasing = false;
            _setMode(_Mode.idle, .1);
            return;
          }
          _targetX = here.clampX(b.x - (b.x - _x).sign * 18);
          if ((b.x - _x).abs() < 26) {
            _startAct(_Act.nudge, here);
            return;
          }
        }
        final d = _targetX - _x;
        final top = _run ? runSpeed : walkSpeed;
        final want = _skid > 0 ? 0.0 : math.min(top, d.abs() * 2.5 + 8);
        _speed += (want - _speed) * math.min(1, dt * (_skid > 0 ? 3 : (_run ? 6 : 4)));
        final step = math.min(d.abs(), _speed * dt);
        _x += d.sign * step;
        _phase += step / (_run ? 26 : 13);
        _gait += step / _stride; // a full stride (each paw once) covers this far
        if (d.abs() > 1 && _skid <= 0) _dir = d.sign;
        if (_run || _skid > 0) {
          if (_rand.nextDouble() < dt * (_skid > 0 ? 40 : 14)) _puff(Offset(_x - _dir * 16, _y));
        }
        if (d.abs() < 1 || (_skid > 0 && _speed < 10)) {
          _speed = 0;
          _skid = 0;
          if (_route.isNotEmpty) {
            _setMode(_Mode.crouch, crouchTime);
          } else if (_toEdge) {
            _toEdge = false;
            _startAct(_Act.wobble, here);
          } else if (_chasing) {
            _chasing = false;
            _setMode(_Mode.idle, .05);
          } else {
            _setMode(_Mode.idle, _between(.5, 1.3));
          }
        }
      case _Mode.crouch:
        if (_modeTime >= _modeFor) {
          final (perch, x) = _route.first;
          final s = _surfaceFor(perch, floor);
          if (s == null) {
            _route.clear();
            _setMode(_Mode.idle, .4);
          } else {
            _launch(s.clampX(x), s.y);
          }
        }
      case _Mode.idle:
        if (_modeTime >= _modeFor) _decide(floor, here);
      case _Mode.act:
        _stepAct(dt, here);
        if (_modeTime >= _modeFor) _finishAct(here);
      default:
        break;
    }
  }

  void _finishAct(_Surface here) {
    switch (_act) {
      case _Act.eat:
        _say('Yum!');
        _heartT = 0;
      case _Act.wobble:
        _x = here.clampX(_x);
      case _Act.butterfly:
        _fly = null;
      case _Act.nudge:
        _setMode(_Mode.idle, .25);
        return;
      default:
        break;
    }
    _justActed = true;
    _setMode(_Mode.idle, _between(.4, 1.0));
  }

  /// Fires once when [_modeTime] passes [at].
  bool _at(double at) {
    if (_actMark < at && _modeTime >= at) {
      _actMark = at;
      return true;
    }
    return false;
  }

  void _stepAct(double dt, _Surface here) {
    final t = _modeTime;
    final head = Offset(_x + _dir * 14, _y - size * .55);
    switch (_act) {
      case _Act.eat:
        if (_eatNod() > .8 && _rand.nextDouble() < dt * 6) {
          _spray(Offset(_bowlX, _y - 10), const Color(0xFF9A6A3A), n: 1, speed: 60, up: 120, r: 2);
        }
      case _Act.bark:
        if (_at(.3)) {
          if (_bubbleT > .8) _say(_bark); // keeps a greeting that is already showing
          HapticFeedback.lightImpact();
        }
        if (_at(1.0) && !_meows) HapticFeedback.lightImpact(); // a dog barks twice, a cat meows once
      case _Act.dig:
        if (t < 2.6 && _rand.nextDouble() < dt * 22) {
          _fx.add(
            _Particle(
              Offset(_x + _dir * 8, _y - 4),
              Offset(-_dir * _between(80, 200), -_between(150, 330)),
              .8,
              _any(const [Color(0xFF8A5A33), Color(0xFF6E4527), Color(0xFFA9774B)]),
              _between(2, 3.6),
              gravity: 1100,
            ),
          );
        }
        if (_at(2.6)) {
          _bone = _Bone(_x + _dir * 20, _y - 4, _dir * 40, -420);
          _say('A bone!');
          _sparkle(Offset(_x + _dir * 20, _y - 10), n: 6);
        }
      case _Act.nudge:
        final b = _ball;
        if (!_kicked && t >= .16 && b != null && !b.air && (b.x - _x).abs() < 46) {
          _kicked = true;
          b.vx = _dir * _between(170, 320);
          b.vy = -_between(90, 300);
          b.air = true;
          b.on = null;
          b.nudges++;
          if (_rand.nextDouble() < .35) _say(_bark);
        }
      case _Act.butterfly:
        final f = _fly;
        if (f != null && t > 4.8 && !f.leaving) {
          f.leaving = true;
          _say('?');
        }
        if (f != null && f.p.dx - _x != 0 && !f.leaving) _dir = (f.p.dx - _x).sign;
        if (_at(2.0) || _at(3.5)) _say(_species == 'cat' ? 'Mrrp!' : 'Snap!');
      case _Act.sneeze:
        if (_at(.1)) _say('Ah… ah…');
        if (_at(1.2)) {
          _say('ACHOO!');
          HapticFeedback.mediumImpact();
          for (var i = 0; i < 6; i++) {
            _fx.add(_Particle(head, Offset(_dir * _between(60, 160), _between(-60, 30)), .5, Colors.white.withValues(alpha: .9), 5, grow: 14));
          }
        }
        // recoil: a little hop backwards
        if (t > 1.2 && t < 1.45) _x = here.clampX(_x - _dir * 50 * dt);
      case _Act.nap:
        if (_at(1.5)) _bubble = null;
        if (_at(_modeFor - .35)) {
          // the snot bubble pops and wakes it up
          _sparkle(head + Offset(_dir * 6, 2), n: 6);
          _say('!');
          HapticFeedback.lightImpact();
        }
      case _Act.shake:
        if (t > .15 && t < 1.3 && _rand.nextDouble() < dt * 30) {
          final a = _rand.nextDouble() * 2 * math.pi;
          _fx.add(
            _Particle(Offset(_x, _y - size * .5) + Offset(math.cos(a), math.sin(a)) * 22, Offset(math.cos(a), math.sin(a) - .6) * _between(120, 220), .6, const Color(0xFF7EC8F2), 2.6, gravity: 800),
          );
        }
        if (_at(1.4)) _say(_species == 'cat' ? 'Hmph.' : 'Fresh!');
      case _Act.hiccup:
        for (final at in const [.3, 1.15, 2.0]) {
          if (_at(at)) _say('hic!');
        }
      case _Act.wobble:
        if (t > _modeFor - .6) _x -= _dir * 40 * dt; // steps back from the edge
      case _Act.pet:
        if (_rand.nextDouble() < dt * 3) _heartT = 0;
      case _Act.happy:
        break;
    }
  }

  void _stepBall(double dt, List<_Surface> all, _Surface floor) {
    final b = _ball;
    if (b == null) return;
    b.life += dt;
    if (b.air) {
      final y0 = b.y;
      b.vy += gravity * dt;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      if (b.x < 12 || b.x > _screen.width - 12) {
        b.x = b.x.clamp(12, _screen.width - 12);
        b.vx = -b.vx * .6;
      }
      if (b.vy > 0) {
        final s = _landing(all, b.x, y0, b.y) ?? (b.y >= floor.y ? floor : null);
        if (s != null) {
          b.y = s.y;
          if (b.vy > 220) {
            b.vy = -b.vy * .42; // bounce
          } else {
            b.vy = 0;
            b.air = false;
            b.on = s.perch;
          }
        }
      }
    } else {
      final s = _surfaceFor(b.on, floor);
      if (s == null) {
        b.air = true;
        b.on = null;
      } else {
        b.y = s.y;
        final f = 160 * dt;
        b.vx = b.vx.abs() <= f ? 0 : b.vx - b.vx.sign * f;
        b.x += b.vx * dt;
        if (!s.floor && (b.x < s.edgeL - 2 || b.x > s.edgeR + 2)) {
          b.air = true; // rolls off the edge
          b.on = null;
        }
        if (s.floor) b.x = b.x.clamp(12, _screen.width - 12);
      }
    }
    b.spin += b.vx * dt / 6;
    if (b.nudges >= 4 && !b.air && b.vx == 0) _endBall('Again!');
    if (b.life > 16) _endBall('Bye ball!');
  }

  void _stepBone(double dt, List<_Surface> all) {
    final b = _bone;
    if (b == null) return;
    b.t += dt;
    if (b.air) {
      final y0 = b.y;
      b.vy += gravity * dt;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      if (b.vy > 0) {
        final s = _landing(all, b.x, y0, b.y);
        if (s != null) {
          b.y = s.y;
          b.air = false;
        }
      }
    }
    if (b.t > 3.2) _bone = null;
  }

  void _stepButterfly(double dt) {
    final f = _fly;
    if (f == null) return;
    f.t += dt;
    if (f.leaving) {
      f.p += Offset(-_dir * 90 * dt, -160 * dt) + Offset(math.sin(f.t * 9) * 2, 0);
      if (f.p.dy < -30) _fly = null;
      return;
    }
    // flutters around just above its head, darting about
    final home = Offset(_x + math.sin(f.t * 1.3) * 46, _y - size - 30 + math.sin(f.t * 2.1) * 18);
    f.p += (home - f.p) * math.min(1, dt * 2.4) + Offset(math.sin(f.t * 11) * 1.2, math.cos(f.t * 13) * 1.2);
  }

  // ---------------------------------------------------------------- touch

  void _tapped() {
    if (_mode == _Mode.air || _mode == _Mode.held) return;
    final here = _surfaceFor(_on, _floor());
    if (here == null) return;
    _route.clear();
    HapticFeedback.lightImpact();
    _startAct(_Act.happy, here);
  }

  void _petStart() {
    if (_mode == _Mode.air || _mode == _Mode.held) return;
    final here = _surfaceFor(_on, _floor());
    if (here == null) return;
    _route.clear();
    _say('♥');
    _heartT = 0;
    HapticFeedback.selectionClick();
    _startAct(_Act.pet, here);
  }

  void _petEnd() {
    if (_mode == _Mode.act && _act == _Act.pet) {
      _justActed = true;
      _setMode(_Mode.idle, .6);
    }
  }

  void _dragStart(DragStartDetails d) {
    _route.clear();
    _chasing = false;
    _on = null;
    _say(_rand.nextBool() ? 'Wheee!' : 'Put me down!');
    HapticFeedback.selectionClick();
    _dragV = Offset.zero;
    _setMode(_Mode.held);
    _holdAt(d.globalPosition);
  }

  void _dragUpdate(DragUpdateDetails d) {
    _dragV = d.delta;
    _holdAt(d.globalPosition);
  }

  void _holdAt(Offset finger) {
    // held by the scruff, just above its head
    _x = finger.dx.clamp(size * .5, _screen.width - size * .5);
    _y = finger.dy + size * .62;
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    _vx = v.dx.clamp(-1100.0, 1100.0);
    _vy = v.dy.clamp(-1300.0, 1300.0);
    _flail = true;
    _setMode(_Mode.air);
  }

  // ---------------------------------------------------------------- drawing

  /// How the sticker is posed this frame: rotation, the point it turns round (in its box), squash,
  /// and how far it is lifted above where its feet are.
  /// How it stands this frame. [rot], [pivot], [sx], [sy] and [lift] move the whole picture (only
  /// off the ground: jumping, falling, held, and a landing squash, which keeps the paws down);
  /// [lean] (radians, + front down), [crouch] (picture pixels) and [nod] (head down, 0 .. 1) pose
  /// its body over its paws, which stay on the ground ([RigPainter]).
  ({double rot, Offset pivot, double sx, double sy, double lift, double lean, double crouch, double nod}) _pose() {
    const s = size;
    var rot = 0.0, sx = 1.0, sy = 1.0, lift = 0.0, lean = 0.0, crouch = 0.0, nod = 0.0;
    var pivot = const Offset(s / 2, s);
    final t = _modeTime;
    switch (_mode) {
      case _Mode.walk:
        if (_skid > 0) {
          // skidding to a stop, leaning back
          rot = -_dir * .22;
          pivot = Offset(s / 2 - _dir * s * .3, s);
          break;
        }
        final pace = (_speed / (_run ? runSpeed : walkSpeed)).clamp(0.0, 1.0);
        if (_species == 'rabbit') {
          // bunny hops
          final k = (_phase / 2) % 1;
          lift = math.sin(math.pi * k) * (_run ? 7 : 11) * pace;
          rot = _dir * (_run ? .1 : .04) * pace;
          final land = k < .15 ? 1 - k / .15 : 0.0;
          sx += .08 * land * pace;
          sy -= .08 * land * pace - .04 * math.sin(math.pi * k) * pace;
        } else if (_run) {
          // trotting: diagonal pairs of legs swing together (RigPainter), the body bounds and leans in
          final g = math.sin(_gait * 2 * math.pi);
          lift = g.abs() * 4.5 * pace;
          rot = _dir * .07 * pace + g * .03 * pace;
          sy += .03 * g * pace;
          sx -= .02 * g * pace;
        } else {
          // walking: the legs step one after the other (RigPainter), so the body only bobs a
          // little on each step and leans into the walk
          final w = math.sin(_gait * 4 * math.pi);
          lift = w.abs() * .9 * pace;
          rot = _dir * .015 * pace + math.sin(_gait * 2 * math.pi) * .008 * pace;
          sy += .012 * w.abs() * pace;
        }
      case _Mode.idle:
        // breathing, and shifting its weight a little
        crouch = 3 * (1 + math.sin(_life * math.pi * 1.3)) / 2;
        lean = math.sin(_life * 1.1) * .03;
      case _Mode.crouch:
        // gets down on its haunches to jump: the legs bend, the paws stay
        final c = Curves.easeOut.transform((t / crouchTime).clamp(0.0, 1.0));
        crouch = 36 * c;
        lean = -.05 * c;
      case _Mode.air:
        if (_flail) {
          rot = (_vx / 900).clamp(-.6, .6) + math.sin(_life * 18) * .12;
          pivot = const Offset(s / 2, s / 2);
          sx += math.sin(_life * 22) * .04;
        } else {
          final st = (_vy.abs() / 5000).clamp(0.0, .12);
          sy += st;
          sx -= st * .6;
          rot = _dir * (_vy < 0 ? -.14 : .18);
          pivot = const Offset(s / 2, s / 2);
          if (_species == 'rabbit' && _vy < 0) rot = _dir * -.2;
        }
      case _Mode.held:
        // dangling, swinging with the finger's movement
        _swing += ((-_dragV.dx / 25).clamp(-.6, .6) - _swing) * .2;
        rot = _swing + math.sin(_life * 5) * .08;
        pivot = const Offset(s / 2, 0);
        sy += .06;
        sx -= .03;
      case _Mode.act:
        final k = (t / _modeFor).clamp(0.0, 1.0);
        final env = k < .1 ? k / .1 : (k > .9 ? (1 - k) / .1 : 1.0);
        switch (_act) {
          case _Act.eat:
            nod = _eatNod();
            if (_sticker?.rig?.neck == null) {
              // a companion without a neck tips its nose in
              final m = (math.sin(t * 12) + 1) / 2;
              rot = _dir * (.24 + .07 * m) * env;
              pivot = Offset(s / 2 + _dir * s * .3, s);
              sy -= (.05 + .04 * m) * env;
            }
          case _Act.bark when _meows: // a cat meows: it just lifts its front a little, once, no lunging
            final m = t < .15 || t > 1.2 ? 0.0 : math.sin(math.pi * (t - .15) / 1.05);
            lean = -.04 * m;
          case _Act.bark: // braces, then pushes forward on each woof (front paws stay down)
            double kick(double at) => t < at - .22 || t > at + .3 ? 0 : (t < at ? -(t - (at - .22)) / .22 : 1 - (t - at) / .3);
            final b = kick(.3) + kick(1.0);
            lean = b > 0 ? .1 * b : .05 * b;
            crouch = 10 * b.abs();
          case _Act.dig: // leans in over the ground, paws going like mad
            lean = (.16 + math.sin(t * 40) * .02) * env;
            crouch = 8 * env;
            if (t > 2.6) lean = math.sin(t * 16) * .06 * env; // happy wiggle
          case _Act.nudge: // pushes the ball, leaning in
            lean = .18 * math.sin(math.pi * k);
          case _Act.butterfly: // watching it, then leaping to snap at it
            final f = _fly;
            if (f != null) lean = -(((f.p.dy - (_y - size)) / -260).clamp(0.0, 1.0)) * .12; // rears back to look up
            for (final at in const [2.0, 3.5]) {
              if (t >= at - .15 && t < at + .55) {
                final j = ((t - at + .15) / .7).clamp(0.0, 1.0);
                lift = math.sin(math.pi * j) * 62;
                sy += .1 * math.sin(math.pi * j);
                sx -= .06 * math.sin(math.pi * j);
                rot = _dir * -.12 * math.sin(math.pi * j);
                lean = 0;
              }
            }
          case _Act.sneeze:
            if (t < 1.2) {
              final a = Curves.easeIn.transform(t / 1.2);
              lean = -.08 * a; // head goes back...
            } else if (t < 1.45) {
              final a = math.sin(math.pi * (t - 1.2) / .25);
              lean = .16 * a; // ...achoo
              crouch = 10 * a;
            } else {
              lean = math.sin((t - 1.45) * 30) * .05 * math.max(0, 1 - (t - 1.45) / .8);
            }
          case _Act.nap: // lies down and sleeps, breathing slowly
            final b = math.sin(t * 2.2);
            sy -= (.12 - .02 * b) * env;
            sx += (.06 + .01 * b) * env;
            if (k > .95) lift = math.sin(math.pi * (k - .95) / .05) * 18; // startled awake
          case _Act.shake: // shakes itself dry
            final a = math.sin(t * 40) * math.sin(math.pi * math.min(1, t / 1.3));
            lean = a * .07;
            crouch = 6 * a.abs();
            sx += a.abs() * .05;
          case _Act.hiccup: // a little jolt on each hic, paws staying down
            for (final at in const [.3, 1.15, 2.0]) {
              if (t >= at && t < at + .3) {
                final j = math.sin(math.pi * (t - at) / .3);
                lean = -.07 * j;
                crouch = -4 * j;
                sy += .03 * j;
              }
            }
          case _Act.wobble: // front paws at the edge, windmilling
            final w = math.sin(t * 9);
            lean = (.16 + .08 * w) * env;
          case _Act.pet: // leans happily into your hand
            lean = math.sin(t * 2.4) * .05;
            crouch = 6;
          case _Act.happy:
            final j = math.min(1.0, t / .6);
            lift = math.sin(math.pi * j) * 30;
            sy += .1 * math.sin(math.pi * j);
            sx -= .06 * math.sin(math.pi * j);
            rot = math.sin(t * 14) * .08;
        }
    }
    if (_land < 1) {
      // squash on landing, then a little wobble
      final w = math.sin(_land * math.pi * 2.5) * math.exp(-_land * 4) * _landHard;
      sx += .22 * w;
      sy -= .25 * w;
    }
    return (rot: rot, pivot: pivot, sx: sx, sy: sy, lift: lift, lean: lean, crouch: crouch, nod: nod);
  }

  /// -1, 1 (or on the way between, while turning): mirror the companion so it faces the way it is
  /// going.
  double get _flipTo => (_sticker?.rig?.facing ?? 1) * _dir;

  /// How far its head is down in the bowl while it eats (0 up .. 1 down, [RigPainter.nod]), like a
  /// dog: a quick sniff at the bowl, then down into it, taking bites (the head dips with each
  /// mouthful), lifting its head once halfway to chew (the jaw going), back down, and up at the end.
  bool get _eating => _mode == _Mode.act && _act == _Act.eat;

  double _eatNod() {
    if (_mode != _Mode.act || _act != _Act.eat) return 0;
    final t = _modeTime, d = _modeFor;
    double ease(double x) => Curves.easeInOut.transform(x.clamp(0.0, 1.0));
    // sniff (down a little and back), then all the way down
    final sniff = t < .5 ? .38 * math.sin(math.pi * t / .5) : 0.0;
    final down = math.max(sniff, ease((t - .45) / .55));
    final up = ease((d - t) / .6);
    // a bite every ~0.45 s: the head pushes in, then eases back a little
    final bite = 1 - .1 * math.pow(math.sin(math.pi * (t * 2.2 % 1)), 2);
    // halfway: lifts its head to chew, then goes back for more
    final lift = t > 1.9 && t < 2.8 ? math.sin(math.pi * (t - 1.9) / .9) : 0.0;
    final chew = lift * .03 * math.sin(t * 50);
    return (down * up * bite * (1 - .6 * lift) + chew).clamp(0.0, 1.0);
  }

  /// How far ahead of its middle the bowl goes, so the mouth reaches it with the head down.
  double _bowlAhead() {
    final rig = _sticker?.rig, neck = rig?.neck;
    if (rig == null || neck == null) return 34;
    final f = rig.facing == 0 ? 1 : rig.facing;
    return (f * (neck.bowl(f).dx - rig.size / 2) + 16) * size / rig.size;
  }

  /// The companion: its pieces, posed for this frame (see [RigPainter]), mirrored to face the way
  /// it goes.
  Widget _body(PetSticker s, ui.Image art, ({double rot, Offset pivot, double sx, double sy, double lift, double lean, double crouch, double nod}) pose) {
    final flip = _flipX.abs() < .04 ? .04 * (_flipX < 0 ? -1 : 1) : _flipX;
    final rig = s.rig!;
    final Widget rigged = CustomPaint(
      size: const Size(size, size),
      painter: RigPainter(
        rig: rig,
        image: art,
        facing: rig.facing,
        gait: _gait,
        stride: _stride / (size / rig.size), // as far as one stride moves it (see _gait)
        step: _legs,
        run: _run,
        tuck: _tuck,
        wag: _eating ? math.sin(_life * math.pi * 2 * 3) * .22 : math.sin(_life * math.pi * 2 * (_run ? 3 : 2)) * (.1 + .08 * (1 - _legs)),
        nod: pose.nod,
        lean: pose.lean,
        crouch: pose.crouch,
      ),
    );
    return flip == 1 ? rigged : Transform.scale(scaleX: flip, scaleY: 1, child: rigged);
  }

  // its pieces were downloaded and read: show it
  void _loadArt(PetSticker s) {
    RigArt.load(s).then((art) {
      if (art != null && mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pet = app.signedIn ? app.pets.active : null;
    final on = pet != null && app.account.companion;
    final s = on ? companionFor(app.account.companionId, photoPath: pet.photoPath, species: pet.species) : null;
    _sticker = s;
    _species = s?.species ?? 'dog';
    // it comes out once its pieces are on the phone (downloaded the first time it is shown)
    final art = s == null ? null : RigArt.of(s);
    if (s != null && art == null) _loadArt(s);
    final mq = MediaQuery.of(context);
    // Shown even when the phone asks for less motion (e.g. Android's animation scales set to off):
    // the companion is off unless the owner turns it on, so turning it on is asking for it.
    final hidden = art == null || mq.viewInsets.bottom > 0 || NoRoamingPet.count.value > 0;
    if (hidden && _ticker.isActive) _ticker.stop();
    if (!hidden && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
    if (hidden || !_placed) return const SizedBox.shrink();

    final pose = _pose();
    final floor = _floor();
    final ground = _mode == _Mode.held ? double.infinity : _groundBelow(_surfaces(floor), _x, _y - 1);
    final height = (ground == double.infinity ? 200 : ground - _y) + pose.lift;
    final shadow = ground == double.infinity ? 0.0 : (1 - height / 160).clamp(.25, 1.0);
    final top = _y - size - pose.lift + 2;

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _FxPainter(this, front: false, shadowY: ground, shadow: shadow),
            ),
          ),
        ),
        Positioned(
          left: _x - size / 2,
          top: top,
          width: size,
          height: size,
          child: Semantics(
            label: '${stickerIdOf(upgradeStickerPath(pet!.photoPath)) == s!.id ? pet.name : '${s.label} companion'}. Tap to play, hold to pet, drag to pick up.',
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _tapped,
              onLongPressStart: (_) => _petStart(),
              onLongPressEnd: (_) => _petEnd(),
              onPanStart: _dragStart,
              onPanUpdate: _dragUpdate,
              onPanEnd: _dragEnd,
              child: Transform(
                alignment: Alignment.topLeft,
                origin: pose.pivot,
                transform: Matrix4.rotationZ(pose.rot)..scaleByDouble(pose.sx, pose.sy, 1, 1),
                child: _body(s, art, pose),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _FxPainter(this, front: true, petTop: top)),
          ),
        ),
      ],
    );
  }
}

/// Draws everything around the pet: its shadow, the bowl, ball, bone and butterfly, dust, crumbs,
/// dirt, water drops, hearts, Zzz and the snot bubble, bark lines and speech bubbles.
class _FxPainter extends CustomPainter {
  _FxPainter(this.s, {required this.front, this.shadowY = double.infinity, this.shadow = 0, this.petTop = 0});
  final _RoamingPetState s;
  final bool front;
  final double shadowY, shadow, petTop;

  static const _ink = Color(0xFF2A2118);
  static final Map<String, TextPainter> _texts = {};

  TextPainter _text(String t, double size, {FontWeight w = FontWeight.w700, Color c = _ink}) {
    final key = '$t|$size|${w.value}|${c.toARGB32()}';
    return _texts.putIfAbsent(key, () {
      if (_texts.length > 80) _texts.clear();
      return TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(fontSize: size, fontWeight: w, color: c, height: 1.1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  static Path _heart(Offset c, double r) => Path()
    ..moveTo(c.dx, c.dy + r)
    ..cubicTo(c.dx - r * 1.6, c.dy - r * .2, c.dx - r * .7, c.dy - r * 1.3, c.dx, c.dy - r * .45)
    ..cubicTo(c.dx + r * .7, c.dy - r * 1.3, c.dx + r * 1.6, c.dy - r * .2, c.dx, c.dy + r);

  static Path _star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * .45;
      final pt = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) => front ? _front(canvas) : _back(canvas);

  void _back(Canvas canvas) {
    final x = s._x;
    // shadow
    if (shadow > 0 && shadowY.isFinite) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, shadowY - 1), width: 46 * shadow, height: 8 * shadow), Paint()..color = Colors.black.withValues(alpha: .15 * shadow));
    }
    // bowl
    if (s._mode == _Mode.act && s._act == _Act.eat) {
      final t = s._modeTime, d = s._modeFor;
      final k = (math.min(1.0, t / .3) * math.min(1.0, (d - t) / .3)).clamp(0.0, 1.0);
      _bowl(canvas, Offset(s._bowlX, s._y), k, 1 - (t / d).clamp(0.0, 1.0), food: true);
    }
    // ball
    final b = s._ball;
    if (b != null) _ballPaint(canvas, Offset(b.x, b.y - 6.5), b.spin);
    // bone
    final bone = s._bone;
    if (bone != null) {
      final fade = (1 - (bone.t - 2.6) / .6).clamp(0.0, 1.0);
      _bonePaint(canvas, Offset(bone.x, bone.y - 4), bone.air ? bone.t * 9 : 0, fade);
    }
    // dust behind the pet
    for (final f in s._fx) {
      if (f.gravity != 0 || f.star) continue;
      final k = f.age / f.life;
      canvas.drawCircle(f.p, f.r + f.grow * k, Paint()..color = f.color.withValues(alpha: f.color.a * .28 * (1 - k) * (1 - k)));
    }
  }

  void _front(Canvas canvas) {
    final x = s._x, t = s._modeTime;
    final dir = s._dir;
    final headY = petTop + 6;
    // the bowl in front of its snout (the food is behind, see _back)
    if (s._mode == _Mode.act && s._act == _Act.eat) {
      final d = s._modeFor;
      final k = (math.min(1.0, t / .3) * math.min(1.0, (d - t) / .3)).clamp(0.0, 1.0);
      _bowl(canvas, Offset(s._bowlX, s._y), k, 0, food: false);
    }
    // crumbs, dirt, water, sparkles
    for (final f in s._fx) {
      if (f.gravity == 0 && !f.star) continue;
      final k = f.age / f.life;
      final paint = Paint()..color = f.color.withValues(alpha: f.color.a * (1 - k * k));
      if (f.star) {
        canvas.drawPath(_star(f.p, f.r * (1 - k * .5)), paint);
      } else {
        canvas.drawCircle(f.p, f.r, paint);
      }
    }
    final acting = s._mode == _Mode.act;
    // bark lines
    if (acting && s._act == _Act.bark && !s._meows) {
      for (final at in const [.3, 1.0]) {
        if (t >= at && t < at + .45) {
          final k = (t - at) / .45;
          final c = Offset(x + dir * (30 + k * 10), headY + 18);
          final p = Paint()
            ..color = _ink.withValues(alpha: .7 * (1 - k))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round;
          for (var i = 0; i < 3; i++) {
            final r = 6.0 + i * 5 + k * 6;
            canvas.drawArc(Rect.fromCircle(center: c, radius: r), dir > 0 ? -.6 : math.pi - .6, 1.2, false, p);
          }
        }
      }
    }
    // nap: Zzz and a snot bubble that grows and shrinks
    if (acting && s._act == _Act.nap && t > 1.4 && t < s._modeFor - .35) {
      for (var i = 0; i < 3; i++) {
        final z = (t * .55 + i / 3) % 1;
        final tp = _text(
          'z',
          11 + z * 9,
          w: FontWeight.w800,
          c: _ink.withValues(alpha: .55 * math.sin(math.pi * z)),
        );
        tp.paint(canvas, Offset(x - dir * 10 + z * 18 * -dir, headY - 6 - z * 30));
      }
      final r = 4 + 5 * (math.sin(t * 2.2) + 1) / 2 + math.min(3.0, (t - 1.4) * .6);
      final c = Offset(x + dir * 14, headY + 26);
      canvas.drawCircle(c, r, Paint()..color = const Color(0x66A8DDF5));
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = const Color(0x99FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.drawCircle(c + Offset(-r * .35, -r * .35), r * .25, Paint()..color = const Color(0xCCFFFFFF));
    }
    // butterfly
    final f = s._fly;
    if (f != null) _butterfly(canvas, f.p, f.t);
    // hearts
    final h = s._heartT;
    if (h < 1.6) {
      for (final (i, dx) in const [(0, -14.0), (1, 12.0), (2, -2.0)]) {
        final k = (h - i * .22) / 1.1;
        if (k <= 0 || k >= 1) continue;
        final c = Offset(x + dx + math.sin(k * 8) * 4, headY - k * 46);
        canvas.drawPath(_heart(c, 6.5 - i * .8), Paint()..color = const Color(0xFFF0607E).withValues(alpha: 1 - k));
      }
    }
    // speech bubble
    final text = s._bubble;
    if (text != null && s._bubbleT < 2.2) {
      final bt = s._bubbleT;
      final scale = Curves.easeOutBack.transform((bt / .22).clamp(0.0, 1.0)) * (bt > 1.9 ? (2.2 - bt) / .3 : 1);
      if (scale > 0) {
        final tp = _text(text, text.length <= 2 ? 15 : 12.5);
        final w = tp.width + 20, hh = tp.height + 10;
        // above its head, or beside it when it is up by the top of the screen
        final above = petTop - 4 >= s._pad.top + hh + 6;
        final toward = x < s._screen.width / 2 ? 1.0 : -1.0;
        final cx = (above ? x : x + toward * (36 + w / 2)).clamp(w / 2 + 4, s._screen.width - w / 2 - 4);
        final bottom = above ? petTop - 4 : petTop + 26 + hh / 2;
        canvas.save();
        canvas.translate(cx, bottom);
        canvas.scale(scale);
        final r = RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2, -hh, w, hh), const Radius.circular(14));
        canvas.drawRRect(r.shift(const Offset(0, 2)), Paint()..color = const Color(0x22000000));
        canvas.drawRRect(r, Paint()..color = Colors.white);
        final e = -toward * w / 2;
        final tail = above
            ? (Path()
                ..moveTo((x - cx) - 5, -1)
                ..lineTo((x - cx), 6)
                ..lineTo((x - cx) + 5, -1)
                ..close())
            : (Path()
                ..moveTo(e + toward, -hh / 2 - 5)
                ..lineTo(e - toward * 6, -hh / 2)
                ..lineTo(e + toward, -hh / 2 + 5)
                ..close());
        canvas.drawPath(tail, Paint()..color = Colors.white);
        tp.paint(canvas, Offset(-tp.width / 2, -hh + 5));
        canvas.restore();
      }
    }
  }

  /// The food bowl: the kibble ([food], drawn behind the pet) or the bowl itself (drawn in front,
  /// so its snout goes down into it).
  void _bowl(Canvas canvas, Offset feet, double k, double full, {required bool food}) {
    if (k <= 0) return;
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    canvas.scale(.6 + .4 * k);
    final w = 32.0, h = 15.0;
    if (food) {
      final kib = Paint()..color = const Color(0xFF9A6A3A).withValues(alpha: k);
      final n = (6 * full).ceil();
      for (var i = 0; i < n; i++) {
        canvas.drawCircle(Offset(-w * .25 + i * w * .1, -h * .62 - (i.isEven ? 1.6 : 0)), 2.8, kib);
      }
      canvas.restore();
      return;
    }
    final bowl = Path()
      ..moveTo(-w / 2, -h * .62)
      ..lineTo(w / 2, -h * .62)
      ..lineTo(w * .34, 0)
      ..lineTo(-w * .34, 0)
      ..close();
    canvas.drawPath(bowl, Paint()..color = const Color(0xFFE2504A).withValues(alpha: k));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2 - 1, -h * .7, w + 2, 3.4), const Radius.circular(2)), Paint()..color = const Color(0xFFC23D38).withValues(alpha: k));
    canvas.restore();
  }

  void _ballPaint(Canvas canvas, Offset c, double spin) {
    const r = 6.5;
    final cat = s._species == 'cat';
    canvas.drawCircle(c, r, Paint()..color = cat ? const Color(0xFFE2504A) : const Color(0xFFD4E157));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin);
    final seam = Paint()
      ..color = cat ? const Color(0xFFFFB3AE) : Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    if (cat) {
      for (var i = -1; i <= 1; i++) {
        canvas.drawArc(Rect.fromCircle(center: Offset(i * 3.0, 0), radius: r * .9), -1, 2, false, seam);
      }
    } else {
      canvas.drawArc(Rect.fromCircle(center: const Offset(-r, 0), radius: r * .8), -1, 2, false, seam);
      canvas.drawArc(Rect.fromCircle(center: const Offset(r, 0), radius: r * .8), math.pi - 1, 2, false, seam);
    }
    canvas.restore();
    canvas.drawCircle(c + const Offset(-2, -2.2), 1.8, Paint()..color = Colors.white.withValues(alpha: .6));
  }

  void _bonePaint(Canvas canvas, Offset c, double rot, double fade) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rot);
    final fill = Paint()..color = const Color(0xFFFFF5E1).withValues(alpha: fade);
    final line = Paint()
      ..color = const Color(0xFFB09A7A).withValues(alpha: fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final p = Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-8, -2.4, 16, 4.8), const Radius.circular(2)));
    for (final e in const [Offset(-9, -2.6), Offset(-9, 2.6), Offset(9, -2.6), Offset(9, 2.6)]) {
      p.addOval(Rect.fromCircle(center: e, radius: 3.2));
    }
    canvas.drawPath(p, line);
    canvas.drawPath(p, fill);
    canvas.restore();
  }

  void _butterfly(Canvas canvas, Offset c, double t) {
    final flap = (math.sin(t * 22)).abs() * .8 + .2;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(math.sin(t * 3) * .2);
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side * flap, 1);
      canvas.drawOval(const Rect.fromLTWH(0, -9, 10, 9), Paint()..color = const Color(0xFFB98BF0));
      canvas.drawOval(const Rect.fromLTWH(0, -1, 7, 7), Paint()..color = const Color(0xFFF59CC8));
      canvas.drawCircle(const Offset(5, -5), 1.6, Paint()..color = Colors.white.withValues(alpha: .8));
      canvas.restore();
    }
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-1.2, -8, 2.4, 13), const Radius.circular(1.2)), Paint()..color = const Color(0xFF3A2A40));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FxPainter old) => true;
}
