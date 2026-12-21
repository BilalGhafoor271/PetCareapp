import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'bill_explainer.dart';

/// The small trained bill model. It runs fully on the phone, on the text the phone's reader found.
///
/// Two tiny networks, trained on thousands of made-up bill photos (tool/bill_model/):
///  1. same row: are two pieces of text on the same printed row? (fixes prices paired with the
///     wrong name on tilted, bent or handwritten bills)
///  2. row type: is a row with a price an item, discount, subtotal, tax, total, payment or other?
///
/// The features here must match tool/bill_model/features.py exactly; test/bill_model_test.dart
/// checks both give the same numbers. Change both together.
class BillModel {
  BillModel._(this._pair, this._mu, this._sd, this._role, this.roles);

  final List<_Layer> _pair, _role;
  final Float32List _mu, _sd;
  final List<String> roles;

  static BillModel fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    Float32List f(String b64) => Uint8List.fromList(base64Decode(b64)).buffer.asFloat32List();
    final p = j['pair'] as Map<String, dynamic>;
    final ps = (j['pair_shape'] as List).cast<int>();
    final r = j['role'] as Map<String, dynamic>;
    final rs = (j['role_shape'] as List).cast<int>();
    return BillModel._(
      [
        _Layer(f(p['w1'] as String), f(p['b1'] as String), ps[0], ps[1], true),
        _Layer(f(p['w2'] as String), f(p['b2'] as String), ps[1], ps[2], true),
        _Layer(f(p['w3'] as String), f(p['b3'] as String), ps[2], 1, false),
      ],
      f(p['mu'] as String),
      f(p['sd'] as String),
      [
        _Layer(f(r['w1'] as String), f(r['b1'] as String), rs[0], rs[1], true),
        _Layer(f(r['w2'] as String), f(r['b2'] as String), rs[1], rs[2], false),
      ],
      (j['roles'] as List).cast<String>(),
    );
  }

  double pairProb(List<double> x) {
    var v = [for (var i = 0; i < x.length; i++) (x[i] - _mu[i]) / _sd[i]];
    for (final l in _pair) {
      v = l.apply(v);
    }
    return 1 / (1 + math.exp(-v[0]));
  }

  List<double> roleProbs(Map<int, double> sparse) {
    var v = _role.first.applySparse(sparse);
    v = _role[1].apply(v);
    final mx = v.reduce(math.max);
    final e = [for (final z in v) math.exp(z - mx)];
    final s = e.reduce((a, b) => a + b);
    return [for (final z in e) z / s];
  }

  /// Rows of the bill (text joined left to right) and the type of each row (null when it has no price).
  ({List<String> rows, List<String?> types}) read(List<OcrLine> lines) {
    final outRows = <String>[], outTypes = <String?>[];
    for (final page in BillFeatures.prepare(lines)) {
      final cands = BillFeatures.pairCandidates(page.pieces, page.mh);
      final probs = <(int, int), double>{};
      for (final (a, b) in cands) {
        probs[(a.i, b.i)] = pairProb(BillFeatures.pairFeatures(a, b, page));
      }
      final rows = BillFeatures.groupRows(page, (a, b) => probs[(a.i, b.i)] ?? 0);
      final ams = [for (final r in rows) BillFeatures.rowAmounts(r)];
      for (var k = 0; k < rows.length; k++) {
        outRows.add(BillFeatures.rowText(rows[k]));
        if (ams[k].isEmpty) {
          outTypes.add(null);
          continue;
        }
        final p = roleProbs(BillFeatures.roleFeatures(rows, k, page.mh, ams));
        var best = 0;
        for (var c = 1; c < p.length; c++) {
          if (p[c] > p[best]) best = c;
        }
        outTypes.add(roles[best]);
      }
    }
    return (rows: outRows, types: outTypes);
  }
}

class _Layer {
  _Layer(this.w, this.b, this.inN, this.outN, this.relu);
  final Float32List w, b;
  final int inN, outN;
  final bool relu;

  List<double> apply(List<double> x) {
    final out = List<double>.generate(outN, (j) => b[j].toDouble());
    for (var i = 0; i < inN; i++) {
      final xi = x[i];
      if (xi == 0) continue;
      final row = i * outN;
      for (var j = 0; j < outN; j++) {
        out[j] += xi * w[row + j];
      }
    }
    if (relu) {
      for (var j = 0; j < outN; j++) {
        if (out[j] < 0) out[j] = 0;
      }
    }
    return out;
  }

  List<double> applySparse(Map<int, double> x) {
    final out = List<double>.generate(outN, (j) => b[j].toDouble());
    x.forEach((i, xi) {
      final row = i * outN;
      for (var j = 0; j < outN; j++) {
        out[j] += xi * w[row + j];
      }
    });
    if (relu) {
      for (var j = 0; j < outN; j++) {
        if (out[j] < 0) out[j] = 0;
      }
    }
    return out;
  }
}

/// One piece of text the reader found, with its straightened position.
class BillPiece {
  BillPiece(OcrLine l, this.i)
    : text = l.text.trim(),
      x = l.x,
      y = l.y,
      w = l.w,
      h = l.h,
      a = l.angle,
      ar = l.aspect,
      page = l.page {
    cx = (x + w / 2) * ar;
    cy = y + h / 2;
    money = BillFeatures.amounts(text).isNotEmpty;
    nlet = BillFeatures.letters(text);
  }
  final String text;
  final double x, y, w, h, a, ar;
  final int page, i;
  late final double cx, cy;
  late final bool money;
  late final int nlet;
  double rx = 0, ry = 0;
}

class BillPage {
  BillPage(this.pieces, this.mh, this.skew);
  final List<BillPiece> pieces;
  final double mh, skew;
  Map<int, List<double>>? _left, _right;
}

/// Feature code, the same as tool/bill_model/features.py.
class BillFeatures {
  BillFeatures._();

  static final moneyRe = RegExp(
    r'(\(|-|–|−)?\s*(?:[£$€₹]|rs\.?|aed|usd|s\$|sgd|pkr|inr|gbp|eur)?\s*'
    r'([0-9]{1,3}(?:\.[0-9]{3})+,[0-9]{2}|[0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{2})?|[0-9]+[.,][0-9]{2})(?![0-9%])\)?(\s*cr(?![A-Za-z0-9_]))?'
    r'|(?:[£$€₹]|rs\.?)\s*([0-9]+)(?![0-9.,%])',
    caseSensitive: false,
  );
  static final dateRe = RegExp(
    r'(?<![A-Za-z0-9_])([0-9]{1,2}[./-][0-9]{1,2}[./-][0-9]{2,4}|[0-9]{4}-[0-9]{2}-[0-9]{2})(?![A-Za-z0-9_])',
  );
  static final _letterRe = RegExp(r'[A-Za-z]');
  static final _wordRe = RegExp(r'[a-z]+|0+');

  static int letters(String s) => _letterRe.allMatches(s).length;

  static double _parse(String s) {
    var t = s;
    if (RegExp(r'^[0-9]{1,3}(\.[0-9]{3})+,[0-9]{2}$').hasMatch(t)) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^[0-9]+,[0-9]{2}$').hasMatch(t)) {
      t = t.replaceAll(',', '.');
    } else {
      t = t.replaceAll(',', '');
    }
    return double.tryParse(t) ?? 0;
  }

  static List<double> amounts(String s) {
    final clean = s.replaceAll(dateRe, ' ');
    return [
      for (final m in moneyRe.allMatches(clean))
        if (m.group(2) != null)
          _parse(m.group(2)!) * ((m.group(1) != null || m.group(3) != null) ? -1 : 1)
        else if (m.group(4) != null)
          double.parse(m.group(4)!),
    ];
  }

  static String wordsOnly(String s) =>
      s.replaceAll(dateRe, ' ').replaceAll(moneyRe, ' ').toLowerCase().replaceAll(RegExp(r'[0-9]'), '0');

  static int fnv(String s) {
    var h = 0x811C9DC5;
    for (final b in utf8.encode(s)) {
      h ^= b;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h;
  }

  static double median(List<double> v) {
    if (v.isEmpty) return 0;
    final s = [...v]..sort();
    return s[s.length ~/ 2];
  }

  static double pageSkew(List<BillPiece> ps, double mh) {
    var tilts = [
      for (final p in ps)
        if (p.text.length >= 12) p.a,
    ]..sort();
    if (tilts.length < 3) {
      tilts = [
        for (final p in ps)
          if (p.text.length >= 4) p.a,
      ]..sort();
    }
    var skew = tilts.isEmpty ? 0.0 : tilts[tilts.length ~/ 2];
    if (skew.abs() < .004 || skew.abs() > .35) skew = 0;
    // The reader measured a tilt: trust it. (Searching here moved prices a whole row on many bills.)
    if (skew != 0) return skew;
    // No tilt reported (some Android photos): try small tilts and keep one that clearly lines prices up with names.
    final prices = [
      for (final p in ps)
        if (p.x + p.w / 2 > .45 && p.money && p.nlet <= 3) p,
    ];
    final names = [
      for (final p in ps)
        if (p.x + p.w / 2 < .45 && p.nlet >= 3) p,
    ];
    if (prices.length >= 3 && names.length >= 3 && mh > 0) {
      double misfit(double t) {
        final c = math.cos(-t), n = math.sin(-t);
        final ny = [for (final p in names) p.cx * n + p.cy * c];
        var tot = 0.0;
        for (final p in prices) {
          final py = p.cx * n + p.cy * c;
          var best = double.infinity;
          for (final v in ny) {
            final d = (v - py).abs();
            if (d < best) best = d;
          }
          tot += math.min(1.0, best / mh);
        }
        return tot;
      }

      final now = misfit(skew);
      final costs = <(double, double)>[];
      for (var k = 0; k <= 60; k++) {
        final t = -.06 + .002 * k;
        costs.add((t, misfit(t)));
      }
      final low = costs.map((c) => c.$2).reduce(math.min);
      if (low < now * .5) {
        final good = [
          for (var i = 0; i < costs.length; i++)
            if (costs[i].$2 <= low * 1.25 + .3) (costs[i], i),
        ];
        good.sort((a, b) {
          final c = (a.$1.$1 - skew).abs().compareTo((b.$1.$1 - skew).abs());
          return c != 0 ? c : a.$2.compareTo(b.$2);
        });
        skew = good.first.$1.$1;
      }
    }
    return skew;
  }

  static List<BillPage> prepare(List<OcrLine> lines) {
    final ps = [for (var i = 0; i < lines.length; i++) BillPiece(lines[i], i)]..removeWhere((p) => p.text.isEmpty);
    final pages = <BillPage>[];
    for (final pg in (ps.map((p) => p.page).toSet().toList()..sort())) {
      final on = [
        for (final p in ps)
          if (p.page == pg) p,
      ];
      var mh = median([for (final p in on) p.h]);
      if (mh == 0) mh = .02;
      final sk = pageSkew(on, mh);
      final c = math.cos(-sk), n = math.sin(-sk);
      for (final p in on) {
        p.rx = p.cx * c - p.cy * n;
        p.ry = p.cx * n + p.cy * c;
      }
      pages.add(BillPage(on, mh, sk));
    }
    return pages;
  }

  // ---------------------------------------------------------------- 1 · same-row pairs

  static List<(BillPiece, BillPiece)> pairCandidates(List<BillPiece> on, double mh) {
    final out = <(BillPiece, BillPiece)>[];
    for (var i = 0; i < on.length; i++) {
      for (var j = 0; j < on.length; j++) {
        if (i == j) continue;
        final a = on[i], b = on[j];
        if (a.rx > b.rx || (a.rx == b.rx && i > j)) continue;
        if ((b.ry - a.ry).abs() > 2.5 * mh && (b.cy - a.cy).abs() > 2.5 * mh) continue;
        out.add((a, b));
      }
    }
    return out;
  }

  static int _lower(List<double> v, double x) {
    var lo = 0, hi = v.length;
    while (lo < hi) {
      final m = (lo + hi) >> 1;
      if (v[m] < x) {
        lo = m + 1;
      } else {
        hi = m;
      }
    }
    return lo;
  }

  static int _upper(List<double> v, double x) {
    var lo = 0, hi = v.length;
    while (lo < hi) {
      final m = (lo + hi) >> 1;
      if (v[m] <= x) {
        lo = m + 1;
      } else {
        hi = m;
      }
    }
    return lo;
  }

  static void _context(BillPage pg) {
    if (pg._left != null) return;
    final left = <int, List<double>>{}, right = <int, List<double>>{};
    for (final b in pg.pieces) {
      left[b.i] = [
        for (final p in pg.pieces)
          if (!identical(p, b) && p.rx < b.rx) (p.ry - b.ry).abs(),
      ]..sort();
      right[b.i] = [
        for (final p in pg.pieces)
          if (!identical(p, b) && p.rx > b.rx) (p.ry - b.ry).abs(),
      ]..sort();
    }
    pg._left = left;
    pg._right = right;
  }

  static double _clip(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

  static List<double> pairFeatures(BillPiece a, BillPiece b, BillPage pg) {
    final mh = pg.mh, skew = pg.skew;
    final dyd = (b.ry - a.ry) / mh, dyr = (b.cy - a.cy) / mh;
    final ax1 = (a.x + a.w) * a.ar, bx0 = b.x * b.ar;
    final gap = (bx0 - ax1) / mh;
    final ov =
        math.max(0.0, math.min(ax1, (b.x + b.w) * b.ar) - math.max(a.x * a.ar, bx0)) /
        math.max(1e-6, math.min(a.w * a.ar, b.w * b.ar));
    _context(pg);
    final leftOfB = pg._left![b.i]!, rightOfA = pg._right![a.i]!;
    final d = (b.ry - a.ry).abs();
    final rankB = _lower(leftOfB, d - 1e-9), rankA = _lower(rightOfA, d - 1e-9);
    var k = _upper(leftOfB, d + 1e-9);
    final altB = (k < leftOfB.length ? leftOfB[k] : 10 * mh) / mh;
    k = _upper(rightOfA, d + 1e-9);
    final altA = (k < rightOfA.length ? rightOfA[k] : 10 * mh) / mh;
    // Local check: is b on the line through a at a's own tilt (and a on b's)? Works when one page tilt
    // does not fit everywhere (bent paper, photo taken at an angle).
    final ta = math.tan(a.text.length >= 12 ? a.a : skew), tb = math.tan(b.text.length >= 12 ? b.a : skew);
    final locA = _clip(((b.cy - a.cy) - ta * (b.cx - a.cx)) / mh, -5, 5),
        locB = _clip(((b.cy - a.cy) - tb * (b.cx - a.cx)) / mh, -5, 5);
    return [
      dyd,
      dyd.abs(),
      dyr,
      dyr.abs(),
      math.min(dyd.abs(), dyr.abs()),
      _clip(gap, -5, 40) / 10,
      ov,
      a.h / mh,
      b.h / mh,
      (math.log(math.max(a.h, 1e-4) / math.max(b.h, 1e-4))).abs(),
      a.money ? 1 : 0,
      b.money ? 1 : 0,
      a.nlet >= 3 ? 1 : 0,
      b.nlet >= 3 ? 1 : 0,
      _clip(a.a - skew, -1, 1),
      _clip(b.a - skew, -1, 1),
      math.min(rankB, 4) / 4,
      math.min(rankA, 4) / 4,
      math.min(altB, 5.0) / 5,
      math.min(altA, 5.0) / 5,
      a.cx / math.max(a.ar, 1e-3),
      b.cx / math.max(b.ar, 1e-3),
      skew.abs() * 10,
      locA,
      locA.abs(),
      locB,
      locB.abs(),
      1,
    ];
  }

  static List<List<BillPiece>> groupRows(BillPage pg, double Function(BillPiece, BillPiece) prob) {
    final on = pg.pieces;
    final parent = {for (final p in on) p.i: p.i};
    final members = <int, List<BillPiece>>{
      for (final p in on) p.i: [p],
    };
    int find(int x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]!]!;
        x = parent[x]!;
      }
      return x;
    }

    final cands = pairCandidates(on, pg.mh);
    final scored = [
      for (var n = 0; n < cands.length; n++) (prob(cands[n].$1, cands[n].$2), n, cands[n].$1, cands[n].$2),
    ];
    scored.sort((x, y) {
      final c = y.$1.compareTo(x.$1);
      return c != 0 ? c : x.$2.compareTo(y.$2);
    });
    for (final (p, _, a, b) in scored) {
      if (p < .5) break;
      final ra = find(a.i), rb = find(b.i);
      if (ra == rb) continue;
      var ok = true;
      outer:
      for (final u in members[ra]!) {
        for (final v in members[rb]!) {
          final lo = math.max(u.x * u.ar, v.x * v.ar);
          final hi = math.min((u.x + u.w) * u.ar, (v.x + v.w) * v.ar);
          if (hi - lo > .3 * math.min(u.w * u.ar, v.w * v.ar)) {
            ok = false;
            break outer;
          }
        }
      }
      if (!ok) continue;
      parent[rb] = ra;
      members[ra]!.addAll(members.remove(rb)!);
    }
    final rows = [
      for (final m in members.values)
        [...m]..sort((u, v) {
          final c = u.rx.compareTo(v.rx);
          return c != 0 ? c : u.i.compareTo(v.i);
        }),
    ];
    double meanY(List<BillPiece> r) => r.fold(0.0, (s, p) => s + p.ry) / r.length;
    int minI(List<BillPiece> r) => r.map((p) => p.i).reduce(math.min);
    rows.sort((u, v) {
      final c = meanY(u).compareTo(meanY(v));
      return c != 0 ? c : minI(u).compareTo(minI(v));
    });
    return rows;
  }

  // ---------------------------------------------------------------- 2 · row types

  static const ngB = 1024, wB = 512, ctxB = 256, roleNum = 34;

  static String rowText(List<BillPiece> r) => r.map((p) => p.text).join('   ');

  static List<double> rowAmounts(List<BillPiece> r) => [for (final p in r) ...amounts(p.text)];

  static void _textFeats(Map<int, double> feat, String txt, int? offNg, int offW, int? nbNg, int nbW, double scale) {
    final w = wordsOnly(txt);
    final t = ' ${w.replaceAll(RegExp(r'\s+'), ' ').trim()} ';
    void norm(Set<int> keys) {
      var s = 0.0;
      for (final k in keys) {
        s += feat[k]! * feat[k]!;
      }
      s = math.sqrt(s);
      if (s == 0) s = 1;
      for (final k in keys) {
        feat[k] = feat[k]! / s * scale;
      }
    }

    if (offNg != null) {
      final keys = <int>{};
      final cs = t.runes.toList();
      for (final n in const [3, 4]) {
        for (var i = 0; i + n <= cs.length; i++) {
          final g = String.fromCharCodes(cs.sublist(i, i + n));
          if (g.trim().isEmpty) continue;
          final k = offNg + fnv('c$g') % nbNg!;
          feat[k] = (feat[k] ?? 0) + 1;
          keys.add(k);
        }
      }
      norm(keys);
    }
    final keys = <int>{};
    for (final m in _wordRe.allMatches(w)) {
      final k = offW + fnv('w${m.group(0)}') % nbW;
      feat[k] = (feat[k] ?? 0) + 1;
      keys.add(k);
    }
    norm(keys);
  }

  static Map<int, double> roleFeatures(List<List<BillPiece>> rows, int k, double mh, List<List<double>> pageAmounts) {
    final r = rows[k];
    final feat = <int, double>{};
    final txt = rowText(r);
    _textFeats(feat, txt, 0, ngB, ngB, wB, 1);
    final prev = k > 0 ? rows[k - 1] : null;
    final next = k + 1 < rows.length ? rows[k + 1] : null;
    if (prev != null) _textFeats(feat, rowText(prev), null, ngB + wB, null, ctxB, .7);
    if (next != null) _textFeats(feat, rowText(next), null, ngB + wB + ctxB, null, ctxB, .7);
    const o = ngB + wB + 2 * ctxB;
    final am = rowAmounts(r);
    final last = am.isEmpty ? 0.0 : am.last;
    final amountRows = [
      for (var i = 0; i < pageAmounts.length; i++)
        if (pageAmounts[i].isNotEmpty) i,
    ];
    final pos = amountRows.contains(k) ? amountRows.indexOf(k) : 0;
    final fromBottom = amountRows.length - 1 - pos;
    final above = [
      for (final i in amountRows)
        if (i < k) pageAmounts[i].last,
    ];
    final sumAbove = above.fold(0.0, (a, b) => a + b);
    var biggest = amountRows.isEmpty ? 1.0 : amountRows.map((i) => pageAmounts[i].last.abs()).reduce(math.max);
    if (biggest == 0) biggest = 1;
    final prevAmt = above.isEmpty ? 0.0 : above.last;
    bool near(double x, double y) => (x - y).abs() <= math.max(.02, y.abs() * .005);
    var eqSum = 0.0;
    for (var start = 0; start < above.length; start++) {
      if (near(last.abs(), above.sublist(start).fold(0.0, (a, b) => a + b)) && above.length - start >= 2) {
        eqSum = 1;
        break;
      }
    }
    final eqPrev = above.isNotEmpty && near(last.abs(), prevAmt.abs()) ? 1.0 : 0.0;
    final plusPrev2 =
        above.length >= 2 && near(last.abs(), above[above.length - 1].abs() + above[above.length - 2].abs())
        ? 1.0
        : 0.0;
    final label = [
      for (final p in r)
        if (!p.money || p.nlet >= 3) p.text,
    ].join(' ');
    final first = r.first;
    final minX = rows.expand((rr) => rr).map((p) => p.x).reduce(math.min);
    final prevText = prev == null ? '' : rowText(prev);
    final num = <double>[
      am.length == 1 ? 1 : 0,
      am.length == 2 ? 1 : 0,
      am.length >= 3 ? 1 : 0,
      am.any((a) => a < 0) ? 1 : 0,
      _log1p(last.abs()) / 10,
      last.abs() / biggest,
      (last.abs() - biggest).abs() < 1e-9 ? 1 : 0,
      sumAbove != 0 ? math.min(last.abs() / sumAbove, 3.0) / 3 : 0,
      eqSum,
      eqPrev,
      plusPrev2,
      math.min(pos, 6) / 6,
      math.min(fromBottom, 6) / 6,
      fromBottom == 0 ? 1 : 0,
      fromBottom == 1 ? 1 : 0,
      r.fold(0.0, (s, p) => s + p.ry) / r.length,
      first.x,
      math.min(1.0, letters(label) / 30),
      letters(label) == 0 ? 1 : 0,
      txt.contains('%') ? 1 : 0,
      txt.contains(':') ? 1 : 0,
      dateRe.hasMatch(txt) ? 1 : 0,
      label.toUpperCase() == label && letters(label) > 2 ? 1 : 0,
      r.map((p) => p.h).reduce(math.max) / mh,
      prev != null && rowAmounts(prev).isEmpty ? 1 : 0,
      prev != null && letters(prevText) <= 22 && rowAmounts(prev).isEmpty ? 1 : 0,
      next != null && rowAmounts(next).isEmpty ? 1 : 0,
      r.length / 6,
      last.abs() < 1e-9 ? 1 : 0,
      (last - last.roundToDouble()).abs() < 1e-9 ? 1 : 0,
      math.min(amountRows.length, 20) / 20,
      k == rows.length - 1 ? 1 : 0,
      r.first.x - minX,
      1,
    ];
    for (var i = 0; i < num.length; i++) {
      if (num[i] != 0) feat[o + i] = num[i];
    }
    return feat;
  }

  static double _log1p(double x) => math.log(1 + x);
}
