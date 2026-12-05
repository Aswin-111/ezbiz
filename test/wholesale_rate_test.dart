import 'dart:convert';

import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      expect(find.text('25 in stock'), findsOneWidget);
      expect(find.text('₹118.00 / PCS'), findsOneWidget);
      expect(find.text('WS ₹112.00'), findsOneWidget);
      // Display text only: no input field in the card.
      expect(find.byType(EditableText), findsNothing);
      final ws = tester.widget<Text>(find.byKey(const Key('wholesale-rate')));
      expect(ws.data, 'WS ₹112.00');
    },
  );

  testWidgets('card with no wholesale price shows a dash', (tester) async {
    await pumpCard(tester, {...item, 'item_price2': 0});
    expect(tester.takeException(), isNull);
    expect(find.text('WS —'), findsOneWidget);
  });

  test('wholesaleFor: own value, else catalogue by item_code, else 0', () {
    final catalogue = [
      {'item_code': 'I1', 'item_price2': 112},
      {'item_code': 'I2', 'item_price2': 0},
    ];
    expect(wholesaleFor({'item_code': 'I1', 'item_price2': 99}, catalogue), 99);
    expect(wholesaleFor({'item_code': 'I1'}, catalogue), 112); // saved order line
    expect(wholesaleFor({'item_code': 'I2'}, catalogue), 0);
    expect(wholesaleFor({'item_code': 'I9'}, catalogue), 0); // not loaded → "—"
    expect(wholesaleFor({'item_code': 'I1'}, const []), 0);
  });

  test('order payload drops the display-only wholesale rate, keeps key order', () {
    final line = collectCartLine(item, cartDialogTexts(item, 'R'));
    final carried = withWholesale(line, 112);
    expect(carried['item_price2'], 112);
    expect(jsonEncode(orderDetailsPayload([carried])), jsonEncode([line]));
    expect(withWholesale(line, 0), same(line));
  });

  testWidgets('add item → re-open from cart: Wholesale equals the item card', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'comp_code': 'X', 'user_id': 'U1'});
    final orderBodies = <Map<String, dynamic>>[];
    final api = ApiClient(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/shopdetails')) {
          return http.Response(
            jsonEncode({'total': 1, 'page': 1, 'limit': 20, 'totalPages': 1, 'data': [item]}),
            200,
          );
        }
        if (r.url.path.endsWith('/orders')) {
          orderBodies.add(jsonDecode(r.body) as Map<String, dynamic>);
          throw http.ClientException('offline');
        }
        return http.Response('{"data":[]}', 200);
      }),
      baseUrl: 'https://test.invalid',
      headers: () async => {'Content-Type': 'application/json'},
      onUnauthorized: () {},
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        child: MaterialApp(
          home: UserDetailsPage(
            userData: const {'cust_code': 'C1'},
            compCode: 'X',
            custType: 'R',
            api: api,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardText =
        tester.widget<Text>(find.byKey(const Key('wholesale-rate'))).data!;
    expect(cardText, 'WS ₹112.00');
    String dialogWholesale() =>
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Wholesale'),
            )
            .controller!
            .text;

    // Add from the catalogue.
    await tester.tap(
      find.descendant(
        of: find.byType(ShopItemCard),
        matching: find.byKey(const Key('add-item')),
      ),
    );
    await tester.pumpAndSettle();
    expect(dialogWholesale(), '112.00');
    final field = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Wholesale'),
    );
    expect(field.enabled, isFalse); // read-only
    await tester.tap(find.byKey(const Key('item-save')));
    await tester.pumpAndSettle();

    // Re-open the line from the cart.
    await tester.tap(find.byKey(const Key('cart-edit')).first);
    await tester.pumpAndSettle();
    expect('WS ₹${dialogWholesale()}', cardText);
    Navigator.of(tester.element(find.byKey(const Key('item-save')))).pop();
    await tester.pumpAndSettle();

    // The order request carries no wholesale rate (body unchanged).
    tester.widget<CheckoutBar>(find.byType(CheckoutBar)).onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(orderBodies, hasLength(1));
    final sent = (orderBodies.single['order_details'] as List).single as Map;
    expect(sent.containsKey('item_price2'), isFalse);
    expect(
      sent.keys.toList(),
      collectCartLine(item, cartDialogTexts(item, 'R')).keys.toList(),
    );
  });

  test("stock screen: a saved line carries item_price2, so re-opening shows the card's wholesale; other fields unchanged", () {
    final texts = {'stock': '25', 'mrp': '130', 'tax': '18', 'rate': '100.00', 'qty': '2', 'free': '1', 'discount': '0', 'offer': ''};
    final line = stockCartLine(item, texts, const []);
    expect(line['item_price2'], 112);
    expect(rateText(wholesaleFor(line, const [])), '112.00'); // re-open shows the same as the card
    // A line whose item had no wholesale on it falls back to the loaded catalogue.
    final bare = Map<String, dynamic>.from(item)..remove('item_price2');
    final fromCat = stockCartLine(bare, texts, [item]);
    expect(fromCat['item_price2'], 112);
    expect(rateText(wholesaleFor(stockCartLine(bare, texts, const []), const [])), '—');
    // Everything else is what the stock dialog always saved.
    final withoutWholesale = Map<String, dynamic>.from(line)..remove('item_price2');
    expect(withoutWholesale, {
      'item_code': 'I1', 'item_name': item['item_name'], 'item_uom': 'PCS', 'hsn_code': null, 'item_qty': 25,
      'item_price1': 100.0, 'item_mrp': 130.0, 'item_tax': 18.0, 'item_disc': 0.0, 'qty': 2, 'free': 1, 'offer': '',
      'netrate': 118.0, 'subtotal': 236.0,
    });
  });
}

