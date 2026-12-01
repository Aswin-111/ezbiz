// Real screens + production-shaped data: every catalogue list must scroll to
// the last of 2,500 items with no blank/error rows, no duplicates, no gaps.
import 'dart:convert';

import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/pages/edit_order_page.dart';
import 'package:ezbiz/pages/stock.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/prod_data.dart';

const n = 2500;

Future<void> _walkList(WidgetTester tester, List<Map<String, dynamic>> all, {int expected = n}) async {
  final seen = <String>{};
  ScrollPosition pos() => tester
      .state<ScrollableState>(find
          .ancestor(of: find.byType(ShopItemCard).first, matching: find.byType(Scrollable))
          .first)
      .position;
  var stalled = 0;
  while (!seen.contains(all.last['item_code']) && stalled < 5) {
    final before = seen.length;
    // Walk the loaded rows in viewport-sized steps so every row gets built.
    final p = pos();
    while (true) {
      for (final card in tester.widgetList<ShopItemCard>(find.byType(ShopItemCard))) {
        seen.add(card.item['item_code'].toString());
        expect(find.text(card.item['item_name'].toString()), findsOneWidget);
      }
      expect(find.byType(ErrorWidget), findsNothing);
      if (p.pixels >= p.maxScrollExtent) break;
      p.jumpTo((p.pixels + p.viewportDimension * 0.9).clamp(0, p.maxScrollExtent));
      await tester.pump();
    }
    await tester.pumpAndSettle(); // next page arrives
    stalled = seen.length == before ? stalled + 1 : 0;
  }
  expect(seen.length, expected, reason: 'reached ${seen.length} of $expected items');
}

void main() {
  late List<Map<String, dynamic>> all;
  late List<int> requestedPages;
  setUp(() {
    SharedPreferences.setMockInitialValues({'comp_code': '110111', 'user_id': 'U1'});
    all = [for (var i = 0; i < n; i++) wire(prodItem(i)) as Map<String, dynamic>];
    requestedPages = [];
  });

  Future<http.Response> handler(http.Request r) async {
    if (r.url.path.endsWith('/shopdetails')) {
      final body = r.body.isEmpty ? {} : jsonDecode(r.body) as Map;
      requestedPages.add((body['page'] as num? ?? 1).toInt());
      return shopDetailsPage(all, body);
    }
    return http.Response('{"data":[]}', 200);
  }

  Widget app(Widget home) => ScreenUtilInit(
        designSize: const Size(375, 812),
        child: MaterialApp(home: home),
      );

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('catalogue (userdetail): 2,500 production items scroll to the end', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(UserDetailsPage(
      userData: const {'cust_code': 'C1', 'cust_type': 'R'},
      compCode: '110111',
      custType: 'R',
      api: mockApi(handler),
    )));
    await tester.pumpAndSettle();
    await _walkList(tester, all);
    expect(requestedPages.toSet().length, requestedPages.length, reason: 'no page fetched twice');
  });

  testWidgets('catalogue (wholesale customer) renders the same items', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(UserDetailsPage(
      userData: const {'cust_code': 'C1', 'cust_type': 'W'},
      compCode: '110111',
      custType: 'W',
      api: mockApi(handler),
    )));
    await tester.pumpAndSettle();
    await _walkList(tester, all);
  });

  testWidgets('messy rows (numbers as strings, empty, null) render in catalogue and stock', (tester) async {
    phone(tester);
    final messy = <dynamic>['80', '12.50', '', null, 'abc', -6, 2.5];
    for (var i = 0; i < all.length; i++) {
      if (i % 3 != 0) continue;
      final v = messy[i % messy.length];
      all[i] = {...all[i], 'item_qty': v, 'item_price1': v, 'item_price2': v, 'item_mrp': v, 'item_tax': v};
    }
    all = all.sublist(0, 300);
    await tester.pumpWidget(app(StockPage(compCode: '110111', custType: 'W', api: mockApi(handler))));
    await tester.pumpAndSettle();
    await _walkList(tester, all, expected: 300);
    await tester.pumpWidget(app(UserDetailsPage(
      userData: const {'cust_code': 'C1', 'cust_type': 'W'},
      compCode: '110111',
      custType: 'W',
      api: mockApi(handler),
    )));
    await tester.pumpAndSettle();
    await _walkList(tester, all, expected: 300);
  });

  testWidgets('stock: 2,500 production items scroll to the end', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(StockPage(compCode: '110111', custType: 'R', api: mockApi(handler))));
    await tester.pumpAndSettle();
    await _walkList(tester, all);
  });

  testWidgets('edit-order picker: 2,500 production items scroll to the end', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(EditOrderPage(
      ordNo: 5,
      orderData: wire({
        'order': {
          'ord_no': 5,
          'ord_date': '2026-11-30',
          'ord_time': '10:00:00',
          'status': 'PENDING',
          'customer': {'code': 'C1', 'name': 'A', 'type': 'R'},
          'totals': {'trx_total': 80, 'trx_netamount': 80},
        },
        'items': [
          {'line_no': 1, 'item_code': '2180', 'item_name': 'X', 'qty': 1, 'mrp': 90, 'price': 80, 'tax': 0, 'discount': 0, 'cess': 0, 'total': 80, 'free': 0},
        ],
      }) as Map<String, dynamic>,
      api: mockApi(handler),
    )));
    await tester.pumpAndSettle();
    // Open the catalogue picker.
    await tester.tap(find.text('Add Items').first);
    await tester.pumpAndSettle();
    await _walkList(tester, all);
  });
}
