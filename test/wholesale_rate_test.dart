import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Wholesale rate (item_price2) is display-only: shown next to the rate,
// never editable, and never changes what the cart charges.
void main() {
  final item = <String, dynamic>{
    'item_code': 'I1',
    'item_name': 'A rather long item name that wraps onto two lines',
    'item_mrp': 130,
    'item_price1': 118,
    'item_price2': 112,
    'item_tax': 18,
    'item_qty': 25,
    'item_uom': 'PCS',
  };

  test('wholesaleRate reads item_price2; missing or 0 shows a dash', () {
    expect(wholesaleRate(item), 112);
    expect(rateText(wholesaleRate(item)), '112.00');
    expect(rateText(wholesaleRate({'item_price2': 0})), '—');
    expect(rateText(wholesaleRate({})), '—');
    expect(rateText(wholesaleRate({'item_price2': null})), '—');
  });

  test('cart rates and dialog texts are unchanged by the wholesale rate', () {
    final without = Map<String, dynamic>.from(item)..remove('item_price2');
    // Retail customers: identical with or without a wholesale price.
    expect(cartDialogTexts(item, 'R'), cartDialogTexts(without, 'R'));
    expect(cartInitialRate(item, 'R'), cartInitialRate(without, 'R'));
    // Wholesale customers keep today's rate (item_price2 when set).
    expect(cartInitialRate(item, 'W'), 94.92);
  });

  Future<void> pumpCard(WidgetTester tester, Map<String, dynamic> it) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ShopItemCard(
                  item: it,
                  rate: catalogueNetRate(it, 'R'),
                  wholesale: wholesaleRate(it),
                  stock: 25,
                  uom: 'PCS',
                  onAdd: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'card shows stock, retail rate and wholesale; read-only; no overflow at 360x640 x1.3',
    (tester) async {
      await pumpCard(tester, item);
      expect(tester.takeException(), isNull); // no RenderFlex overflow
      expect(find.text('Stock: 25'), findsOneWidget);
      expect(find.text('118.0 / PCS'), findsOneWidget);
      expect(find.text('Wholesale: 112.00'), findsOneWidget);
      // Display text only: no input field in the card.
      expect(find.byType(EditableText), findsNothing);
      final ws = tester.widget<Text>(find.byKey(const Key('wholesale-rate')));
      expect(ws.data, 'Wholesale: 112.00');
    },
  );

  testWidgets('card with no wholesale price shows a dash', (tester) async {
    await pumpCard(tester, {...item, 'item_price2': 0});
    expect(tester.takeException(), isNull);
    expect(find.text('Wholesale: —'), findsOneWidget);
  });
}
