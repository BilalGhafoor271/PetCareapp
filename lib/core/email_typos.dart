import 'dart:math' as math;

/// Common email providers people mistype ("gmail.coom", "gmial.com", "yahooo.com").
const _providers = [
  'gmail.com', 'googlemail.com', 'yahoo.com', 'ymail.com', 'hotmail.com', 'outlook.com', 'live.com', 'msn.com', //
  'icloud.com', 'me.com', 'aol.com', 'protonmail.com', 'proton.me', 'hotmail.co.uk', 'yahoo.co.uk',
];

/// Real domains that are one letter away from a provider: never "fix" these.
const _real = {'mail.com', 'gmx.com', 'gmx.net', 'email.com', 'yandex.com', 'zoho.com', 'web.de', 'qq.com', '163.com', 'live.co.uk', 'me.co'};

/// Endings that are almost always ".com" typed wrong.
const _badCom = {'con', 'cmo', 'comm', 'coom', 'cpm', 'vom', 'xom', 'cim', 'ocm', 'c0m', 'colm', 'comn'};

/// The email as it was probably meant, when [email] looks like a typo of a common address
/// ("bilal@gmail.coom" → "bilal@gmail.com"); null when it looks fine or isn't an email.
String? emailTypoFix(String email) {
  final e = email.trim();
  final at = e.lastIndexOf('@');
  if (at <= 0 || at == e.length - 1) return null;
  final local = e.substring(0, at);
  final domain = e.substring(at + 1).toLowerCase();
  if (_providers.contains(domain) || _real.contains(domain) || !domain.contains('.')) return null;

  // nearest common provider, allowing a slip or two
  String? best;
  var bestD = 99;
  for (final p in _providers) {
    final d = _distance(domain, p);
    if (d < bestD) {
      bestD = d;
      best = p;
    }
  }
  if (best != null && (bestD == 1 || (bestD == 2 && domain.length >= 8))) return '$local@$best';

  // any other domain: only a broken ".com"
  final dot = domain.lastIndexOf('.');
  if (_badCom.contains(domain.substring(dot + 1))) return '$local@${domain.substring(0, dot)}.com';
  return null;
}

/// Edits between two words (insert, delete, change, or swap two neighbours).
int _distance(String a, String b) {
  final d = List.generate(a.length + 1, (i) => List.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      d[i][j] = math.min(math.min(d[i - 1][j] + 1, d[i][j - 1] + 1), d[i - 1][j - 1] + cost);
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) d[i][j] = math.min(d[i][j], d[i - 2][j - 2] + 1);
    }
  }
  return d[a.length][b.length];
}
