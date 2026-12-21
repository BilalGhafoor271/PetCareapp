"""Features for the bill model. lib/engine/bill_model.dart computes exactly the same numbers;
test/bill_model_test.dart checks that both agree on saved examples. Change both together.
"""
import bisect
import math
import re

# ------------------------------------------------------------------ text helpers (same as Dart)

MONEY_RE = re.compile(
    r'(\(|-|–|−)?\s*(?:[£$€₹]|rs\.?|aed|usd|s\$|sgd|pkr|inr|gbp|eur)?\s*'
    r'([0-9]{1,3}(?:\.[0-9]{3})+,[0-9]{2}|[0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{2})?|[0-9]+[.,][0-9]{2})(?![0-9%])\)?(\s*cr(?![A-Za-z0-9_]))?'
    r'|(?:[£$€₹]|rs\.?)\s*([0-9]+)(?![0-9.,%])',
    re.I | re.A)
DATE_RE = re.compile(r'(?<![A-Za-z0-9_])([0-9]{1,2}[./-][0-9]{1,2}[./-][0-9]{2,4}|[0-9]{4}-[0-9]{2}-[0-9]{2})(?![A-Za-z0-9_])')
LETTER_RE = re.compile(r'[A-Za-z]')
WORD_RE = re.compile(r'[a-z]+|0+')


def letters(s):
    return len(LETTER_RE.findall(s))


def parse_num(s):
    t = s
    if re.fullmatch(r'[0-9]{1,3}(\.[0-9]{3})+,[0-9]{2}', t):
        t = t.replace('.', '').replace(',', '.')
    elif re.fullmatch(r'[0-9]+,[0-9]{2}', t):
        t = t.replace(',', '.')
    else:
        t = t.replace(',', '')
    try:
        return float(t)
    except ValueError:
        return 0.0


def amounts(s):
    """Money amounts in a piece of text, in order (negative for -, (), CR)."""
    clean = DATE_RE.sub(' ', s)
    out = []
    for m in MONEY_RE.finditer(clean):
        if m.group(2):
            v = parse_num(m.group(2))
            if m.group(1) or m.group(3):
                v = -v
            out.append(v)
        elif m.group(4):
            out.append(float(m.group(4)))
    return out


def words_only(s):
    """Lower-case text without money, dates and digits (digits become '0')."""
    t = MONEY_RE.sub(' ', DATE_RE.sub(' ', s)).lower()
    t = re.sub(r'[0-9]', '0', t)
    return t


def fnv(s):
    h = 0x811C9DC5
    for b in s.encode('utf-8'):
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return h

# ------------------------------------------------------------------ pieces

class Piece:
    __slots__ = ('text', 'x', 'y', 'w', 'h', 'a', 'ar', 'page', 'cx', 'cy', 'money', 'nlet', 'i', 'rx', 'ry')

    def __init__(self, d, i):
        self.text = (d.get('text') or '').strip()
        self.x, self.y, self.w, self.h = float(d.get('x', 0)), float(d.get('y', 0)), float(d.get('w', 1)), float(d.get('h', .02))
        self.a, self.ar, self.page = float(d.get('a', 0)), float(d.get('ar', .707)), int(d.get('page', 0))
        self.i = i
        self.cx = (self.x + self.w / 2) * self.ar
        self.cy = self.y + self.h / 2
        self.money = len(amounts(self.text)) > 0
        self.nlet = letters(self.text)


def median(v):
    v = sorted(v)
    return v[len(v) // 2] if v else 0.0


def page_skew(ps, mh):
    """Same as BillExplainer.rows: text tilt, then the tilt that puts most prices level with a name."""
    tilts = sorted(p.a for p in ps if len(p.text) >= 12)
    if len(tilts) < 3:
        tilts = sorted(p.a for p in ps if len(p.text) >= 4)
    skew = tilts[len(tilts) // 2] if tilts else 0.0
    if abs(skew) < .004 or abs(skew) > .35:
        skew = 0.0
    if skew != 0.0:
        # The reader measured a tilt: trust it. (Searching here moved prices a whole row on many bills.)
        return skew
    # No tilt reported (some Android photos): try small tilts and keep one that clearly lines prices up with names.
    prices = [p for p in ps if (p.x + p.w / 2) > .45 and p.money and p.nlet <= 3]
    names = [p for p in ps if (p.x + p.w / 2) < .45 and p.nlet >= 3]
    if len(prices) >= 3 and len(names) >= 3 and mh > 0:
        def misfit(t):
            c, n = math.cos(-t), math.sin(-t)
            ny = [p.cx * n + p.cy * c for p in names]
            tot = 0.0
            for p in prices:
                py = p.cx * n + p.cy * c
                tot += min(1.0, min(abs(v - py) for v in ny) / mh)
            return tot
        now = misfit(skew)
        costs = []
        k = 0
        while k <= 60:
            t = -.06 + .002 * k
            costs.append((t, misfit(t)))
            k += 1
        low = min(c for _, c in costs)
        if low < now * .5:
            good = [c for c in costs if c[1] <= low * 1.25 + .3]
            good.sort(key=lambda c: abs(c[0] - skew))
            skew = good[0][0]
    return skew


def prepare(lines):
    """Pieces per page with straightened positions. Returns list of (pieces, mh)."""
    ps = [Piece(d, i) for i, d in enumerate(lines)]
    ps = [p for p in ps if p.text]
    pages = []
    for pg in sorted(set(p.page for p in ps)):
        on = [p for p in ps if p.page == pg]
        mh = median([p.h for p in on]) or .02
        sk = page_skew(on, mh)
        c, n = math.cos(-sk), math.sin(-sk)
        for p in on:
            p.rx = p.cx * c - p.cy * n
            p.ry = p.cx * n + p.cy * c
        pages.append((on, mh, sk))
    return pages

# ------------------------------------------------------------------ 1 · same-row pairs

PAIR_N = 28


def pair_candidates(on, mh):
    """Pairs (left, right) close enough in height to maybe share a row."""
    out = []
    for i in range(len(on)):
        for j in range(len(on)):
            if i == j:
                continue
            a, b = on[i], on[j]
            if a.rx > b.rx or (a.rx == b.rx and i > j):
                continue
            if abs(b.ry - a.ry) > 2.5 * mh and abs(b.cy - a.cy) > 2.5 * mh:
                continue
            out.append((a, b))
    return out


_ctx = {}


def context(on):
    """For each piece: sorted height distances to the pieces left of it, and to those right of it."""
    key = id(on)
    if key in _ctx and _ctx[key][0] is on:
        return _ctx[key][1]
    left, right = {}, {}
    for b in on:
        left[b.i] = sorted(abs(p.ry - b.ry) for p in on if p is not b and p.rx < b.rx)
        right[b.i] = sorted(abs(p.ry - b.ry) for p in on if p is not b and p.rx > b.rx)
    _ctx.clear()
    _ctx[key] = (on, (left, right))
    return left, right


def pair_features(a, b, on, mh, skew):
    dyd = (b.ry - a.ry) / mh
    dyr = (b.cy - a.cy) / mh
    # horizontal gap between boxes (page units scaled by aspect), relative to line height
    ax1 = (a.x + a.w) * a.ar
    bx0 = b.x * b.ar
    gap = (bx0 - ax1) / mh
    ov = max(0.0, min(ax1, (b.x + b.w) * b.ar) - max(a.x * a.ar, bx0)) / max(1e-6, min(a.w * a.ar, b.w * b.ar))
    # is a the closest piece to the left of b in height, and b the closest to the right of a?
    ctx = context(on)
    left_of_b = ctx[0][b.i]
    right_of_a = ctx[1][a.i]
    d = abs(b.ry - a.ry)
    rank_b = bisect.bisect_left(left_of_b, d - 1e-9)
    rank_a = bisect.bisect_left(right_of_a, d - 1e-9)
    # the next-closest alternative, relative: small means "someone else fits as well"
    k = bisect.bisect_right(left_of_b, d + 1e-9)
    alt_b = (left_of_b[k] if k < len(left_of_b) else 10 * mh) / mh
    k = bisect.bisect_right(right_of_a, d + 1e-9)
    alt_a = (right_of_a[k] if k < len(right_of_a) else 10 * mh) / mh
    # Local check: is b on the line through a at a's own tilt (and a on b's)? Works when one page tilt
    # does not fit everywhere (bent paper, photo taken at an angle).
    ta = math.tan(a.a if len(a.text) >= 12 else skew)
    tb = math.tan(b.a if len(b.text) >= 12 else skew)
    loc_a = max(-5.0, min(5.0, ((b.cy - a.cy) - ta * (b.cx - a.cx)) / mh))
    loc_b = max(-5.0, min(5.0, ((b.cy - a.cy) - tb * (b.cx - a.cx)) / mh))
    f = [
        dyd, abs(dyd), dyr, abs(dyr), min(abs(dyd), abs(dyr)),
        max(-5.0, min(gap, 40.0)) / 10, ov,
        a.h / mh, b.h / mh, abs(math.log(max(a.h, 1e-4) / max(b.h, 1e-4))),
        1.0 if a.money else 0.0, 1.0 if b.money else 0.0,
        1.0 if a.nlet >= 3 else 0.0, 1.0 if b.nlet >= 3 else 0.0,
        max(-1.0, min(1.0, a.a - skew)), max(-1.0, min(1.0, b.a - skew)),
        min(rank_b, 4) / 4, min(rank_a, 4) / 4,
        min(alt_b, 5.0) / 5, min(alt_a, 5.0) / 5,
        a.cx / max(a.ar, 1e-3), b.cx / max(b.ar, 1e-3),
        abs(skew) * 10, loc_a, abs(loc_a), loc_b, abs(loc_b), 1.0,
    ]
    assert len(f) == PAIR_N
    return f


def group_rows(on, mh, skew, prob):
    """prob(a, b) -> 0..1. Joins pieces into rows (union-find, best pairs first, no overlapping pieces in a row)."""
    parent = {p.i: p.i for p in on}
    members = {p.i: [p] for p in on}

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    scored = []
    for n, (a, b) in enumerate(pair_candidates(on, mh)):
        scored.append((prob(a, b), n, a, b))
    scored.sort(key=lambda t: (-t[0], t[1]))
    for p, _, a, b in scored:
        if p < .5:
            break
        ra, rb = find(a.i), find(b.i)
        if ra == rb:
            continue
        ok = True
        for u in members[ra]:
            for v in members[rb]:
                lo = max(u.x * u.ar, v.x * v.ar)
                hi = min((u.x + u.w) * u.ar, (v.x + v.w) * v.ar)
                if hi - lo > .3 * min(u.w * u.ar, v.w * v.ar):
                    ok = False
                    break
            if not ok:
                break
        if not ok:
            continue
        parent[rb] = ra
        members[ra] += members.pop(rb)
    rows = [sorted(m, key=lambda p: (p.rx, p.i)) for m in members.values()]
    rows.sort(key=lambda r: (sum(p.ry for p in r) / len(r), min(p.i for p in r)))
    return rows

# ------------------------------------------------------------------ 2 · row types

ROLES = ['text', 'item', 'discount', 'subtotal', 'tax', 'total', 'paid', 'other']
NG_B, W_B, CTX_B = 1024, 512, 256
ROLE_NUM = 34
ROLE_DIM = NG_B + W_B + 2 * CTX_B + ROLE_NUM


def row_text(r):
    return '   '.join(p.text for p in r)


def row_amounts(r):
    out = []
    for p in r:
        out += amounts(p.text)
    return out


def _add(feat, idx, v):
    feat[idx] = feat.get(idx, 0.0) + v


def _norm(feat, keys, scale=1.0):
    s = math.sqrt(sum(feat[k] ** 2 for k in keys)) or 1.0
    for k in keys:
        feat[k] = feat[k] / s * scale


def text_feats(feat, txt, off_ng, off_w, nb_ng, nb_w, scale=1.0):
    w = words_only(txt)
    t = ' ' + re.sub(r'\s+', ' ', w).strip() + ' '
    keys = set()
    if off_ng is not None:
        for n in (3, 4):
            for i in range(len(t) - n + 1):
                g = t[i:i + n]
                if g.strip() == '':
                    continue
                k = off_ng + fnv('c' + g) % nb_ng
                _add(feat, k, 1.0)
                keys.add(k)
        _norm(feat, keys, scale)
    keys = set()
    for tok in WORD_RE.findall(w):
        k = off_w + fnv('w' + tok) % nb_w
        _add(feat, k, 1.0)
        keys.add(k)
    _norm(feat, keys, scale)


def role_features(rows, k, mh, page_rows_amounts):
    """Sparse features (dict index -> value) for row k of a page."""
    r = rows[k]
    feat = {}
    txt = row_text(r)
    text_feats(feat, txt, 0, NG_B, NG_B, W_B)
    prev = rows[k - 1] if k > 0 else None
    nxt = rows[k + 1] if k + 1 < len(rows) else None
    if prev is not None:
        text_feats(feat, row_text(prev), None, NG_B + W_B, None, CTX_B, .7)
    if nxt is not None:
        text_feats(feat, row_text(nxt), None, NG_B + W_B + CTX_B, None, CTX_B, .7)
    o = NG_B + W_B + 2 * CTX_B
    am = row_amounts(r)
    last = am[-1] if am else 0.0
    amount_rows = [i for i, a in enumerate(page_rows_amounts) if a]
    pos = amount_rows.index(k) if k in amount_rows else 0
    from_bottom = len(amount_rows) - 1 - pos
    above = [page_rows_amounts[i][-1] for i in amount_rows if i < k]
    sum_above = sum(above)
    biggest = max([abs(page_rows_amounts[i][-1]) for i in amount_rows] or [1.0]) or 1.0
    prev_amt = above[-1] if above else 0.0
    # does this amount equal the sum of the rows above (a total), allowing for an earlier subtotal?
    def near(x, y):
        return abs(x - y) <= max(.02, abs(y) * .005)
    eq_sum = 0.0
    for start in range(len(above)):
        if near(abs(last), sum(above[start:])) and len(above) - start >= 2:
            eq_sum = 1.0
            break
    eq_prev = 1.0 if above and near(abs(last), abs(prev_amt)) else 0.0
    plus_prev2 = 1.0 if len(above) >= 2 and near(abs(last), abs(above[-1]) + abs(above[-2])) else 0.0
    label = ' '.join(p.text for p in r if not p.money or p.nlet >= 3)
    first = r[0]
    num = [
        1.0 if len(am) == 1 else 0.0, 1.0 if len(am) == 2 else 0.0, 1.0 if len(am) >= 3 else 0.0,
        1.0 if any(a < 0 for a in am) else 0.0,
        math.log1p(abs(last)) / 10, abs(last) / biggest, 1.0 if abs(abs(last) - biggest) < 1e-9 else 0.0,
        min(abs(last) / sum_above, 3.0) / 3 if sum_above else 0.0,
        eq_sum, eq_prev, plus_prev2,
        min(pos, 6) / 6, min(from_bottom, 6) / 6, 1.0 if from_bottom == 0 else 0.0, 1.0 if from_bottom == 1 else 0.0,
        sum(p.ry for p in r) / len(r),
        first.x, min(1.0, letters(label) / 30), 1.0 if letters(label) == 0 else 0.0,
        1.0 if '%' in txt else 0.0, 1.0 if ':' in txt else 0.0, 1.0 if DATE_RE.search(txt) else 0.0,
        1.0 if label.upper() == label and letters(label) > 2 else 0.0,
        max(p.h for p in r) / mh,
        1.0 if prev is not None and not row_amounts(prev) else 0.0,
        1.0 if prev is not None and letters(row_text(prev)) <= 22 and not row_amounts(prev) else 0.0,
        1.0 if nxt is not None and not row_amounts(nxt) else 0.0,
        len(r) / 6, 1.0 if abs(last) < 1e-9 else 0.0,
        1.0 if abs(last - round(last)) < 1e-9 else 0.0,
        min(len(amount_rows), 20) / 20,
        1.0 if k == len(rows) - 1 else 0.0,
        (r[0].x - min(p.x for rr in rows for p in rr)),
        1.0,
    ]
    assert len(num) == ROLE_NUM, len(num)
    for i, v in enumerate(num):
        if v:
            feat[o + i] = float(v)
    return feat
