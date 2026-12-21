import 'dart:math' as math;

import 'bill_model.dart';
import 'bill_terms.dart';

export 'bill_terms.dart' show BillKind, BillKindText, BillTerm;

/// One line of text read from a photo or PDF, with its box on the page (0..1, top-left origin).
class OcrLine {
  const OcrLine(this.text, {this.x = 0, this.y = 0, this.w = 1, this.h = .02, this.page = 0, this.angle = 0, this.aspect = .707});
  final String text;
  final double x, y, w, h;
  final int page;

  /// Tilt of the text line in radians (y pointing down; > 0 = slopes down to the right).
  final double angle;

  /// Page width / height, to turn the 0..1 box into real proportions.
  final double aspect;

  factory OcrLine.fromMap(Map<dynamic, dynamic> m) {
    double d(String k, double or) => (m[k] as num?)?.toDouble() ?? or;
    return OcrLine(
      '${m['text'] ?? ''}',
      x: d('x', 0),
      y: d('y', 0),
      w: d('w', 1),
      h: d('h', .02),
      page: (m['page'] as num?)?.toInt() ?? 0,
      angle: d('a', 0),
      aspect: d('ar', .707),
    );
  }
}

/// One explained line of the bill.
class BillItem {
  BillItem({
    required this.raw,
    required this.name,
    required this.amount,
    required this.kind,
    required this.title,
    required this.plain,
    this.term,
    this.qty,
    this.strength,
    this.extra,
    this.sure = true,
  });

  /// The text as printed on the bill.
  final String raw;

  /// The bill's own words for it, cleaned (no price or codes).
  final String name;
  final double amount;
  final BillKind kind;

  /// Plain name, e.g. "Blood count".
  final String title;

  /// One or two sentences in plain words.
  final String plain;
  final BillTerm? term;
  final int? qty;

  /// e.g. "16 mg"
  final String? strength;

  /// e.g. "Given as an injection."
  final String? extra;

  /// False when the line was not in the dictionary and the kind is only a guess.
  final bool sure;
}

/// Everything learned from one bill.
class BillResult {
  BillResult({required this.items, this.total, this.tax, this.subtotal, this.paid, this.date, this.clinic, this.unreadable = const []});

  /// Charged lines and discounts (discounts have a negative amount).
  final List<BillItem> items;
  final double? total, tax, subtotal, paid;
  final String? date, clinic;

  /// Lines with a price whose words could not be read.
  final List<String> unreadable;

  List<BillItem> get charges => items.where((i) => i.amount > 0).toList();
  List<BillItem> get discounts => items.where((i) => i.amount < 0).toList();
  List<BillItem> get unsure => charges.where((i) => !i.sure).toList();
  double get itemsSum => items.fold(0.0, (a, b) => a + b.amount);

  /// The amount to pay: the printed total, or the sum of lines when no total was found.
  double get grandTotal => total ?? (itemsSum + (tax ?? 0));

  bool get isEmpty => items.isEmpty && total == null;

  /// Do the lines add up to the printed total? (null when there is no total to check against)
  bool? get addsUp {
    if (total == null || items.isEmpty) return null;
    final t = total!, tol = BillExplainer.slack(items.length);
    bool near(double v) => (v - t).abs() <= tol;
    // nothing charged, or a "tax" of half the bill or more: a misreading, not a bill that adds up
    if (charges.isEmpty || itemsSum <= 0) return false;
    return near(itemsSum) || (tax != null && tax! < t.abs() * .5 && near(itemsSum + tax!));
  }

  /// Money per kind (charges only), biggest first.
  List<(BillKind, double)> get byKind {
    final m = <BillKind, double>{};
    for (final i in charges) {
      m[i.kind] = (m[i.kind] ?? 0) + i.amount;
    }
    return m.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// The Money tab category the bill mostly belongs to.
  String get moneyCategory => byKind.isEmpty ? 'vet' : byKind.first.$1.moneyCategory;

  BillItem? get biggest => charges.isEmpty ? null : (charges.toList()..sort((a, b) => b.amount.compareTo(a.amount))).first;
}

/// Turns the text of a pet clinic bill into plain-language explanations. Runs fully on the phone.
class BillExplainer {
  BillExplainer._();

  // ---------------------------------------------------------------- 1 · rows from OCR lines

  /// Puts lines that sit at the same height back into one row ("Item ...... 12.00"),
  /// because text readers often split the name and the price into separate pieces.
  /// A photo taken at a slight angle is straightened first (using the tilt of the text lines),
  /// otherwise a price on the right would land on the row below its name.
  static List<String> rows(List<OcrLine> lines) {
    var ls = lines.where((l) => l.text.trim().isNotEmpty).toList();
    // Drop pieces that run sideways or are far taller than the page's lines. Android's reader
    // sometimes reads a narrow column (e.g. "Qty") as one vertical line spanning many rows,
    // which would otherwise pull all those rows into one.
    double median(List<double> v) => (v..sort())[v.length ~/ 2];
    final keep = <OcrLine>[];
    for (final page in ls.map((l) => l.page).toSet()) {
      final onPage = ls.where((l) => l.page == page).toList();
      final mh = median([for (final l in onPage) l.h]), ma = median([for (final l in onPage) l.angle]);
      keep.addAll(onPage.where((l) => onPage.length < 4 || ((l.angle - ma).abs() < .6 && l.h < 4 * mh)));
    }
    ls = keep;
    // straightened centre of each line, per page
    final pos = <OcrLine, (double, double)>{};
    final lineH = <OcrLine, double>{}; // usual line height on the line's page
    for (final page in ls.map((l) => l.page).toSet()) {
      final onPage = ls.where((l) => l.page == page).toList();
      // Short pieces such as prices often report no tilt, so measure it on the longer lines.
      var tilts = [
        for (final l in onPage)
          if (l.text.trim().length >= 12) l.angle,
      ]..sort();
      if (tilts.length < 3) {
        tilts = [
          for (final l in onPage)
            if (l.text.trim().length >= 4) l.angle,
        ]..sort();
      }
      var skew = tilts.isEmpty ? 0.0 : tilts[tilts.length ~/ 2];
      if (skew.abs() < .004 || skew.abs() > .35) skew = 0; // ignore tiny or nonsense tilts (> 20°)
      // The reader often reports a photo's lines as flat even when the page is a little turned, so
      // the prices on the right drift up or down against their names. Also try small tilts and keep
      // the one that puts the most prices level with a name.
      final pageH = median([for (final l in onPage) l.h]);
      final prices = [
        for (final l in onPage)
          if (l.x + l.w / 2 > .45 && _moneyRe.hasMatch(l.text) && _letters(l.text) <= 3) l,
      ];
      final names = [
        for (final l in onPage)
          if (l.x + l.w / 2 < .45 && _letters(l.text) >= 3) l,
      ];
      if (prices.length >= 3 && names.length >= 3) {
        double misfit(double t) {
          final (c, n) = (math.cos(-t), math.sin(-t));
          double y(OcrLine l) => (l.x + l.w / 2) * l.aspect * n + (l.y + l.h / 2) * c;
          final ny = [for (final l in names) y(l)];
          var sum = 0.0;
          for (final p in prices) {
            final py = y(p);
            sum += math.min(1.0, ny.map((v) => (v - py).abs()).reduce(math.min) / pageH);
          }
          return sum;
        }

        final now = misfit(skew);
        final costs = <(double, double)>[for (var t = -.06; t <= .0601; t += .002) (t, misfit(t))];
        final low = costs.map((c) => c.$2).reduce(math.min);
        if (low < now * .7) {
          // Turning far enough lines every price up with the next row's name too, so of the tilts
          // that fit about as well as the best, take the one closest to the measured tilt.
          final good = costs.where((c) => c.$2 <= low * 1.25 + .3).toList()..sort((a, b) => (a.$1 - skew).abs().compareTo((b.$1 - skew).abs()));
          skew = good.first.$1;
        }
      }
      final (cs, sn) = (math.cos(-skew), math.sin(-skew));
      for (final l in onPage) {
        final cx = (l.x + l.w / 2) * l.aspect, cy = l.y + l.h / 2;
        pos[l] = (cx * cs - cy * sn, cx * sn + cy * cs);
      }
      for (final l in onPage) {
        lineH[l] = pageH;
      }
    }
    ls.sort((a, b) => a.page != b.page ? a.page.compareTo(b.page) : pos[a]!.$2.compareTo(pos[b]!.$2));
    final rows = <List<OcrLine>>[];
    for (final l in ls) {
      final cy = pos[l]!.$2;
      final last = rows.isEmpty ? null : rows.last;
      if (last != null && last.first.page == l.page) {
        final ry = last.map((e) => pos[e]!.$2).reduce((a, b) => a + b) / last.length;
        // A tall piece (handwriting, a big heading) must not pull in the rows around it, so use the
        // smaller of the two heights, but never less than the page's usual line height.
        final rh = last.map((e) => e.h).reduce(math.max);
        if ((cy - ry).abs() < .55 * math.max(lineH[l]!, math.min(rh, l.h))) {
          last.add(l);
          continue;
        }
      }
      rows.add([l]);
    }
    return [for (final r in rows) (r..sort((a, b) => pos[a]!.$1.compareTo(pos[b]!.$1))).map((e) => e.text.trim()).join('   ')];
  }

  // ---------------------------------------------------------------- 2 · amounts, dates, row types

  static final _dateRe = RegExp(
    r'\b(\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{4}-\d{2}-\d{2}|\d{1,2}\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?\s+\d{2,4})\b',
    caseSensitive: false,
  );
  static final _timeRe = RegExp(r'\b\d{1,2}:\d{2}(:\d{2})?\s*(am|pm)?\b', caseSensitive: false);
  static final _moneyRe = RegExp(
    r'(\(|-|–|−)?\s*(?:[£$€₹]|rs\.?|pkr|aed|usd|gbp|eur|inr|cad|aud)?\s*(\d{1,3}(?:\.\d{3})+,\d{2}|\d{1,3}(?:,\d{3})+\.\d{2}|\d+[.,]\d{2})(?![\d%])\)?(\s*cr\b)?'
    r'|(\(|-|–|−)?\s*(?:[£$€₹]|rs\.?)\s*(\d{1,3}(?:,\d{3})+|\d+)(?![\d.,%])',
    caseSensitive: false,
  );

  static double _num(String s) {
    var t = s;
    if (RegExp(r'^\d{1,3}(\.\d{3})+,\d{2}$').hasMatch(t)) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d+,\d{2}$').hasMatch(t)) {
      t = t.replaceAll(',', '.');
    } else {
      t = t.replaceAll(',', '');
    }
    return double.tryParse(t) ?? 0;
  }

  /// Bills in whole rupees ("1,500", "Rs. 9,850/-") have no decimals anywhere. When a bill has no
  /// amount with decimals, a whole number at the end of a row inside the table is read as money.
  static List<String> _wholeAmounts(List<String> input) {
    final decimals = RegExp(r'\d[.,]\d{2}(?![\d])');
    if (input.any((r) => decimals.hasMatch(r.replaceAll(_dateRe, ' ').replaceAll(_timeRe, ' ')))) return input;
    final header = RegExp(r'\b(amount|price|rate|rs|pkr|inr|fee|fees|charges?|cost|total)\b', caseSensitive: false);
    final tail = RegExp(r'(^|\s)(-\s*)?((?:rs\.?|pkr|inr|₹|tk|৳)\s*)?(\d{1,3}(?:,\d{3})+|\d{2,5})(\s*/-)?\s*$', caseSensitive: false);
    var inTable = false, found = 0;
    final out = <String>[];
    for (final r in input) {
      final clean = r.replaceAll(_dateRe, ' ').replaceAll(_timeRe, ' ').trimRight();
      final m = tail.firstMatch(clean);
      if (inTable && m != null && _letters(clean.substring(0, m.start)) >= 3 && !_infoRe.hasMatch(clean)) {
        out.add('${clean.substring(0, m.start)}${m.group(1)}${m.group(2) ?? ''}${m.group(3) ?? ''}${m.group(4)}.00');
        found++;
      } else {
        out.add(r);
      }
      if (!inTable && header.hasMatch(r) && m == null) inTable = true;
    }
    return found >= 2 ? out : input;
  }

  /// Every money amount in a row, left to right (negative for "-12.00", "(12.00)" or "12.00 CR").
  static List<double> amountsIn(String row) {
    final clean = row
        .replaceAll(_dateRe, ' ')
        .replaceAll(_timeRe, ' ')
        // the reader saw the decimal point as a dash: "$24-50" is $24.50
        .replaceAllMapped(RegExp(r'([£$€₹]\s?\d{1,6})[-–](\d{2})(?![\d%])'), (m) => '${m.group(1)}.${m.group(2)}');
    return [
      for (final m in _moneyRe.allMatches(clean))
        // groups: 1 sign, 2 number, 3 "CR" | 4 sign, 5 whole number with a currency sign ("Rs 1,000")
        if (m.group(2) != null)
          _num(m.group(2)!) * ((m.group(1) != null || m.group(3) != null) ? -1 : 1)
        else
          _num(m.group(5)!) * (m.group(4) != null ? -1 : 1),
    ];
  }

  static String _withoutAmounts(String row) => row.replaceAll(_dateRe, ' ').replaceAll(_timeRe, ' ').replaceAll(_moneyRe, ' ');

  static int _letters(String s) => RegExp(r'[A-Za-z]').allMatches(s).length;

  static final _subtotalRe = RegExp(r'\bsub[\s-]?total\b|\bnet amount\b|\btotal\s*(ex|excl|excluding|before)\b|\bamount before tax\b', caseSensitive: false);
  static final _taxRe = RegExp(r'\b(vat|gst|hst|pst|qst|sales tax|tax|taxes|mwst|ust|iva|tva)\b', caseSensitive: false);
  static final _payRe = RegExp(
    r'\b(paid|payment|payments|cash|visa|mastercard|master card|amex|maestro|debit card|credit card|card payment|contactless|change due|tendered|received|balance (forward|brought|b/f)|previous balance|amount paid|you paid)\b',
    caseSensitive: false,
  );
  static final _totalRe = RegExp(
    r'\b(grand\s*total|total\s*(due|amount|payable|to pay|inc\w*|incl\w*|gbp|usd|eur|aud|nzd|cad|sgd|aed|inr|pkr|myr|hkd|zar|chf)?|amount\s*(due|payable)|balance\s*(due|outstanding|to pay)?|invoice total|to pay|please pay|current charges|net payable|gesamt\w*|summe|rechnungsbetrag|montant total|importe total|totale)\b',
    caseSensitive: false,
  );
  static final _strongTotalRe = RegExp(r'grand|due|payable|to pay|please pay|inc|current charges|gesamt', caseSensitive: false);

  /// Account lines that are never a charge on this visit, whatever the layout.
  static final _accountRe = RegExp(
    r'\b(previous balance|prior balance|remaining balance|balance forward|brought forward|opening balance|a/r (charges|payment)|deposits?|transaction amount|amount in words)\b',
    caseSensitive: false,
  );

  /// Words that make a minus sign mean money off.
  static final _offRe = RegExp(r'disc|\boff\b|less|promo|refund|credit|rebate|voucher|waiv|deduct|adjust', caseSensitive: false);
  static final _infoRe = RegExp(
    r'\b(invoice|receipt|account|acct|client|owner|patient|pet name|species|breed|tel|phone|fax|email|www\.|http|vat (no|reg|number)|reg(istration)? no|page \d|date|time|ref|reference|order|tax invoice|thank you)\b',
    caseSensitive: false,
  );
  static final _clinicRe = RegExp(r'clinic|hospital|veterinar|\bvets?\b|animal|\bpets?\b|surgery|practice|centre|center|care', caseSensitive: false);
  static final _strengthRe = RegExp(r'(\d+(?:[.,]\d+)?)\s?(mg/ml|mg/kg|mg|mcg|µg|ug|ml|kg|g|iu|units?)\b', caseSensitive: false);
  static final _qtyRe = RegExp(r'(?:\bqty\.?\s*|\bx\s*)(\d{1,3})\b(?!\s*(mg|ml|g|kg|mcg)\b)|\b(\d{1,3})\s*x\b(?!\s*\d)', caseSensitive: false);

  // ---------------------------------------------------------------- 3 · dictionary lookup

  static final List<(BillTerm, List<List<String>>)> _index = [
    for (final t in kBillTerms) (t, [for (final k in t.keys) _tokens(k)]),
  ];

  static List<String> _tokens(String s) => s.toLowerCase().replaceAll("'", '').split(RegExp(r'[^a-z0-9µ]+')).where((t) => t.isNotEmpty).toList();

  /// Generic entries that should lose to a more specific one on the same line ("Cerenia injection" is anti-sickness medicine).
  static const _generic = {
    'Injection',
    'Medicine',
    'Surgery',
    'Vaccine',
    'Blood test',
    'Pet food',
    'Medical supplies',
    'Test done at the clinic',
    'Pet supplies',
    'Antibiotic',
    'Certificate',
    'Hospital stay',
    'Cream, gel or spray for the skin',
  };

  static int _lev(String a, String b, int max) {
    if ((a.length - b.length).abs() > max) return max + 1;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      var best = cur[0];
      for (var j = 1; j <= b.length; j++) {
        cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
        best = math.min(best, cur[j]);
      }
      if (best > max) return max + 1;
      prev = cur;
    }
    return prev[b.length];
  }

  /// How well [key] matches at word [at] of [words] (0 = no match). Small reading mistakes are allowed in longer words.
  static double _matchAt(List<String> words, int at, List<String> key, bool exactOnly) {
    if (at + key.length > words.length) return 0;
    var score = 0.0;
    for (var i = 0; i < key.length; i++) {
      final w = words[at + i], k = key[i];
      if (w == k) {
        score += k.length;
        continue;
      }
      if (exactOnly || k.length < 5 || w.isEmpty || w[0] != k[0]) return 0;
      final maxEdits = k.length >= 10 ? 2 : 1; // brand names are short and close to each other
      final d = _lev(w, k, maxEdits);
      if (d > maxEdits) return 0;
      score += k.length * .8;
    }
    return score;
  }

  /// The best dictionary entry for a line of text, if any. Public for tests and the debug view.
  static BillTerm? lookup(String text) {
    final words = _tokens(text);
    if (words.isEmpty) return null;
    BillTerm? best;
    var bestScore = 0.0;
    for (final (term, keys) in _index) {
      for (var ki = 0; ki < keys.length; ki++) {
        final key = keys[ki];
        if (key.isEmpty) continue;
        final exactOnly = key.length == 1 && (kExactOnly.contains(term.keys[ki]) || key.first.length < 5);
        for (var at = 0; at < words.length; at++) {
          var s = _matchAt(words, at, key, exactOnly);
          if (s == 0) continue;
          s += key.length * 2; // phrases beat single words
          if (_generic.contains(term.name)) s *= .4;
          if (s > bestScore) {
            bestScore = s;
            best = term;
          }
        }
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- 4 · guess for unknown lines

  /// Simple rules for lines that are not in the dictionary: (kind, plain title, explanation).
  /// A line that looks like a medicine is always called "Medicine", even when its name is unknown.
  /// (A small trained model will replace these rules later.)
  static (BillKind, String, String) _guess(String text, String? strength) {
    final t = text.toLowerCase();
    final dose = strength != null && _doseRe.hasMatch(strength);
    if (_foodRe.hasMatch(t) && !dose && !_formRe.hasMatch(t)) return (BillKind.food, 'Food', 'This looks like pet food.');
    if (dose || _formRe.hasMatch(t) || _rxRe.hasMatch(t) || _drugNameRe.hasMatch(t) || RegExp(r'\bdispensed\b').hasMatch(t)) {
      return (
        BillKind.medicine,
        'Medicine',
        'A medicine${strength == null ? '' : ' ($strength)'}. Its name is not in our list yet. Check the label for how to give it, or ask the clinic what it is for.',
      );
    }
    if (RegExp(r'\b(test|panel|screen|profile|assay|level|count|smear|snap|titre|titer|culture|lab)\b').hasMatch(t)) {
      return (BillKind.test, 'Test', 'This looks like a test. Ask the clinic what it checks for.');
    }
    if (RegExp(r'\b(fee|charge|levy|surcharge)\b').hasMatch(t)) return (BillKind.fee, 'Fee', 'An extra fee. Ask the clinic what it covers if it is not clear.');
    return (BillKind.other, '', 'We don\'t know this item yet. Ask the clinic what it was for.');
  }

  /// A medicine strength (not a weight like "12 kg" or "85 g").
  static final _doseRe = RegExp(r'(mg|mcg|µg|ug|iu|unit|ml)', caseSensitive: false);

  /// How a medicine comes: tablets, liquid, drops, injection…
  static final _formRe = RegExp(
    r'\b(tabs?|tablets?|tbl|caps?|capsules?|chewables?|chew tabs?|susp|suspension|syrup|elixir|oral|drops?|ointment|oint|cream|gel|lotion|spray|solution|soln|sol|inj|injection|injectable|vial|amp|ampoule|pipettes?|spot[ -]?on|transdermal|patch|powder|sachets?|granules|paste|dose|doses|bolus|ml bottle)\b',
    caseSensitive: false,
  );

  /// Words that only appear next to medicines.
  static final _rxRe = RegExp(
    r'\b(rx|pom|pom-v|pom v|nfa-vps|prescription|dispensed|medication|medicine|meds|drug|generic|bid|sid|tid|q12h|q24h|q8h|once daily|twice daily)\b',
    caseSensitive: false,
  );

  /// Typical endings of medicine names (amoxi-cillin, enro-floxacin, metroni-dazole, benaze-pril, mel-oxicam…).
  static final _drugNameRe = RegExp(
    r'\b[a-z]{2,}(cillin|mycin|micin|cycline|floxacin|azole|prazole|pril|sartan|olol|dipine|semide|tidine|profen|coxib|oxicam|azepam|zolam|barbital|olone|asone|isone|mab|mectin|endazole|antel|quantel|lamide|amine|idine|pramine|oxetine|tyline|setron|pride|mazine|thiazide|statin|gliptin|flozin|lukast|tadine|zepine|done|terol|sone|oxin|fen|pam|vir)\b',
    caseSensitive: false,
  );

  /// Pet food words and pack weights.
  static final _foodRe = RegExp(
    r'\b(\d+(\.\d+)?\s?kg|\d+\s?x\s?\d+\s?g|bag|pouch(es)?|tins?|cans?|kibble|food|diet|adult|puppy|kitten|senior|chicken|lamb|salmon|beef|turkey|duck|fish|treats?)\b',
    caseSensitive: false,
  );

  // ---------------------------------------------------------------- 5 · put it together

  /// How far the lines may be from the total and still "add up": a cent of rounding per line (at least
  /// 5). Never a percentage: on a big bill that would hide a misread price or a missing line.
  static double slack(int lines) => math.max(.05, .01 * lines);

  /// Reads the bill with the bill model when there is one, and also with the word rules; the model's
  /// reading is kept unless only the rules' reading adds up to the printed total.
  static BillResult fromLines(List<OcrLine> input, {BillModel? model}) {
    final lines = upright(input);
    final byRules = explain(rows(lines));
    if (model == null) return byRules;
    final read = model.read(lines);
    final byModel = explain(read.rows, types: read.types);
    return (byModel.addsUp != true && byRules.addsUp == true) ? byRules : byModel;
  }

  static BillResult fromText(String text) => explain(text.split(RegExp(r'\r?\n')));

  /// Turns a page photographed sideways, upside down or at a steep angle (over 20°) back upright,
  /// using the tilt of its text lines, so the rows can be rebuilt. Smaller tilts are left alone:
  /// [rows] and the bill model straighten those themselves.
  static List<OcrLine> upright(List<OcrLine> lines) {
    final out = <OcrLine>[];
    for (final page in {for (final l in lines) l.page}) {
      final onPage = [
        for (final l in lines)
          if (l.page == page) l,
      ];
      var tilts = [
        for (final l in onPage)
          if (l.text.trim().length >= 8) l.angle,
      ];
      if (tilts.length < 3) tilts = [for (final l in onPage) l.angle];
      if (tilts.isEmpty) {
        out.addAll(onPage);
        continue;
      }
      // the page's turn: the middle of the line angles, measured on the circle (π and -π are the same)
      final sx = tilts.fold(0.0, (a, t) => a + math.cos(t)), sy = tilts.fold(0.0, (a, t) => a + math.sin(t));
      final turn = math.atan2(sy, sx);
      final quarters = (turn / (math.pi / 2)).round();
      final rest = turn - quarters * math.pi / 2;
      if (quarters % 4 == 0 && rest.abs() <= .35) {
        out.addAll(onPage);
        continue;
      }
      final th = quarters * math.pi / 2 + (rest.abs() > .35 ? rest : 0.0);
      final ar = onPage.first.aspect; // page width / height (height = 1)
      final c = math.cos(-th), sn = math.sin(-th);
      final odd = quarters.isOdd;
      final nar = odd ? 1 / ar : ar; // the upright page's width / height
      // a page turned a quarter is as tall as the old one was wide: scale to keep height = 1
      final k = odd ? 1 / ar : 1.0;
      for (final l in onPage) {
        // box centre in units of the page height, around the page centre
        final cx = (l.x + l.w / 2 - .5) * ar, cy = l.y + l.h / 2 - .5;
        final nx = (cx * c - cy * sn) * k, ny = (cx * sn + cy * c) * k;
        // the line's own length and thickness (its box is the line turned by its tilt)
        final a = l.angle - quarters * math.pi / 2, ca = math.cos(a).abs(), sa = math.sin(a).abs();
        var bw = l.w * ar, bh = l.h;
        if (odd) (bw, bh) = (bh, bw);
        final rest2 = a - (rest.abs() > .35 ? rest : 0.0);
        double len = bw, thick = bh;
        if (rest.abs() > .35) {
          final d = ca * ca - sa * sa;
          if (d.abs() > .1) {
            len = ((bw * ca - bh * sa) / d).abs();
            thick = ((bh * ca - bw * sa) / d).abs();
          }
          if (thick <= 0 || thick > bh) thick = math.min(bh, bw) * .5;
          if (len <= 0) len = bw;
        }
        len *= k;
        thick *= k;
        final w = len / nar, h = thick;
        out.add(
          OcrLine(
            l.text,
            x: nx / nar + .5 - w / 2,
            y: ny + .5 - h / 2,
            w: w,
            h: h,
            page: l.page,
            angle: math.atan2(math.sin(rest2), math.cos(rest2)),
            aspect: nar,
          ),
        );
      }
    }
    return out;
  }

  /// [types] (from the bill model, one per input row) says what each row with a price is:
  /// item, discount, subtotal, tax, total, paid, other or text. Without it, words decide.
  static BillResult explain(List<String> input, {List<String?>? types}) {
    input = _wholeAmounts(input);
    // Join a name-only row with a price-only row right under it.
    final rowsIn = <String>[];
    final typesIn = <String?>[];
    for (var n = 0; n < input.length; n++) {
      final r = input[n].trim();
      if (r.isEmpty) continue;
      final type = types == null ? null : types[n];
      if (rowsIn.isNotEmpty && _letters(_withoutAmounts(r)) == 0 && amountsIn(r).isNotEmpty) {
        // Skip back over quantity-only rows ("1", "14") to the name ("Name / Qty / Price" read as columns).
        var k = rowsIn.length - 1;
        while (k > 0 && k >= rowsIn.length - 2 && RegExp(r'^\d{1,3}$').hasMatch(rowsIn[k])) {
          k--;
        }
        final prev = rowsIn[k];
        if (amountsIn(prev).isEmpty && _letters(prev) >= 3 && !_infoRe.hasMatch(prev)) {
          final qty = rowsIn.sublist(k + 1).join(' ');
          rowsIn
            ..removeRange(k, rowsIn.length)
            ..add([prev, if (qty.isNotEmpty && qty != '1') 'x$qty', r].join('   '));
          typesIn
            ..removeRange(k, typesIn.length)
            // the model saw the price alone and may have called it "text"; with its name back, let the words decide
            ..add(type == 'text' ? null : type);
          continue;
        }
      }
      rowsIn.add(r);
      typesIn.add(type);
    }

    final items = <BillItem>[], unreadable = <String>[];
    final totals = <(double, bool)>[]; // (amount, strong)
    double? tax, subtotal, paid;
    String? date, clinic;
    var seenItem = false, taxIncluded = false;

    for (var i = 0; i < rowsIn.length; i++) {
      final row = rowsIn[i];
      date ??= _dateRe.firstMatch(row)?.group(0);
      final amounts = amountsIn(row);
      final words = _withoutAmounts(row);
      final letters = _letters(words);
      var lower = row.toLowerCase();
      // A short label carried over from the line above, e.g. "Subtotal (excl" then "GST):   607.38".
      if (i > 0 && letters <= 6 && amounts.isNotEmpty && amountsIn(rowsIn[i - 1]).isEmpty && _letters(rowsIn[i - 1]) <= 22) {
        final above = rowsIn[i - 1].toLowerCase();
        if (_subtotalRe.hasMatch(above) || _totalRe.hasMatch(above) || _taxRe.hasMatch(above)) lower = '$above $lower';
      }

      if (amounts.isEmpty) {
        // the clinic name: an early line such as "Oakfield Pet Hospital" (only the first piece, a big title can swallow the address)
        final head = row.split(RegExp(r'\s{3,}')).first.trim();
        if (clinic == null &&
            !seenItem &&
            i < 6 &&
            _letters(head) >= 4 &&
            _clinicRe.hasMatch(head) &&
            !_infoRe.hasMatch(head) &&
            !RegExp(r'^[A-Za-z][A-Za-z ]{0,14}:').hasMatch(head)) {
          clinic = head;
        }
        continue;
      }
      var amount = amounts.last;
      // "Torsionsoperation: Hund - 670,01": a dash between the words and the price is not a minus sign.
      if (amount < 0 && RegExp(r'[A-Za-z)]\s*[-–]\s+[£$€₹]?\s*\d[\d.,]*\s*$').hasMatch(row) && !_offRe.hasMatch(words)) amount = -amount;
      var term = lookup(words);
      // Only a generic word matched ("tablets", "injection"), or "Dispensed: <name>": the name itself is unknown.
      if (term?.name == 'Medicine' ||
          term?.name == 'Injection' ||
          (term?.name == 'Dispensing fee' && RegExp(r'\bdispensed\b', caseSensitive: false).hasMatch(words))) {
        term = null;
      }
      final strongTerm = term != null && term.kind != BillKind.fee && term.kind != BillKind.discount;
      final shortLabel = letters <= 28;

      // The bill model already said what this row is.
      var type = typesIn[i];
      // Account lines (previous balance, deposits…) are never a charge on this visit.
      if (_accountRe.hasMatch(lower) && !strongTerm) {
        if (_payRe.hasMatch(lower)) paid ??= amount.abs();
        continue;
      }
      // "Payment: One-hundred U.S Dollars ($100.00)" is money paid, not a charge or a discount.
      // ("Payment for 3: Wellness Plan" is a charge for the plan, so only lines that start with the payment word.)
      if ((type == 'item' || type == 'discount') &&
          !strongTerm &&
          RegExp(
            r'^\W*(payment|payments|paid|cash|visa|mastercard|amex|eftpos|nets|card payment|amount paid)\b(?!\s*(for|towards)\b)',
            caseSensitive: false,
          ).hasMatch(lower) &&
          !_offRe.hasMatch(lower)) {
        paid = (paid ?? 0) + amount.abs();
        continue;
      }
      // A long description with no total word is a charge, even if it is the last price on a page.
      if (type == 'total' && !_totalRe.hasMatch(lower) && !_subtotalRe.hasMatch(lower) && letters > 12) type = 'item';
      if (type != null && type != 'item' && type != 'discount') {
        switch (type) {
          case 'subtotal':
            subtotal = amount.abs();
          case 'tax':
            tax = (tax ?? 0) + amount.abs();
            if (RegExp(r'\bincl?\w*|\bincludes\b|\bincluding\b', caseSensitive: false).hasMatch(lower)) taxIncluded = true;
          case 'paid':
            paid = (paid ?? 0) + amount.abs();
          case 'total':
            totals.add((amount.abs(), true));
        }
        continue;
      }
      final decided = type != null;

      if (!decided && !strongTerm && _subtotalRe.hasMatch(lower) && shortLabel) {
        subtotal = amount.abs();
        continue;
      }
      if (!decided && !strongTerm && _taxRe.hasMatch(lower) && shortLabel && !_totalRe.hasMatch(lower.replaceAll(_taxRe, ''))) {
        tax = (tax ?? 0) + amount.abs();
        if (RegExp(r'\bincl?\w*|\bincludes\b|\bincluding\b', caseSensitive: false).hasMatch(lower)) taxIncluded = true;
        continue;
      }
      if (!decided && !strongTerm && _payRe.hasMatch(lower) && shortLabel) {
        paid = (paid ?? 0) + amount.abs();
        continue;
      }
      if (!decided && !strongTerm && _totalRe.hasMatch(lower) && shortLabel) {
        totals.add((amount.abs(), _strongTotalRe.hasMatch(lower)));
        continue;
      }
      if (!decided && !strongTerm && _infoRe.hasMatch(lower) && letters < 30 && term == null) continue;

      if (letters < 3) {
        if (type == 'item' && amount > 0) {
          // The bill model is sure this is a charge, but its name could not be read: keep the money so
          // the bill still adds up, and say so.
          seenItem = true;
          items.add(
            BillItem(
              raw: row,
              name: 'Name not readable',
              amount: amount,
              kind: BillKind.other,
              title: 'Charge (name not readable)',
              plain: 'The price on this line was read, but not its name. Check this line on the paper bill.',
              sure: false,
            ),
          );
        } else {
          unreadable.add(row);
        }
        continue;
      }
      if (amount == 0 && term == null && type != 'discount') continue; // "Details   0.00": nothing charged and nothing to explain

      // a charged line (or a discount)
      seenItem = true;
      final strength = _strengthRe.firstMatch(words)?.let((m) => '${m.group(1)} ${m.group(2)!.toLowerCase()}');
      final name = _cleanName(words);
      int? qty = int.tryParse(_qtyRe.firstMatch(words)?.let((m) => m.group(1) ?? m.group(3)) ?? '');
      if (qty == null && amounts.length >= 3) {
        final a = amounts[amounts.length - 3], b = amounts[amounts.length - 2];
        if (a == a.roundToDouble() && a > 0 && a < 100 && (a * b - amount).abs() < .02) qty = a.toInt();
      }
      final isDiscount = type == 'discount' || amount < 0 || (type == null && term?.kind == BillKind.discount);
      if (isDiscount) {
        items.add(
          BillItem(raw: row, name: name, amount: -amount.abs(), kind: BillKind.discount, title: 'Discount', plain: 'Money taken off the bill.', term: term),
        );
        continue;
      }
      final injected = RegExp(r'\b(inj|injection|injectable|sc|im|iv)\b', caseSensitive: false).hasMatch(words);
      final perDay = RegExp(r'\b(per|/)\s?(day|night|hour|hr|24 ?h)\b|\bdaily\b', caseSensitive: false).hasMatch(words);
      final extras = [
        if (injected && (term == null || term.kind == BillKind.medicine)) 'Given as an injection.',
        if (perDay) 'Charged by time (per day, night or hour).',
        if (qty != null && qty > 1) 'You were charged for $qty.',
      ];
      if (term != null) {
        items.add(
          BillItem(
            raw: row,
            name: name,
            amount: amount,
            kind: term.kind,
            title: term.name,
            plain: term.plain,
            term: term,
            qty: qty,
            strength: strength,
            extra: extras.isEmpty ? null : extras.join(' '),
          ),
        );
      } else {
        final (kind, title, plain) = _guess(words, strength);
        items.add(
          BillItem(
            raw: row,
            name: name,
            amount: amount,
            kind: kind,
            title: title.isEmpty ? name : title,
            plain: plain,
            qty: qty,
            strength: strength,
            extra: extras.isEmpty ? null : extras.join(' '),
            sure: false,
          ),
        );
      }
    }

    // A "charge" equal to the sum of all the lines above it is a subtotal or total line ("Adoption Total",
    // a column total under the table), not another charge.
    var running = 0.0, lines = 0;
    double? sumLine;
    for (var k = 0; k < items.length; k++) {
      final a = items[k].amount;
      if (lines >= 2 && a > 0 && (a - running).abs() <= math.max(.02, running.abs() * .002)) {
        sumLine ??= a;
        items.removeAt(k--);
        continue;
      }
      running += a;
      lines++;
    }

    double? total;
    if (totals.isNotEmpty) {
      // Several totals ("Total 10,350", then "Net Payable 9,850" after a discount): take the one the
      // lines add up to; otherwise the strongest-worded, largest one.
      final sum = items.fold(0.0, (a, b) => a + b.amount);
      final fits = [
        for (final t in totals)
          if ((t.$1 - sum).abs() <= math.max(.05, t.$1 * .005) || (tax != null && (t.$1 - sum - tax).abs() <= math.max(.05, t.$1 * .005))) t.$1,
      ];
      final strong = totals.where((t) => t.$2).toList();
      total = fits.isNotEmpty && totals.length > 1 ? fits.last : (strong.isNotEmpty ? strong : totals).map((t) => t.$1).reduce(math.max);
    }
    if (sumLine != null) {
      subtotal ??= sumLine;
      total ??= tax == null || taxIncluded ? sumLine : sumLine + tax;
    }
    // A discount from the account summary, not this visit: the lines add up to the total without it.
    if (total != null && items.any((i) => i.amount < 0)) {
      final t = total, tol = slack(items.length);
      bool near(double v) => (v - t).abs() <= tol || (tax != null && (v + tax - t).abs() <= tol);
      final all = items.fold(0.0, (a, b) => a + b.amount);
      final charges = items.where((i) => i.amount > 0).fold(0.0, (a, b) => a + b.amount);
      if (!near(all) && near(charges)) items.removeWhere((i) => i.amount < 0);
    }
    // Only a subtotal was found ("TOTAL NZD" read as a subtotal): it is the total, plus tax when tax is added on top.
    if (total == null && subtotal != null) {
      final sum = items.fold(0.0, (a, b) => a + b.amount);
      total = (tax != null && !taxIncluded && (sum - subtotal).abs() <= .02) ? subtotal + tax : subtotal;
    }
    return BillResult(items: items, total: total, tax: tax, subtotal: subtotal, paid: paid, date: date, clinic: clinic, unreadable: unreadable);
  }

  /// The bill's words without price columns, codes and stray numbers at the ends.
  static String _cleanName(String s) {
    var t = s.replaceAll(RegExp(r'[£$€₹]'), ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    t = t.replaceFirst(RegExp(r'^(#?\d{3,}|[A-Z]{1,3}\d{2,})\s+'), ''); // item codes at the start
    t = t.replaceAll(RegExp(r'(\s+(\d{1,3}(\.\d+)?|x\s*\d+|qty\.?\s*\d+|@))+\s*$', caseSensitive: false), ''); // qty columns at the end
    t = t.replaceAll(RegExp(r'^[\s.:\-–*•]+|[\s.:\-–*•]+$'), '');
    return t.isEmpty ? s.trim() : t;
  }

  // ---------------------------------------------------------------- example

  /// A made-up bill for "See an example".
  static const sampleText = '''Riverside Animal Clinic
Invoice 10422      Date 14/11/2026
Patient: Bella (Dog)
Consultation - standard          45.00
CBC / Chem 12 panel              86.00
Radiographs x2 views            120.00
Cerenia inj 10mg/ml               18.50
Metacam oral susp 32ml            24.90
SQ fluids                         28.00
Hospitalisation (day patient)     55.00
Clinical waste disposal            3.50
Loyalty discount                 -10.00
Subtotal                         370.90
VAT 20%                           74.18
TOTAL DUE                        445.08
Paid - Visa                      445.08''';
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
