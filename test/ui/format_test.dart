// Display formatting (design_spec.md §3.3): Indian grouping, ₹ amounts with
// two decimals, compact KPI form, quantities.
import 'package:ezbiz/ui/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('indianGroup', () {
    test('groups the last three digits, then pairs', () {
      expect(indianGroup(0), '0');
      expect(indianGroup(7), '7');
      expect(indianGroup(999), '999');
      expect(indianGroup(1000), '1,000');
      expect(indianGroup(99999), '99,999');
      expect(indianGroup(100000), '1,00,000');
      expect(indianGroup(214890), '2,14,890');
      expect(indianGroup(12345678), '1,23,45,678');
      expect(indianGroup(123456789), '12,34,56,789');
    });

    test('negatives keep the sign in front of the grouped digits', () {
      expect(indianGroup(-5), '-5');
      expect(indianGroup(-999), '-999');
      expect(indianGroup(-214890), '-2,14,890');
      expect(indianGroup(-12345678), '-1,23,45,678');
    });
  });

  group('formatRupees', () {
    test('always two decimals with ₹ and Indian grouping', () {
      expect(formatRupees(0), '₹0.00');
      expect(formatRupees(5), '₹5.00');
      expect(formatRupees(200.01), '₹200.01');
      expect(formatRupees(214890.5), '₹2,14,890.50');
      expect(formatRupees(12345678.9), '₹1,23,45,678.90');
    });

    test('rounds to the nearest paisa', () {
      expect(formatRupees(1.005 + 1e-9), '₹1.01');
      expect(formatRupees(99.999), '₹100.00');
    });

    test('negative uses the minus sign (U+2212), not a hyphen', () {
      expect(formatRupees(-1500.5), '−₹1,500.50');
      expect(formatRupees(-1500.5).contains('-'), isFalse);
    });

    test('symbol and decimals can be dropped', () {
      expect(formatRupees(214890.5, symbol: false), '2,14,890.50');
      expect(formatRupees(214890.5, decimals: false), '₹2,14,890');
    });
  });

  group('compactRupees', () {
    test('k / L / Cr with trimmed decimals', () {
      expect(compactRupees(0), '₹0');
      expect(compactRupees(850), '₹850');
      expect(compactRupees(999.4), '₹999');
      expect(compactRupees(1000), '₹1k');
      expect(compactRupees(31400), '₹31.4k');
      expect(compactRupees(482000), '₹4.82L');
      expect(compactRupees(500000), '₹5L');
      expect(compactRupees(12500000), '₹1.25Cr');
      expect(compactRupees(10000000), '₹1Cr');
    });

    test('negative and without symbol', () {
      expect(compactRupees(-31400), '−₹31.4k');
      expect(compactRupees(482000, symbol: false), '4.82L');
    });
  });

  group('formatQty', () {
    test('whole numbers have no decimals, fractions no trailing zeros', () {
      expect(formatQty(0), '0');
      expect(formatQty(3), '3');
      expect(formatQty(3.0), '3');
      expect(formatQty(2.5), '2.5');
      expect(formatQty(0.125), '0.125');
      expect(formatQty(1.10), '1.1');
      expect(formatQty(-35), '-35');
    });
  });

  group('percentChange', () {
    test('null without a base, signed otherwise', () {
      expect(percentChange(10, 0), isNull);
      expect(percentChange(150, 100), 50);
      expect(percentChange(50, 100), -50);
    });
  });
}
