// The cart and the edit screen must price the same catalogue item
// identically. The order cart (userdetail.dart) is the reference.
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final catalogue = <Map<String, dynamic>>[
    {'item_code': 'I1', 'item_price1': 118.0, 'item_price2': 112.0, 'item_tax': 18.0},
    {'item_code': 'I2', 'item_price1': 105.0, 'item_price2': 0, 'item_tax': 5.0},
    {'item_code': 'I3', 'item_price1': 56.0, 'item_price2': 50.4, 'item_tax': 12.0},
    {'item_code': 'I4', 'item_price1': 25.0, 'item_price2': 22.0, 'item_tax': 0.0},
  ];

  for (final custType in ['R', 'W']) {
    test('cart and edit screen give the same line total for a catalogue item ($custType)', () {
      for (final item in catalogue) {
        final tax = (item['item_tax'] as num).toDouble();
        final cart = lineSubtotal(
          rate: cartInitialRate(item, custType), tax: tax, discount: 0, quantity: 3);
        final edit = lineSubtotal(
          rate: editInitialRate(item, custType), tax: tax, discount: 0, quantity: 3);
        expect(edit, cart, reason: 'item ${item['item_code']} custType $custType');
      }
    });
  }

  test('known amounts: retail 118 incl 18% x3 = 354.00, wholesale 112 x3 = 336.02', () {
    final item = catalogue.first;
    expect(lineSubtotal(rate: editInitialRate(item, 'R'), tax: 18, discount: 0, quantity: 3), 354.0);
    expect(lineSubtotal(rate: editInitialRate(item, 'W'), tax: 18, discount: 0, quantity: 3), 336.02);
  });

  test('an existing order line keeps its stored rate in the edit dialog', () {
    final line = {'item_price1': 100.0, 'item_tax': 18.0, 'qty': 3.0, 'subtotal': 354.0};
    expect(editInitialRate(line, 'R'), 100.0);
    expect(editInitialRate(line, 'W'), 100.0);
  });
}
