// Tolerant readers for values that come from server JSON.
//
// jsonDecode gives `int` for 80 and `double` for 12.5, and the same field
// mixes both across rows; older syncs may also have stored numbers as
// strings. Never cast these with `as int` / `as double`, and never pass a raw
// map value into a typed parameter: in a release build the row that throws
// renders blank. Use these instead.

/// Any num → double; numeric strings parsed; null / garbage → [fallback].
double asDouble(Object? value, {double fallback = 0.0}) {
  if (value == null) return fallback;
  if (value is num) return value.isFinite ? value.toDouble() : fallback;
  final parsed = double.tryParse(value.toString().trim());
  return parsed != null && parsed.isFinite ? parsed : fallback;
}

/// Any num → int (truncated); numeric strings parsed; null / garbage → [fallback].
int asInt(Object? value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  final d = asDouble(value, fallback: double.nan);
  return d.isNaN ? fallback : d.toInt();
}

/// Any value → trimmed text; null → [fallback].
String asText(Object? value, {String fallback = ''}) =>
    value == null ? fallback : value.toString().trim();

/// A quantity for display: 25 → "25", 2.5 → "2.5", -6 → "-6".
String qtyText(Object? value) {
  final d = asDouble(value);
  if (d == d.truncateToDouble()) return d.toInt().toString();
  return d.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}

/// First letter for an avatar, or [fallback] when the text is empty.
String initialOf(Object? value, {String fallback = '?'}) {
  final t = asText(value);
  return t.isEmpty ? fallback : t[0].toUpperCase();
}
