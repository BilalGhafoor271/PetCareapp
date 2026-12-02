/// Formatting helpers (money, dates, weights). Keep all number/date formatting here so screens stay consistent.
class Fmt {
  Fmt._();

  static const _sym = {'USD': r'$', 'GBP': '£', 'EUR': '€', 'CAD': r'CA$', 'AUD': r'A$', 'NZD': r'NZ$', 'AED': 'AED ', 'INR': '₹', 'PKR': 'Rs ', 'SAR': 'SAR '};
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static String currencySymbol(String cur) => _sym[cur] ?? '$cur ';

  /// $142.40 · $142 (whole: true) · -$12.00
  static String money(num v, String currency, {bool whole = false}) {
    final neg = v < 0;
    final a = v.abs();
    final s = whole ? a.round().toString() : a.toStringAsFixed(2);
    final parts = s.split('.');
    final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '${neg ? '-' : ''}${currencySymbol(currency)}$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  /// "Dec 13" (short) or "Dec 13, 2026" (withYear)
  static String date(DateTime d, {bool withYear = false}) => '${_months[d.month - 1]} ${d.day}${withYear ? ', ${d.year}' : ''}';
  static String monthName(int m) => _months[m - 1];
  static String weekday(DateTime d) => _days[d.weekday - 1];

  /// "Today", "Tomorrow", "Yesterday", or "Mon, Dec 13"
  static String dayLabel(DateTime d) {
    final t = DateTime.now();
    final diff = DateTime(d.year, d.month, d.day).difference(DateTime(t.year, t.month, t.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    return '${weekday(d)}, ${date(d)}';
  }

  /// Whole days from today until [d] (negative = in the past).
  static int daysUntil(DateTime d) {
    final t = DateTime.now();
    return DateTime(d.year, d.month, d.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  }

  /// "just now", "5m ago", "2h ago", "3d ago", "Dec 1"
  static String ago(DateTime d) {
    final s = DateTime.now().difference(d).inSeconds;
    if (s < 60) return 'just now';
    if (s < 3600) return '${s ~/ 60}m ago';
    if (s < 86400) return '${s ~/ 3600}h ago';
    if (s < 86400 * 7) return '${s ~/ 86400}d ago';
    return date(d);
  }

  /// "8:00 PM"
  static String time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// Weight in the user's unit: "14.2 kg" or "31.3 lb".
  static String weight(double kg, String unit, {int decimals = 1}) =>
      unit == 'lb' ? '${(kg * 2.20462).toStringAsFixed(decimals)} lb' : '${kg.toStringAsFixed(decimals)} kg';
  static double toKg(double v, String unit) => unit == 'lb' ? v / 2.20462 : v;
  static double fromKg(double kg, String unit) => unit == 'lb' ? kg * 2.20462 : kg;
}
