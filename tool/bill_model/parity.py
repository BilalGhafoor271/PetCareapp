"""Writes test/fixtures/bill_model_parity.json: what the Python features and model give for some
saved bills, so test/bill_model_test.dart can check the Dart copy gives the same.

    python3 tool/bill_model/parity.py assets/models/bill_model.json
"""
import base64
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import features as F  # noqa: E402

APP = os.path.join(HERE, '..', '..')
FIXTURES = ['bill_photo_tilted_ocr.json', 'bill_android_handwriting_ocr.json', 'bill_android_angled_ocr.json',
            'bill_android_receipt_ocr.json']


def load(path):
    j = json.load(open(path))

    def f(b):
        return np.frombuffer(base64.b64decode(b), dtype='<f4').astype(np.float64)
    p, r = j['pair'], j['role']
    a, b, c = j['pair_shape']
    pair = {'mu': f(p['mu']), 'sd': f(p['sd']), 'w1': f(p['w1']).reshape(a, b), 'b1': f(p['b1']), 'w2': f(p['w2']).reshape(b, c),
            'b2': f(p['b2']), 'w3': f(p['w3']).reshape(c, 1), 'b3': f(p['b3'])}
    d, e, g = j['role_shape']
    role = {'w1': f(r['w1']).reshape(d, e), 'b1': f(r['b1']), 'w2': f(r['w2']).reshape(e, g), 'b2': f(r['b2'])}
    return pair, role, j['roles']


def pair_prob(p, x):
    x = (np.array(x) - p['mu']) / p['sd']
    h = np.maximum(0, x @ p['w1'] + p['b1'])
    h = np.maximum(0, h @ p['w2'] + p['b2'])
    return float(1 / (1 + np.exp(-(h @ p['w3'] + p['b3'])[0])))


def role_probs(p, feat):
    x = np.zeros(p['w1'].shape[0])
    for k, v in feat.items():
        x[k] = v
    h = np.maximum(0, x @ p['w1'] + p['b1'])
    z = h @ p['w2'] + p['b2']
    e = np.exp(z - z.max())
    return (e / e.sum()).tolist()


def main():
    pair, role, roles = load(sys.argv[1])
    out = []
    for name in FIXTURES:
        lines = json.load(open(os.path.join(APP, 'test', 'fixtures', name)))
        pages = F.prepare(lines)
        for on, mh, sk in pages:
            cands = F.pair_candidates(on, mh)
            feats = [F.pair_features(a, b, on, mh, sk) for a, b in cands]
            probs = {(a.i, b.i): pair_prob(pair, f) for (a, b), f in zip(cands, feats)}
            rows = F.group_rows(on, mh, sk, lambda a, b: probs.get((a.i, b.i), 0.0))
            ams = [F.row_amounts(r) for r in rows]
            role_rows = []
            for k in range(len(rows)):
                if not ams[k]:
                    continue
                feat = F.role_features(rows, k, mh, ams)
                pr = role_probs(role, feat)
                role_rows.append({'k': k, 'feat': {str(i): v for i, v in sorted(feat.items())}, 'type': roles[int(np.argmax(pr))],
                                  'probs': pr})
            out.append({'fixture': name, 'mh': mh, 'skew': sk,
                        'pairs': [{'a': a.i, 'b': b.i, 'f': f, 'p': probs[(a.i, b.i)]} for (a, b), f in zip(cands, feats)],
                        'rows': [F.row_text(r) for r in rows], 'roles': role_rows})
    path = os.path.join(APP, 'test', 'fixtures', 'bill_model_parity.json')
    json.dump(out, open(path, 'w'))
    print('wrote', path, os.path.getsize(path) // 1024, 'KB')


if __name__ == '__main__':
    main()
