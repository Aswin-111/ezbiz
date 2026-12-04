// Display-only number formatting (§3.3). Never used to compute money: the
// amounts come already calculated from money.dart / the server.
import '../helper/money.dart' show toPaise;

/// Indian digit grouping of a whole number: 214890 → "2,14,890".
String indianGroup(int whole) {
  final neg = whole < 0;
  var s = whole.abs().toString();
  if (s.length > 3) {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    s = '${parts.join(',')},$last3';
  }
  return neg ? '-$s' : s;
}

/// Rupees to whole paise for display, with the app's canonical rounding.
int displayPaise(num rupees) => toPaise(rupees.toDouble());

/// "₹2,14,890.50" (always two decimals). [symbol] false drops the ₹.
String formatRupees(num rupees, {bool symbol = true, bool decimals = true}) {
  final p = displayPaise(rupees);
  final neg = p < 0;
  final whole = p.abs() ~/ 100;
  final paise = (p.abs() % 100).toString().padLeft(2, '0');
  final body = decimals ? '${indianGroup(whole)}.$paise' : indianGroup(whole);
  return '${neg ? '−' : ''}${symbol ? '₹' : ''}$body';
}

/// Compact KPI form: ₹850, ₹31.4k, ₹4.82L, ₹1.25Cr.
String compactRupees(num rupees, {bool symbol = true}) {
  final v = rupees.abs();
  final sign = rupees < 0 ? '−' : '';
  final r = symbol ? '₹' : '';
  String trim(String s) => s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  if (v >= 1e7) return '$sign$r${trim((v / 1e7).toStringAsFixed(2))}Cr';
  if (v >= 1e5) return '$sign$r${trim((v / 1e5).toStringAsFixed(2))}L';
  if (v >= 1e3) return '$sign$r${trim((v / 1e3).toStringAsFixed(1))}k';
  return '$sign$r${v.round()}';
}

/// Quantities: "3", "2.5" (no trailing ".0").
String formatQty(num q) {
  if (q == q.roundToDouble()) return q.toInt().toString();
  return q.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// Signed percentage change between two values, or null when there is no base.
double? percentChange(num current, num previous) {
  if (previous == 0) return null;
  return (current - previous) / previous.abs() * 100;
}
