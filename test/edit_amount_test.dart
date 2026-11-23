// Phase 1: the cart and the edit screen must price the same catalogue item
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
        final cart = legacyLineSubtotal(
          rate: cartInitialRate(item, custType), tax: tax, discount: 0, quantity: 3);
        final edit = legacyLineSubtotal(
          rate: editInitialRate(item), tax: tax, discount: 0, quantity: 3);
        expect(edit, cart, reason: 'item ${item['item_code']} custType $custType');
      }
    });
  }
}
