"""Trains the bill model and writes assets/models/bill_model.json.

    python3 tool/bill_model/train.py DATA_DIR OUT_JSON

DATA_DIR holds billsNN.jsonl from build_data.sh (seed 90 is kept back for checking).
Only numpy is used; the app runs the same small networks in lib/engine/bill_model.dart.
"""
import base64
import glob
import json
import re
import math
import os
import random
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import features as F  # noqa: E402

ROLE_OF = {'item': 'item', 'discount': 'discount', 'subtotal': 'subtotal', 'tax': 'tax', 'total': 'total', 'paid': 'paid',
           'other_amount': 'other', 'text': 'text', 'table_header': 'text', 'label_top': 'text'}

# ------------------------------------------------------------------ labels for the pieces the reader found


def label_pieces(bill, lines):
    """GT row for each OCR line (index-aligned): row number, -1 junk."""
    cells = bill['cells']
    out = []
    for d in lines:
        x0, y0, x1, y1 = d['x'], d['y'], d['x'] + d['w'], d['y'] + d['h']
        area = max(1e-9, (x1 - x0) * (y1 - y0))
        best, row = 0.0, -1
        for c in cells:
            b = c['box']
            iw = min(x1, b[2]) - max(x0, b[0])
            ih = min(y1, b[3]) - max(y0, b[1])
            if iw <= 0 or ih <= 0:
                continue
            v = iw * ih / area
            if v > best:
                best, row = v, c['row']
        out.append(row if best >= .35 else -1)
    return out

# ------------------------------------------------------------------ Android (ML Kit) style changes


def android_style(r, lines, rows):
    lines = [dict(d) for d in lines]
    rows = list(rows)
    out_l, out_r = [], []
    flat = r.random() < .25  # some phones report no tilt at all
    for d, g in zip(lines, rows):
        if r.random() < .02:
            continue  # missed piece
        t = d['text']
        if flat or (len(t) < 12 and r.random() < .8) or r.random() < .3:
            d['a'] = 0.0
        elif r.random() < .3:
            d['a'] += r.gauss(0, .02)  # noisy tilt
        # split "Total   588.00" style pieces into label and amount
        am = list(F.MONEY_RE.finditer(t))
        if am and F.letters(t[:am[-1].start()]) >= 2 and r.random() < .7:
            cut = am[-1].start()
            k = cut / max(len(t), 1)
            a = dict(d, text=t[:cut].strip(), w=d['w'] * k * .9)
            b = dict(d, text=t[cut:].strip(), x=d['x'] + d['w'] * k, w=d['w'] * (1 - k))
            out_l += [a, b]
            out_r += [g, g]
            continue
        out_l.append(d)
        out_r.append(g)
    # a narrow number column read as one sideways line
    if r.random() < .3:
        short = [d for d in out_l if len(d['text']) <= 3 and any(ch.isdigit() for ch in d['text'])]
        if len(short) >= 3:
            xs = sorted(d['x'] for d in short)
            x = xs[len(xs) // 2]
            col = [d for d in short if abs(d['x'] - x) < .02]
            if len(col) >= 3:
                y0 = min(d['y'] for d in col)
                y1 = max(d['y'] + d['h'] for d in col)
                junk = r.choice(['Š----g-', '---', 'l1l1', '|||', '-.-.-', 'a8ty'])
                out_l.append({'text': junk, 'x': x - .005, 'y': y0, 'w': .03, 'h': y1 - y0, 'page': 0, 'a': 1.56, 'ar': col[0]['ar']})
                out_r.append(-1)
    return out_l, out_r

# ------------------------------------------------------------------ datasets


def bill_examples(bill, r, android):
    lines = [d for d in bill['ocr'] if (d.get('text') or '').strip()]
    gt = label_pieces(bill, lines)
    if android:
        lines, gt = android_style(r, lines, gt)
    for i, d in enumerate(lines):
        d['_gt'] = gt[i]
    pages = F.prepare(lines)
    pair_x, pair_y, role_x, role_y = [], [], [], []
    for on, mh, sk in pages:
        gmap = {p.i: lines[p.i]['_gt'] for p in on}
        for a, b in F.pair_candidates(on, mh):
            ga, gb = gmap[a.i], gmap[b.i]
            pair_x.append(F.pair_features(a, b, on, mh, sk))
            pair_y.append(1.0 if ga >= 0 and ga == gb else 0.0)
        # rows as the truth groups them (junk on its own)
        groups = {}
        for p in on:
            g = gmap[p.i]
            groups.setdefault(g if g >= 0 else ('j', p.i), []).append(p)
        rows = [sorted(v, key=lambda p: p.rx) for v in groups.values()]
        keys = list(groups.keys())
        order = sorted(range(len(rows)), key=lambda k: sum(p.ry for p in rows[k]) / len(rows[k]))
        rows = [rows[k] for k in order]
        keys = [keys[k] for k in order]
        ams = [F.row_amounts(rw) for rw in rows]
        for k, rw in enumerate(rows):
            if not ams[k]:
                continue
            g = keys[k]
            role = ROLE_OF[bill['rows'][g]['role']] if isinstance(g, int) else 'text'
            role_x.append(F.role_features(rows, k, mh, ams))
            role_y.append(F.ROLES.index(role))
    return pair_x, pair_y, role_x, role_y


def load(files, r, android_share):
    PX, PY, RX, RY = [], [], [], []
    bills = []
    for f in files:
        for line in open(f):
            b = json.loads(line)
            # Older data named some charges "Deposit"/"Estimate"; real bills use those words for money paid, so skip them.
            if any(b['rows'][c['row']]['role'] == 'item' and re.search(r'deposit|estimate', c['text'], re.I) for c in b['cells']):
                continue
            bills.append(b)
    for b in bills:
        px, py, rx, ry = bill_examples(b, r, r.random() < android_share)
        PX += px; PY += py; RX += rx; RY += ry
    return bills, np.array(PX, dtype=np.float32), np.array(PY, dtype=np.float32), RX, np.array(RY)

# ------------------------------------------------------------------ tiny networks in numpy


def adam_train(params, grad_fn, n, epochs, batch, lr, r, l2=1e-5):
    m = {k: np.zeros_like(v) for k, v in params.items()}
    v2 = {k: np.zeros_like(v) for k, v in params.items()}
    t = 0
    idx = np.arange(n)
    for ep in range(epochs):
        np.random.default_rng(r.randint(0, 1 << 30)).shuffle(idx)
        tot = 0.0
        for s in range(0, n, batch):
            bi = idx[s:s + batch]
            loss, g = grad_fn(params, bi)
            tot += loss * len(bi)
            t += 1
            for k in params:
                gk = g[k] + l2 * params[k]
                m[k] = .9 * m[k] + .1 * gk
                v2[k] = .999 * v2[k] + .001 * gk * gk
                mh = m[k] / (1 - .9 ** t)
                vh = v2[k] / (1 - .999 ** t)
                params[k] -= lr * mh / (np.sqrt(vh) + 1e-8)
        print(f'  epoch {ep + 1}: loss {tot / n:.4f}', flush=True)
    return params


def train_pairs(X, Y, r):
    mu = X.mean(0)
    sd = X.std(0) + 1e-6
    sd[-1] = 1.0; mu[-1] = 0.0
    Xn = (X - mu) / sd
    H = 32
    rng = np.random.default_rng(1)
    p = {'w1': (rng.standard_normal((X.shape[1], H)) * math.sqrt(2 / X.shape[1])).astype(np.float32), 'b1': np.zeros(H, np.float32),
         'w2': (rng.standard_normal((H, H)) * math.sqrt(2 / H)).astype(np.float32), 'b2': np.zeros(H, np.float32),
         'w3': (rng.standard_normal((H, 1)) * math.sqrt(1 / H)).astype(np.float32), 'b3': np.zeros(1, np.float32)}

    def grad(p, bi):
        x, y = Xn[bi], Y[bi][:, None]
        h1 = np.maximum(0, x @ p['w1'] + p['b1'])
        h2 = np.maximum(0, h1 @ p['w2'] + p['b2'])
        z = h2 @ p['w3'] + p['b3']
        pr = 1 / (1 + np.exp(-z))
        loss = float(-np.mean(y * np.log(pr + 1e-7) + (1 - y) * np.log(1 - pr + 1e-7)))
        dz = (pr - y) / len(bi)
        g = {'w3': h2.T @ dz, 'b3': dz.sum(0)}
        dh2 = (dz @ p['w3'].T) * (h2 > 0)
        g['w2'] = h1.T @ dh2; g['b2'] = dh2.sum(0)
        dh1 = (dh2 @ p['w2'].T) * (h1 > 0)
        g['w1'] = x.T @ dh1; g['b1'] = dh1.sum(0)
        return loss, g
    p = adam_train(p, grad, len(Xn), 8, 512, 2e-3, r)
    p['mu'] = mu.astype(np.float32); p['sd'] = sd.astype(np.float32)
    return p


def pair_prob(p, X):
    x = (X - p['mu']) / p['sd']
    h1 = np.maximum(0, x @ p['w1'] + p['b1'])
    h2 = np.maximum(0, h1 @ p['w2'] + p['b2'])
    return (1 / (1 + np.exp(-(h2 @ p['w3'] + p['b3']))))[:, 0]


def densify(rows):
    X = np.zeros((len(rows), F.ROLE_DIM), np.float32)
    for i, d in enumerate(rows):
        for k, v in d.items():
            X[i, k] = v
    return X


def train_roles(RX, RY, r):
    H = 64
    C = len(F.ROLES)
    rng = np.random.default_rng(2)
    p = {'w1': (rng.standard_normal((F.ROLE_DIM, H)) * math.sqrt(2 / 200)).astype(np.float32), 'b1': np.zeros(H, np.float32),
         'w2': (rng.standard_normal((H, C)) * math.sqrt(1 / H)).astype(np.float32), 'b2': np.zeros(C, np.float32)}
    counts = np.bincount(RY, minlength=C).astype(np.float32)
    cw = (counts.sum() / (C * np.maximum(counts, 1))) ** .5
    print('  role counts', dict(zip(F.ROLES, counts.astype(int))))

    def grad(p, bi):
        x = densify([RX[i] for i in bi])
        y = RY[bi]
        h = np.maximum(0, x @ p['w1'] + p['b1'])
        z = h @ p['w2'] + p['b2']
        z -= z.max(1, keepdims=True)
        e = np.exp(z)
        pr = e / e.sum(1, keepdims=True)
        w = cw[y]
        loss = float(-np.mean(w * np.log(pr[np.arange(len(y)), y] + 1e-7)))
        dz = pr.copy()
        dz[np.arange(len(y)), y] -= 1
        dz *= (w / len(y))[:, None]
        g = {'w2': h.T @ dz, 'b2': dz.sum(0)}
        dh = (dz @ p['w2'].T) * (h > 0)
        g['w1'] = x.T @ dh; g['b1'] = dh.sum(0)
        return loss, g
    return adam_train(p, grad, len(RY), 10, 256, 2e-3, r, l2=2e-5)


def role_prob(p, RX):
    x = densify(RX)
    h = np.maximum(0, x @ p['w1'] + p['b1'])
    z = h @ p['w2'] + p['b2']
    z -= z.max(1, keepdims=True)
    e = np.exp(z)
    return e / e.sum(1, keepdims=True)

# ------------------------------------------------------------------ whole-bill check (simple version of the app's assembly)


def read_bill(lines, pp, rp):
    pages = F.prepare([d for d in lines if (d.get('text') or '').strip()])
    items, totals = [], []
    for on, mh, sk in pages:
        cache = {}

        def prob(a, b):
            return float(pair_prob(pp, np.array([F.pair_features(a, b, on, mh, sk)], np.float32))[0])
        cands = F.pair_candidates(on, mh)
        if cands:
            P = pair_prob(pp, np.array([F.pair_features(a, b, on, mh, sk) for a, b in cands], np.float32))
            for (a, b), v in zip(cands, P):
                cache[(a.i, b.i)] = float(v)
        rows = F.group_rows(on, mh, sk, lambda a, b: cache.get((a.i, b.i), 0.0))
        ams = [F.row_amounts(rw) for rw in rows]
        ks = [k for k in range(len(rows)) if ams[k]]
        if not ks:
            continue
        R = role_prob(rp, [F.role_features(rows, k, mh, ams) for k in ks])
        for k, pr in zip(ks, R):
            role = F.ROLES[int(pr.argmax())]
            if role in ('item', 'discount'):
                items.append(round(ams[k][-1], 2))
            elif role == 'total':
                totals.append(abs(round(ams[k][-1], 2)))
    total = max(totals) if totals else None
    return items, total


def bill_ok(bill, items, total):
    t = bill['truth']
    want = sorted([round(i, 2) for i in t['items']] + ([round(t['discount'], 2)] if t['discount'] else []))
    got = sorted(items)
    same_items = len(want) == len(got) and all(abs(a - b) < .015 for a, b in zip(want, got))
    same_total = total is not None and abs(total - round(t['total'], 2)) < .015
    return same_items, same_total


def b64(a):
    return base64.b64encode(np.ascontiguousarray(a, dtype='<f4').tobytes()).decode()


def main():
    data, out = sys.argv[1], sys.argv[2]
    r = random.Random(7)
    train_files = sorted(f for f in glob.glob(os.path.join(data, 'bills*.jsonl')) if not f.endswith('bills90.jsonl') and not f.endswith('bills3.jsonl'))
    print('train files', [os.path.basename(f) for f in train_files], flush=True)
    bills, PX, PY, RX, RY = load(train_files, r, .45)
    print(f'{len(bills)} bills, {len(PY)} pairs ({PY.mean():.2%} same row), {len(RY)} rows with prices', flush=True)
    print('training same-row model', flush=True)
    pp = train_pairs(PX, PY, r)
    print('training row-type model', flush=True)
    rp = train_roles(RX, RY, r)

    vf = os.path.join(data, 'bills90.jsonl')
    while not os.path.exists(vf) or os.path.exists(os.path.join(data, 'ocr90.jsonl')):  # still being built
        import time
        time.sleep(20)
    val = [json.loads(l) for l in open(vf)]
    for android in (False, True):
        rr = random.Random(11)
        vx, vy, rx, ry = [], [], [], []
        for b in val:
            a, b2, c, d = bill_examples(b, rr, android)
            vx += a; vy += b2; rx += c; ry += d
        pa = pair_prob(pp, np.array(vx, np.float32)) > .5
        ra = role_prob(rp, rx).argmax(1)
        print(f'check ({"Android style" if android else "iPhone style"}): same-row {np.mean(pa == (np.array(vy) > .5)):.4f}, '
              f'row type {np.mean(ra == np.array(ry)):.4f}')
    ok_items = ok_total = ok_both = 0
    for b in val:
        items, total = read_bill(b['ocr'], pp, rp)
        si, st = bill_ok(b, items, total)
        ok_items += si; ok_total += st; ok_both += si and st
    n = len(val)
    print(f'whole bills (iPhone style): items right {ok_items / n:.1%}, total right {ok_total / n:.1%}, both {ok_both / n:.1%}')

    model = {'version': 1, 'pair': {k: b64(v) for k, v in pp.items()}, 'pair_shape': [F.PAIR_N, 32, 32],
             'role': {k: b64(v) for k, v in rp.items()}, 'role_shape': [F.ROLE_DIM, 64, len(F.ROLES)], 'roles': F.ROLES,
             'buckets': [F.NG_B, F.W_B, F.CTX_B, F.ROLE_NUM]}
    os.makedirs(os.path.dirname(out), exist_ok=True)
    json.dump(model, open(out, 'w'))
    print('wrote', out, os.path.getsize(out) // 1024, 'KB')
    import pickle
    pickle.dump((pp, rp), open(os.path.join(data, 'model.pkl'), 'wb'))


if __name__ == '__main__':
    main()
