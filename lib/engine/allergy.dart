/// Makes advice lines safe for a pet's food allergies ("Chicken", "beef, dairy").
/// "rice with plain cooked chicken or white fish" → "rice with white fish (no chicken: Milo is allergic)".
library;

/// The allergens in the owner's free text, lower case ("chicken", "beef").
List<String> allergensIn(String allergies) => allergies
    .toLowerCase()
    .split(RegExp(r'[,;/]|\band\b|\s+'))
    .map((s) => s.trim())
    .where((s) => s.length > 2 && !const {'none', 'allergic', 'allergy', 'allergies', 'food'}.contains(s))
    .toSet()
    .toList();

String _stem(String a) => a.endsWith('s') ? a.substring(0, a.length - 1) : a;

/// One line, with options containing an allergen removed, and a clear note when it is still mentioned.
String safeLine(String line, String allergies, String petName) {
  var out = line;
  for (final a in allergensIn(allergies)) {
    final w = RegExp('\\b${RegExp.escape(_stem(a))}s?\\b', caseSensitive: false);
    if (!w.hasMatch(out)) continue;
    final food = '(?:(?:plain|boiled|cooked|lean|white|skinless|fresh)\\s+)*${RegExp.escape(_stem(a))}s?(?:\\s+(?:breast|meat|mince|broth))?';
    out = out
        .replaceAll(RegExp('$food\\s+or\\s+', caseSensitive: false), '')
        .replaceAll(RegExp('\\s+or\\s+$food', caseSensitive: false), '');
    if (w.hasMatch(out)) out = '$out (skip ${_stem(a)}: $petName is allergic)';
  }
  return out;
}

List<String> safeLines(Iterable<String> lines, String allergies, String petName) =>
    allergies.trim().isEmpty ? lines.toList() : [for (final l in lines) safeLine(l, allergies, petName)];
