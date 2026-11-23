// Owner-approved fix: re-opening an item already in the order cart must not
// remove tax again. Re-open must give exactly what the first add gave.
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> addToCart(Map<String, dynamic> catalogue, String custType, {String? qty}) {
  final texts = cartDialogTexts(catalogue, custType);
  if (qty != null) texts['qty'] = qty;
  return collectCartLine(catalogue, texts);
}

Map<String, dynamic> reopenAndClose(Map<String, dynamic> line, String custType, {String? qty}) {
  final texts = cartDialogTexts(line, custType);
  if (qty != null) texts['qty'] = qty;
  return collectCartLine(line, texts);
}

void main() {
  final catalogue = <Map<String, dynamic>>[
    {'item_code': 'I1', 'item_name': 'Soap', 'item_price1': 118.0, 'item_price2': 112.0, 'item_tax': 18.0, 'item_qty': 50, 'item_mrp': 120.0},
    {'item_code': 'I2', 'item_name': 'Oil', 'item_price1': 105.0, 'item_tax': 5.0, 'item_qty': 9},
    {'item_code': 'I3', 'item_name': 'Tea', 'item_price1': 56.0, 'item_price2': 50.4, 'item_tax': 12.0},
    {'item_code': 'I4', 'item_name': 'Salt', 'item_price1': 25.0, 'item_tax': 0.0},
    {'item_code': 'I5', 'item_name': 'Biscuit', 'item_price1': 100.0, 'item_tax': 18.0},
  ];

  for (final custType in ['R', 'W']) {
    test('re-open and close without changes x3 keeps every line and the total ($custType)', () {
      final cart = catalogue.map((c) => addToCart(c, custType, qty: '3')).toList();
      final firstTotal = cartTotalPaise(cart);
      var current = cart;
      for (var i = 0; i < 3; i++) {
        current = current.map((l) => reopenAndClose(l, custType)).toList();
        for (var j = 0; j < cart.length; j++) {
          expect(current[j]['item_price1'], cart[j]['item_price1'], reason: '${cart[j]['item_code']} rate, round ${i + 1}');
          expect(current[j]['subtotal'], cart[j]['subtotal'], reason: '${cart[j]['item_code']} subtotal, round ${i + 1}');
          expect(current[j]['qty'], cart[j]['qty']);
          expect(current[j]['item_disc'], cart[j]['item_disc']);
        }
        expect(cartTotalPaise(current), firstTotal);
      }
    });

    test('re-open, change qty: equals a fresh add with that qty ($custType)', () {
      for (final c in catalogue) {
        final line = addToCart(c, custType, qty: '2');
        final changed = reopenAndClose(line, custType, qty: '7');
        final fresh = addToCart(c, custType, qty: '7');
        expect(changed['subtotal'], fresh['subtotal'], reason: c['item_code']);
        expect(changed['item_price1'], fresh['item_price1'], reason: c['item_code']);
      }
    });
  }

  test('known amount: Rs118 incl 18% stays Rs118.00 after re-open', () {
    final line = addToCart(catalogue.first, 'R');
    expect(line['subtotal'], 118.0);
    expect(reopenAndClose(line, 'R')['subtotal'], 118.0);
  });

  test('re-open keeps free qty, offer and discount', () {
    final texts = cartDialogTexts(catalogue[1], 'R')
      ..['free'] = '2'
      ..['offer'] = '10+2'
      ..['discount'] = '5';
    final line = collectCartLine(catalogue[1], texts);
    final again = reopenAndClose(line, 'R');
    expect(again['free'], 2.0);
    expect(again['offer'], '10+2');
    expect(again['item_disc'], 5.0);
    expect(again['subtotal'], line['subtotal']);
  });

  test('edit screen: re-opening a line it saved is stable too', () {
    final line = addToCart(catalogue.first, 'W', qty: '3');
    for (var i = 0; i < 3; i++) {
      expect(editInitialRate(line, 'W'), line['item_price1']);
    }
  });
}
