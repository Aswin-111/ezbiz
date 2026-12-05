// The item sheet (lib/DetailWidgets/item_sheet.dart) replaced only the item
// dialog's look. Every line of the shared money vectors (the same file the
// backend tests use) is typed into the sheet the way a rep does — Rate,
// Discount, Free, Quantity, then "Add to cart" — and the cart must hold
// exactly the vector's expected line totals and order total, i.e. what the
// old dialog's logic (the page's recalculation + money.dart) produced.
import 'dart:convert';
import 'dart:io';

import 'package:ezbiz/DetailWidgets/item_sheet.dart';
import 'package:ezbiz/DetailWidgets/item_searchbar.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/money_ui_driver.dart';
import 'support/prod_data.dart';

String txt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

void main() {
  final vectors = (jsonDecode(File('test/fixtures/money-vectors.json').readAsStringSync())['vectors'] as List).cast<Map<String, dynamic>>();

  setUp(() => SharedPreferences.setMockInitialValues({'comp_code': '110111', 'user_id': 'U1'}));

  for (final v in vectors) {
    testWidgets('sheet = money vectors: ${v['name']}', (t) async {
      t.view.physicalSize = const Size(800, 7000); // every cart row built (40-line vector)
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      final lines = (v['lines'] as List).cast<Map<String, dynamic>>();
      final catalogue = [
        for (var i = 0; i < lines.length; i++)
          {
            'item_code': 'V$i',
            'item_name': 'VECTOR ITEM Q${i}Z', // unique when searched
            'item_price1': 999,
            'item_price2': 0,
            'item_mrp': 999,
            'item_tax': lines[i]['tax'],
            'item_qty': 100,
            'item_uom': 'Nos',
          },
      ];
      final api = mockApi((r) async => shopDetailsPage(catalogue, r.body.isEmpty ? {} : jsonDecode(r.body) as Map));
      await t.pumpWidget(ScreenUtilInit(
        designSize: const Size(375, 812),
        child: MaterialApp(
          key: UniqueKey(),
          home: UserDetailsPage(userData: const {'cust_code': 'C1', 'cust_name': 'CASH', 'cust_type': 'R'}, compCode: '110111', custType: 'R', api: api),
        ),
      ));
      await t.pumpAndSettle();

      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        await showCartCatalogue(t);
        // Search for the item, as a rep does (the catalogue loads in pages).
        await t.enterText(find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField)), 'Q${i}Z');
        await t.pump(const Duration(milliseconds: 600));
        await t.pumpAndSettle();
        await openFromCatalogue(t, 'V$i');
        expect(find.byType(ItemSheet), findsOneWidget, reason: 'the item sheet opens');
        await typeInto(t, 'Rate', txt(l['rate'] as num));
        if ((l['disc'] as num) != 0) await typeInto(t, 'Discount', txt(l['disc'] as num));
        if ((l['free'] as num) != 0) await typeInto(t, 'Free', txt(l['free'] as num));
        await typeInto(t, 'Quantity', txt(l['qty'] as num));
        await tapDialogAdd(t);
        expect(find.byType(ItemSheet), findsNothing, reason: 'line ${i + 1} saved');
      }

      final e = v['expected'] as Map<String, dynamic>;
      final byCode = {for (final m in screenLines(t)) m['item_code'].toString(): m};
      final got = [for (var i = 0; i < lines.length; i++) toPaise(num2(byCode['V$i']?['subtotal'], double.nan))];
      expect(got, (e['line_totals_paise'] as List).cast<int>(), reason: 'line totals in the cart');
      expect(toPaise(checkoutTotal(t)!), e['total_paise'], reason: 'cart total');
    });
  }
}
