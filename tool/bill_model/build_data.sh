#!/bin/sh
# Makes N fake bills in OUT (seed SEED), reads them with Apple Vision, and keeps only the JSON.
#   sh tool/bill_model/build_data.sh OUT N SEED OCR_BINARY
set -e
OUT=$1; N=$2; SEED=$3; OCR=$4
HERE=$(cd "$(dirname "$0")" && pwd)
python3 "$HERE/make_bills.py" "$OUT/raw$SEED" "$N" "$SEED"
"$OCR" "$OUT/raw$SEED" > "$OUT/ocr$SEED.jsonl"
python3 - "$OUT/raw$SEED" "$OUT/ocr$SEED.jsonl" "$OUT/bills$SEED.jsonl" <<'PY'
import json, os, sys
raw, ocr, out = sys.argv[1:]
with open(out, 'w') as o:
    for line in open(ocr):
        d = json.loads(line)
        name = d['file'].rsplit('.', 1)[0]
        meta = json.load(open(os.path.join(raw, name + '.json')))
        meta['ocr'] = d['lines']
        meta['id'] = name
        o.write(json.dumps(meta) + '\n')
PY
# keep a few pictures for looking at, drop the rest (they are large)
find "$OUT/raw$SEED" -name '*.jpg' | sort | tail -n +21 | xargs rm -f
rm -f "$OUT/ocr$SEED.jsonl"
