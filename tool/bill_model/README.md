# Bill model

A small model that runs on the phone (no internet) and helps read bill photos. The phone's own text
reader (Apple Vision / ML Kit) still reads the words; the model then decides

1. which pieces of text sit on the same row (a small network scores each pair, then rows are joined), and
2. what each row with a price is: item, discount, subtotal, tax, total, paid, other or text.

The app (`lib/engine/bill_model.dart`, loaded by `BillReader.model()`) runs it, then `BillExplainer`
explains the rows. The word rules also read the bill, and the app keeps the model's reading unless only
the rules' reading adds up to the printed total.

It is trained only on made-up bills: drawn, photographed-looking pictures read by Apple Vision. Real bills
are kept for testing (`test/fixtures/bill_android_*`), never for training.

## Files

| File | What it does |
|---|---|
| `make_bills.py` | Draws made-up bills (many layouts, fonts, handwriting, tilt, bends, shadows) with the answer for each |
| `ocr_vision.swift` | Mac command that reads pictures with Apple Vision, the same way the iPhone app does |
| `build_data.sh` | Makes N bills, reads them, and writes `billsSEED.jsonl` |
| `features.py` | What the model looks at. `lib/engine/bill_model.dart` must compute exactly the same |
| `train.py` | Trains both parts (numpy only) and writes `assets/models/bill_model.json` |
| `parity.py` | Writes `test/fixtures/bill_model_parity.json`, so `test/bill_model_test.dart` checks the Dart copy matches |
| `scorecard_test.dart` | Scores rules, model and the app's way on held-out bills |

## Rebuild

```sh
swiftc -O tool/bill_model/ocr_vision.swift -o /tmp/ocr_vision
for s in 10 11 12 13 14 15 16 17; do sh tool/bill_model/build_data.sh /tmp/bm 1000 $s /tmp/ocr_vision; done
sh tool/bill_model/build_data.sh /tmp/bm 800 90 /tmp/ocr_vision      # held out, for checking only
python3 tool/bill_model/train.py /tmp/bm assets/models/bill_model.json
python3 tool/bill_model/parity.py assets/models/bill_model.json
flutter test test/bill_model_test.dart
BILL_EVAL=/tmp/bm/bills90.jsonl flutter test tool/bill_model/scorecard_test.dart
```

Needs Python 3 with numpy and Pillow, and a Mac for the Vision reader. Any change to `features.py` must be
made in `bill_model.dart` too; the parity test fails otherwise.
