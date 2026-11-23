import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:flutter_test/flutter_test.dart';

// Same constant as backend/tests/unit/money.test.js.
const vectorsSha256 =
    'aa0ce016b102f0d86b60963a2efcf9f7ffc214c429f799d09b9eaf2fece69e06';

// The original cart expression (userdetail.dart): the billing reference.
int cartPaise(double rate, double tax, double disc, double qty) {
  final t = rate - (rate * disc / 100);
  final s = (t + (t * tax / 100)) * qty;
  return (double.parse(s.toStringAsFixed(2)) * 100).round();
}

void main() {
  final raw = File('test/fixtures/money-vectors.json')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');
  final vectors =
      (jsonDecode(raw)['vectors'] as List).cast<Map<String, dynamic>>();

  test('fixture file is the agreed version', () {
    expect(sha256.convert(utf8.encode(raw)).toString(), vectorsSha256);
    expect(vectors.length, greaterThanOrEqualTo(25));
  });

  group('money vectors (shared with backend)', () {
    for (final v in vectors) {
      test(v['name'], () {
        final lines = (v['lines'] as List).map(
          (l) => computeLine(
            qty: (l['qty'] as num).toDouble(),
            rate: (l['rate'] as num).toDouble(),
            tax: (l['tax'] as num).toDouble(),
            disc: (l['disc'] as num).toDouble(),
            cess: (l['cess'] as num).toDouble(),
            free: (l['free'] as num).toDouble(),
          ),
        );
        final order = computeOrder(lines.toList());
        final e = v['expected'] as Map<String, dynamic>;
        expect(
          order.lines.map((l) => l.totalPaise).toList(),
          (e['line_totals_paise'] as List).cast<int>(),
        );
        expect(order.totalPaise, e['total_paise']);
        expect(order.taxablePaise, e['taxable_paise']);
        expect(order.taxPaise, e['tax_paise']);
        expect(order.discPaise, e['disc_paise']);
      });
    }
  });

  group('toPaise', () {
    test('rounds like the cart always did', () {
      expect(toPaise(1.365), 136);
      expect(toPaise(0.125), 13);
      expect(toPaise(-0.125), -13);
      expect(toPaise(-0.001), 0);
      expect(fromPaise(30), 0.3);
      expect(paiseToFixed(171925), '1719.25');
    });
    test('rejects non-finite and huge', () {
      expect(() => toPaise(double.nan), throwsRangeError);
      expect(() => toPaise(double.infinity), throwsRangeError);
      expect(() => toPaise(1e16), throwsRangeError);
    });
  });

  test('computeLine ignores cess and free; exposes rupees', () {
    final a = computeLine(qty: 2, rate: 100, tax: 28);
    final b = computeLine(qty: 2, rate: 100, tax: 28, cess: 12, free: 5);
    expect(b.totalPaise, a.totalPaise);
    expect(a.total, 256.0);
    expect(a.taxablePaise + a.taxPaise, a.totalPaise);
  });

  test('lineFromItemMap reads cart and edit-screen keys', () {
    final cart = lineFromItemMap({
      'qty': 3,
      'item_price1': 84.75,
      'item_tax': 18,
      'item_disc': 0,
      'free': 2,
    });
    final edit = lineFromItemMap({
      'qty': '3',
      'price': '84.75',
      'tax': 18,
      'discount': '0',
    });
    expect(cart.totalPaise, 30001);
    expect(edit.totalPaise, 30001);
    expect(computeOrder([cart, edit]).total, 600.02);
    expect(
      cartTotalPaise([
        {'qty': 1, 'item_price1': 1.3, 'item_tax': 5},
        {'qty': 2, 'item_price1': 1.65, 'item_tax': 5},
      ]),
      136 + 346,
    );
  });

  group('invariants over 1000 seeded random carts', () {
    const seed = 20261123;
    final rnd = Random(seed);
    const taxes = [0.0, 5.0, 12.0, 18.0, 28.0];
    const discs = [0.0, 2.5, 5.0, 10.0, 12.5, 18.0, 33.33, 50.0, 100.0];
    double qtyR() => rnd.nextBool()
        ? (1 + rnd.nextInt(1000)).toDouble()
        : (1 + rnd.nextInt(100000)) / 1000;
    List<List<double>> cart() => List.generate(
          1 + rnd.nextInt(25),
          (_) => [
            qtyR(),
            rnd.nextInt(10000001) / 100,
            taxes[rnd.nextInt(taxes.length)],
            discs[rnd.nextInt(discs.length)],
          ],
        );
    final carts = List.generate(1000, (_) => cart());

    MoneyOrder orderOf(List<List<double>> c) => computeOrder(
          c
              .map((l) => computeLine(qty: l[0], rate: l[1], tax: l[2], disc: l[3]))
              .toList(),
        );

    test('line total equals the original cart expression (seed $seed)', () {
      for (final c in carts) {
        for (final l in c) {
          expect(
            computeLine(qty: l[0], rate: l[1], tax: l[2], disc: l[3]).totalPaise,
            cartPaise(l[1], l[2], l[3], l[0]),
          );
        }
      }
    });

    test('order total = sum of lines; whole paise, >= 0', () {
      for (final c in carts) {
        final o = orderOf(c);
        expect(o.totalPaise, o.lines.fold<int>(0, (s, l) => s + l.totalPaise));
        expect(o.lines.every((l) => l.totalPaise >= 0 && l.discPaise >= 0), isTrue);
      }
    });

    test('line order does not change the total', () {
      for (final c in carts) {
        expect(orderOf(c.reversed.toList()).totalPaise, orderOf(c).totalPaise);
      }
    });

    test('100% discount gives zero; more qty never lowers a line', () {
      for (final c in carts) {
        for (final l in c) {
          expect(computeLine(qty: l[0], rate: l[1], tax: l[2], disc: 100).totalPaise, 0);
          expect(
            computeLine(qty: l[0] + 3, rate: l[1], tax: l[2], disc: l[3]).totalPaise,
            greaterThanOrEqualTo(
              computeLine(qty: l[0], rate: l[1], tax: l[2], disc: l[3]).totalPaise,
            ),
          );
        }
      }
    });
  });
}
