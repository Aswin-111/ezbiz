import 'package:ezbiz/helper/fin_year.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('finYearLabel (same cases as backend tests/unit/billing-utils.test.js)', () {
    test('year label changes at 1 April 00:00 IST', () {
      expect(finYearLabel(DateTime.parse('2027-03-31T18:29:59.999Z')), '26-27'); // 31 Mar 23:59:59 IST
      expect(finYearLabel(DateTime.parse('2027-03-31T18:30:00.000Z')), '27-28'); // 1 Apr 00:00 IST
      expect(finYearLabel(DateTime.parse('2026-04-01T00:00:00Z')), '26-27');
      expect(finYearLabel(DateTime.parse('2099-06-01T00:00:00Z')), '99-00');
    });

    test('31 Mar 18:29:59Z is the previous FY, 18:30:00Z the new one', () {
      expect(finYearLabel(DateTime.utc(2027, 3, 31, 18, 29, 59)), '26-27');
      expect(finYearLabel(DateTime.utc(2027, 3, 31, 18, 30)), '27-28');
    });

    test('a local DateTime is read as the same instant', () {
      final instant = DateTime.utc(2027, 3, 31, 18, 30);
      expect(finYearLabel(instant.toLocal()), '27-28');
    });

    test('January to March belong to the year that started last April', () {
      expect(finYearLabel(DateTime.utc(2027, 1, 15, 6)), '26-27');
      expect(finYearLabel(DateTime.utc(2026, 12, 4, 6)), '26-27');
      expect(finYearLabel(DateTime.utc(2000, 2, 1)), '99-00');
    });
  });

  group('finYearRange', () {
    test('1 Apr .. 31 Mar in IST as plain dates', () {
      final r = finYearRange(DateTime.utc(2026, 12, 4, 6));
      expect(r.start, DateTime(2026, 4, 1));
      expect(r.end, DateTime(2027, 3, 31));
    });

    test('boundary instants', () {
      expect(finYearRange(DateTime.utc(2027, 3, 31, 18, 29, 59)).start, DateTime(2026, 4, 1));
      final next = finYearRange(DateTime.utc(2027, 3, 31, 18, 30));
      expect(next.start, DateTime(2027, 4, 1));
      expect(next.end, DateTime(2028, 3, 31));
    });
  });

  test('istDate converts to UTC+5:30', () {
    expect(istDate(DateTime.utc(2026, 12, 4, 18, 29)), DateTime(2026, 12, 4));
    expect(istDate(DateTime.utc(2026, 12, 4, 18, 30)), DateTime(2026, 12, 5));
  });
}
