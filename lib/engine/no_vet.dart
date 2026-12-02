/// The app gives first aid and home care only, with no vet referrals. The bundled health text
/// (conditions.json, guides) comes from the ml/ export and still mentions vets in places.
/// These helpers clean it at display time, so the data files stay in sync with ml/.
/// Scoring never uses these fields (only `symptoms`), so model results are unchanged.
library;

final _vet = RegExp(r'\bvets?\b|veterinar', caseSensitive: false);

// Qualifiers that can be cut while keeping the rest of the advice.
final _qualifiers = [
  RegExp(r'\s*\((?:ask|see|call)[^)]*\bvets?\b[^)]*\)', caseSensitive: false), // "(ask a vet for ...)"
  RegExp(r',?\s*unless (?:a|your|the) vet[^.,;]*', caseSensitive: false), // "unless your vet says so"
  RegExp(r'\s*(?:that|which) (?:your|the) vet (?:recommends|advises|suggests)', caseSensitive: false),
  RegExp(r'\s*(?:advised|chosen|recommended|prescribed|given) by (?:your|the|a) vet', caseSensitive: false),
  RegExp(r'\s*if (?:your|the) vet (?:advises|asks|says)(?: it| so)?', caseSensitive: false),
  RegExp(r'\s*only with a dose from (?:your|the|a) vet', caseSensitive: false),
  RegExp(r'[:;,]?\s*(?:then )?(?:call|see|phone|contact) (?:a|your|the) vet[^.]*', caseSensitive: false),
];

bool mentionsVet(String s) => _vet.hasMatch(s);

/// One advice line without vet wording, or null when the whole line is a vet referral.
String? cleanLine(String s) {
  if (!mentionsVet(s)) return s;
  var t = s;
  for (final q in _qualifiers) {
    t = t.replaceAll(q, '');
  }
  t = t.trim().replaceAll(RegExp(r'\s+([.,;:])'), r'$1');
  if (t.endsWith(':') || t.endsWith(',') || t.endsWith(';')) t = t.substring(0, t.length - 1);
  if (t.length < 8 || mentionsVet(t)) return null;
  return t;
}

/// A list of advice lines with vet referrals removed.
List<String> cleanList(Iterable<String> items) => [for (final s in items) ?cleanLine(s)];

/// Prose with any sentence that mentions a vet removed.
String cleanProse(String s) {
  if (!mentionsVet(s)) return s;
  final sentences = s.split(RegExp(r'(?<=[.!?])\s+'));
  return sentences.where((x) => !mentionsVet(x)).join(' ').trim();
}

/// A first-aid guide map with vet lines removed from its steps and "don't" lists.
Map<String, dynamic> cleanGuide(Map<String, dynamic> g) => {
      ...g,
      if (g['steps'] is List) 'steps': cleanList((g['steps'] as List).cast<String>()),
      if (g['dont'] is List) 'dont': cleanList((g['dont'] as List).cast<String>()),
    };
