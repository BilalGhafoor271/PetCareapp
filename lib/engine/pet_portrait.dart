import 'dart:math' as math;
import 'dart:typed_data';

/// Turns a real photo of a pet into a portrait that looks like that exact pet: the pet is cut out
/// (with a mask from the phone's own cut-out model), redrawn in a style, and given a sticker border.
///
/// Pure Dart, no network. The mask comes from Apple Vision / ML Kit on phones, MediaPipe in the web lab.
class PetPortrait {
  static const styles = [('cartoon', 'Cartoon'), ('paint', 'Painted'), ('photo', 'Photo')];

  /// [rgba] and [alpha] are [w]×[h]; alpha is 0..255, how sure the cut-out model is that a pixel is the pet.
  /// Returns a [size]×[size] RGBA picture with a transparent background, or null when no pet is in the mask.
  static Uint8List? render(Uint8List rgba, int w, int h, Uint8List alpha, {String style = 'cartoon', int size = 512}) {
    // ---- 1. clean mask: biggest piece, holes filled
    final bin = Uint8List(w * h);
    for (var i = 0; i < w * h; i++) {
      bin[i] = alpha[i] >= 128 ? 1 : 0;
    }
    final keep = _biggest(bin, w, h);
    if (keep == null) return null;
    _fillHoles(keep, w, h);

    // ---- 2. square crop around the pet, room for the border
    var x0 = w, y0 = h, x1 = 0, y1 = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (keep[y * w + x] == 0) continue;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    final border = (size * .035).round(), ink = style == 'cartoon' ? math.max(2, (size * .007).round()) : 0;
    final side = math.max(x1 - x0 + 1, y1 - y0 + 1) * size / (size - 2 * (border + ink + 6));
    final cx = (x0 + x1 + 1) / 2, cy = (y0 + y1 + 1) / 2;
    final ox = cx - side / 2, oy = cy - side / 2, k = side / size;

    // ---- 3. resample colour and mask
    final s = size, n = s * s;
    final r = Float64List(n), g = Float64List(n), b = Float64List(n), m = Float64List(n);
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        final sx = ox + (x + .5) * k - .5, sy = oy + (y + .5) * k - .5;
        final i = y * s + x;
        final fx = sx.floor(), fy = sy.floor(), tx = sx - fx, ty = sy - fy;
        var rr = 0.0, gg = 0.0, bb = 0.0, mm = 0.0, ww = 0.0;
        for (final (dx, dy, wt) in [(0, 0, (1 - tx) * (1 - ty)), (1, 0, tx * (1 - ty)), (0, 1, (1 - tx) * ty), (1, 1, tx * ty)]) {
          final px = fx + dx, py = fy + dy;
          if (px < 0 || py < 0 || px >= w || py >= h || wt == 0) continue;
          final j = py * w + px;
          rr += rgba[j * 4] * wt;
          gg += rgba[j * 4 + 1] * wt;
          bb += rgba[j * 4 + 2] * wt;
          mm += keep[j] * wt;
          ww += wt;
        }
        if (ww > 0) {
          r[i] = rr / ww;
          g[i] = gg / ww;
          b[i] = bb / ww;
          m[i] = mm; // outside the photo counts as not pet
        }
      }
    }
    final soft = _blur(m, s, math.max(1, (k * .6).round()));

    // ---- 4. style
    switch (style) {
      case 'cartoon':
        _kuwahara(r, g, b, s, math.max(3, (s / 110).round()));
        _kuwahara(r, g, b, s, math.max(2, (s / 200).round()));
        final lines = _edges(r, g, b, soft, s);
        _soften(r, g, b, s, math.max(1, s ~/ 200));
        _posterize(r, g, b, soft, s, 7);
        _kuwahara(r, g, b, s, 2); // smooth the steps between flat colours
        _saturate(r, g, b, 1.3, 1.06);
        for (var i = 0; i < n; i++) {
          final e = lines[i];
          if (e <= 0) continue;
          // ink is a deep version of the local colour, not flat black
          r[i] = r[i] * (1 - e) + r[i] * .22 * e;
          g[i] = g[i] * (1 - e) + g[i] * .2 * e;
          b[i] = b[i] * (1 - e) + b[i] * .2 * e;
        }
      case 'paint':
        _kuwahara(r, g, b, s, math.max(3, (s / 85).round()));
        _soften(r, g, b, s, 1); // round off the square brush marks
        _saturate(r, g, b, 1.12, 1.02);
      default:
        _saturate(r, g, b, 1.06, 1.0);
    }

    // ---- 5. sticker: ink outline (cartoon), white border, soft shadow
    final dist = _distance(soft, s); // pixels outside the pet: distance to it
    final out = Uint8List(n * 4);
    final shadowA = _blur(Float64List.fromList([for (var i = 0; i < n; i++) dist[i] <= ink + border ? 1.0 : 0.0]), s, (s * .012).round());
    final sh = (s * .008).round();
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        final i = y * s + x;
        final d = dist[i], a = soft[i];
        // layers from back to front: shadow, white border, ink line, pet
        var cr = 0.0, cg = 0.0, cb = 0.0, ca = 0.0;
        void over(double sr, double sg, double sb, double sa) {
          if (sa < .004) return; // tiny blur leftovers would carry photo colour into the clear background
          final na = sa + ca * (1 - sa);
          cr = (sr * sa + cr * ca * (1 - sa)) / na;
          cg = (sg * sa + cg * ca * (1 - sa)) / na;
          cb = (sb * sa + cb * ca * (1 - sa)) / na;
          ca = na;
        }

        final sy = y - sh;
        if (sy >= 0) over(40, 30, 20, shadowA[sy * s + x] * .28);
        over(255, 255, 255, _cover(d, (ink + border).toDouble()));
        if (ink > 0) over(r[i] * .25 + 20, g[i] * .2 + 14, b[i] * .2 + 10, _cover(d, ink.toDouble()));
        over(r[i], g[i], b[i], a);
        if (ca < .004) continue; // fully clear: leave black-transparent
        out[i * 4] = cr.round().clamp(0, 255);
        out[i * 4 + 1] = cg.round().clamp(0, 255);
        out[i * 4 + 2] = cb.round().clamp(0, 255);
        out[i * 4 + 3] = (ca * 255).round().clamp(0, 255);
      }
    }
    return out;
  }

  // Inside a band of [width] pixels around the pet, with a soft edge.
  static double _cover(double d, double width) => d <= width - .5 ? 1 : (d >= width + .5 ? 0 : width + .5 - d);

  /// Biggest connected piece of the mask (4-neighbour), or null when there is almost nothing.
  static Uint8List? _biggest(Uint8List bin, int w, int h) {
    final label = Int32List(w * h);
    var best = 0, bestSize = 0, next = 0;
    final stack = <int>[];
    for (var i = 0; i < w * h; i++) {
      if (bin[i] == 0 || label[i] != 0) continue;
      next++;
      var size = 0;
      label[i] = next;
      stack.add(i);
      while (stack.isNotEmpty) {
        final j = stack.removeLast();
        size++;
        final x = j % w, y = j ~/ w;
        for (final q in [if (x > 0) j - 1, if (x < w - 1) j + 1, if (y > 0) j - w, if (y < h - 1) j + w]) {
          if (bin[q] == 1 && label[q] == 0) {
            label[q] = next;
            stack.add(q);
          }
        }
      }
      if (size > bestSize) {
        bestSize = size;
        best = next;
      }
    }
    if (bestSize < w * h * .01) return null;
    return Uint8List.fromList([for (var i = 0; i < w * h; i++) label[i] == best ? 1 : 0]);
  }

  /// Background not reachable from the photo edge is a hole in the pet (an eye, a dark patch): fill it.
  static void _fillHoles(Uint8List m, int w, int h) {
    final seen = Uint8List(w * h);
    final stack = <int>[];
    for (var i = 0; i < w * h; i++) {
      final x = i % w, y = i ~/ w;
      if ((x == 0 || y == 0 || x == w - 1 || y == h - 1) && m[i] == 0) {
        seen[i] = 1;
        stack.add(i);
      }
    }
    while (stack.isNotEmpty) {
      final j = stack.removeLast();
      final x = j % w, y = j ~/ w;
      for (final q in [if (x > 0) j - 1, if (x < w - 1) j + 1, if (y > 0) j - w, if (y < h - 1) j + w]) {
        if (m[q] == 0 && seen[q] == 0) {
          seen[q] = 1;
          stack.add(q);
        }
      }
    }
    for (var i = 0; i < w * h; i++) {
      if (m[i] == 0 && seen[i] == 0) m[i] = 1;
    }
  }

  /// Box blur (two passes) of a single channel.
  static Float64List _blur(Float64List v, int s, int rad) {
    if (rad <= 0) return Float64List.fromList(v);
    var cur = v;
    for (var pass = 0; pass < 2; pass++) {
      final tmp = Float64List(s * s), out = Float64List(s * s);
      for (var y = 0; y < s; y++) {
        var acc = 0.0;
        for (var x = -rad; x <= rad; x++) {
          acc += cur[y * s + x.clamp(0, s - 1)];
        }
        for (var x = 0; x < s; x++) {
          tmp[y * s + x] = acc / (2 * rad + 1);
          acc += cur[y * s + (x + rad + 1).clamp(0, s - 1)] - cur[y * s + (x - rad).clamp(0, s - 1)];
        }
      }
      for (var x = 0; x < s; x++) {
        var acc = 0.0;
        for (var y = -rad; y <= rad; y++) {
          acc += tmp[y.clamp(0, s - 1) * s + x];
        }
        for (var y = 0; y < s; y++) {
          out[y * s + x] = acc / (2 * rad + 1);
          acc += tmp[(y + rad + 1).clamp(0, s - 1) * s + x] - tmp[(y - rad).clamp(0, s - 1) * s + x];
        }
      }
      cur = out;
    }
    return cur;
  }

  /// Kuwahara filter with summed-area tables: flattens fur texture into painted areas, keeps edges sharp.
  static void _kuwahara(Float64List r, Float64List g, Float64List b, int s, int rad) {
    final s1 = s + 1;
    final sr = Float64List(s1 * s1), sg = Float64List(s1 * s1), sb = Float64List(s1 * s1), sl = Float64List(s1 * s1), sl2 = Float64List(s1 * s1);
    for (var y = 0; y < s; y++) {
      var ar = 0.0, ag = 0.0, ab = 0.0, al = 0.0, al2 = 0.0;
      for (var x = 0; x < s; x++) {
        final i = y * s + x;
        final l = .299 * r[i] + .587 * g[i] + .114 * b[i];
        ar += r[i];
        ag += g[i];
        ab += b[i];
        al += l;
        al2 += l * l;
        final j = (y + 1) * s1 + x + 1, up = y * s1 + x + 1;
        sr[j] = sr[up] + ar;
        sg[j] = sg[up] + ag;
        sb[j] = sb[up] + ab;
        sl[j] = sl[up] + al;
        sl2[j] = sl2[up] + al2;
      }
    }
    double box(Float64List t, int xa, int ya, int xb, int yb) => t[yb * s1 + xb] - t[ya * s1 + xb] - t[yb * s1 + xa] + t[ya * s1 + xa];
    final nr = Float64List(s * s), ng = Float64List(s * s), nb = Float64List(s * s);
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        var bestVar = double.infinity;
        var br = 0.0, bg = 0.0, bb = 0.0;
        for (final (qx, qy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
          final xa = (qx < 0 ? x - rad : x).clamp(0, s), xb = (qx < 0 ? x + 1 : x + rad + 1).clamp(0, s);
          final ya = (qy < 0 ? y - rad : y).clamp(0, s), yb = (qy < 0 ? y + 1 : y + rad + 1).clamp(0, s);
          final cnt = (xb - xa) * (yb - ya);
          if (cnt <= 0) continue;
          final ml = box(sl, xa, ya, xb, yb) / cnt;
          final v = box(sl2, xa, ya, xb, yb) / cnt - ml * ml;
          if (v < bestVar) {
            bestVar = v;
            br = box(sr, xa, ya, xb, yb) / cnt;
            bg = box(sg, xa, ya, xb, yb) / cnt;
            bb = box(sb, xa, ya, xb, yb) / cnt;
          }
        }
        final i = y * s + x;
        nr[i] = br;
        ng[i] = bg;
        nb[i] = bb;
      }
    }
    r.setAll(0, nr);
    g.setAll(0, ng);
    b.setAll(0, nb);
  }

  /// Ink lines (0..1) where brightness changes sharply inside the pet: eyes, nose, mouth, ear and leg edges.
  static Float64List _edges(Float64List r, Float64List g, Float64List b, Float64List a, int s) {
    final l = Float64List(s * s);
    for (var i = 0; i < s * s; i++) {
      l[i] = .299 * r[i] + .587 * g[i] + .114 * b[i];
    }
    // difference of two blurs finds lines and small dark features (like a pencil sketch)
    final fine = _blur(l, s, math.max(1, s ~/ 400)), wide = _blur(l, s, math.max(2, s ~/ 110));
    final dog = Float64List(s * s);
    final vals = <double>[];
    for (var i = 0; i < s * s; i++) {
      if (a[i] < .9) continue;
      final d = wide[i] - fine[i]; // positive where darker than around it
      dog[i] = d;
      if (d > 0) vals.add(d);
    }
    if (vals.length < 50) return Float64List(s * s);
    vals.sort();
    final t = math.max(6.0, vals[(vals.length * .8).floor()]), t2 = math.max(t + 4, vals[(vals.length * .95).floor()]);
    final out = Float64List(s * s);
    for (var i = 0; i < s * s; i++) {
      final d = dog[i];
      if (d <= t) continue;
      out[i] = ((d - t) / (t2 - t)).clamp(0.0, 1.0);
    }
    return out;
  }

  /// Reduces the pet to [k] flat colours (k-means on a sample), like cel shading in a cartoon.
  static void _posterize(Float64List r, Float64List g, Float64List b, Float64List a, int s, int k) {
    final idx = <int>[for (var i = 0; i < s * s; i += 7) if (a[i] > .5) i];
    if (idx.length < k * 4) return;
    final rnd = math.Random(7);
    final cr = <double>[], cg = <double>[], cb = <double>[];
    // spread start: k-means++
    final first = idx[rnd.nextInt(idx.length)];
    cr.add(r[first]);
    cg.add(g[first]);
    cb.add(b[first]);
    while (cr.length < k) {
      final d2 = [
        for (final i in idx)
          [for (var c = 0; c < cr.length; c++) math.pow(r[i] - cr[c], 2) + math.pow(g[i] - cg[c], 2) + math.pow(b[i] - cb[c], 2)].reduce(math.min).toDouble()
      ];
      var t = rnd.nextDouble() * d2.fold(0.0, (p, q) => p + q);
      var j = 0;
      while (j < d2.length - 1 && (t -= d2[j]) > 0) {
        j++;
      }
      cr.add(r[idx[j]]);
      cg.add(g[idx[j]]);
      cb.add(b[idx[j]]);
    }
    int nearest(double pr, double pg, double pb) {
      var best = 0;
      var bd = double.infinity;
      for (var c = 0; c < k; c++) {
        final d = (pr - cr[c]) * (pr - cr[c]) + (pg - cg[c]) * (pg - cg[c]) + (pb - cb[c]) * (pb - cb[c]);
        if (d < bd) {
          bd = d;
          best = c;
        }
      }
      return best;
    }

    for (var it = 0; it < 10; it++) {
      final sr = List.filled(k, 0.0), sg = List.filled(k, 0.0), sb = List.filled(k, 0.0), sn = List.filled(k, 0);
      for (final i in idx) {
        final c = nearest(r[i], g[i], b[i]);
        sr[c] += r[i];
        sg[c] += g[i];
        sb[c] += b[i];
        sn[c]++;
      }
      for (var c = 0; c < k; c++) {
        if (sn[c] == 0) continue;
        cr[c] = sr[c] / sn[c];
        cg[c] = sg[c] / sn[c];
        cb[c] = sb[c] / sn[c];
      }
    }
    for (var i = 0; i < s * s; i++) {
      if (a[i] <= 0) continue;
      final c = nearest(r[i], g[i], b[i]);
      // mostly flat, a little of the original shading kept so fur does not look like plastic
      r[i] = cr[c] * .92 + r[i] * .08;
      g[i] = cg[c] * .92 + g[i] * .08;
      b[i] = cb[c] * .92 + b[i] * .08;
    }
  }

  static void _soften(Float64List r, Float64List g, Float64List b, int s, int rad) {
    r.setAll(0, _blur(r, s, rad));
    g.setAll(0, _blur(g, s, rad));
    b.setAll(0, _blur(b, s, rad));
  }

  static void _saturate(Float64List r, Float64List g, Float64List b, double sat, double bright) {
    for (var i = 0; i < r.length; i++) {
      final l = .299 * r[i] + .587 * g[i] + .114 * b[i];
      r[i] = (l + (r[i] - l) * sat) * bright;
      g[i] = (l + (g[i] - l) * sat) * bright;
      b[i] = (l + (b[i] - l) * sat) * bright;
    }
  }

  /// Distance (pixels) from each pixel to the pet (0 inside), two-pass chamfer.
  static Float64List _distance(Float64List a, int s) {
    const big = 1e9;
    final d = Float64List(s * s);
    for (var i = 0; i < s * s; i++) {
      d[i] = a[i] >= .5 ? 0 : big;
    }
    const d1 = 1.0, d2 = 1.4142;
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        final i = y * s + x;
        var v = d[i];
        if (x > 0) v = math.min(v, d[i - 1] + d1);
        if (y > 0) {
          v = math.min(v, d[i - s] + d1);
          if (x > 0) v = math.min(v, d[i - s - 1] + d2);
          if (x < s - 1) v = math.min(v, d[i - s + 1] + d2);
        }
        d[i] = v;
      }
    }
    for (var y = s - 1; y >= 0; y--) {
      for (var x = s - 1; x >= 0; x--) {
        final i = y * s + x;
        var v = d[i];
        if (x < s - 1) v = math.min(v, d[i + 1] + d1);
        if (y < s - 1) {
          v = math.min(v, d[i + s] + d1);
          if (x < s - 1) v = math.min(v, d[i + s + 1] + d2);
          if (x > 0) v = math.min(v, d[i + s - 1] + d2);
        }
        d[i] = v;
      }
    }
    return d;
  }
}
