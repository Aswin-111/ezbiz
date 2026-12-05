// Indian financial year (1 April – 31 March, IST). Dart port of the
// backend's utils/billing.js finYearLabel: the calendar is always read in
// Asia/Kolkata (UTC+5:30, no DST), whatever the device's own time zone.

/// Asia/Kolkata offset from UTC.
const istOffset = Duration(hours: 5, minutes: 30);

/// The IST calendar date of [instant] as a plain local `DateTime(y, m, d)`.
DateTime istDate(DateTime instant) {
  final d = instant.toUtc().add(istOffset);
  return DateTime(d.year, d.month, d.day);
}

/// First year of the financial year that contains the calendar [date].
int finYearStartOfDate(DateTime date) => date.month >= 4 ? date.year : date.year - 1;

String _p2(int n) => n.toString().padLeft(2, '0');

/// "YY-YY" for the financial year that contains the calendar [date].
String finYearLabelOfDate(DateTime date) {
  final start = finYearStartOfDate(date);
  return '${_p2(start % 100)}-${_p2((start + 1) % 100)}';
}

/// Financial year label "YY-YY" of [instant] in IST, e.g. 2026-27 → "26-27".
String finYearLabel(DateTime instant) => finYearLabelOfDate(istDate(instant));

/// The IST financial year containing [instant]: 1 April .. 31 March as plain
/// local dates.
({DateTime start, DateTime end}) finYearRange(DateTime instant) {
  final start = finYearStartOfDate(istDate(instant));
  return (start: DateTime(start, 4, 1), end: DateTime(start + 1, 3, 31));
}
