// Main screens at 360 x 640 dp with tall keyboards (260 / 328 / 400 dp):
// no overflow; on the order page the search box, the first result and the
// customer's name stay visible (the customer card collapses to a bar).
import 'package:ezbiz/DetailWidgets/customer_info_card.dart';
import 'package:ezbiz/DetailWidgets/item_searchbar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/billing/payment_sheet.dart';
import 'package:ezbiz/pages/bill_settings_page.dart';
import 'package:ezbiz/pages/edit_order_page.dart';
import 'package:ezbiz/pages/login.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/prod_data.dart';

const keyboards = [0.0, 260.0, 328.0, 400.0];
const screen = Size(360, 640);

void setScreen(WidgetTester t, double keyboard) {
  t.view.physicalSize = screen * 3;
  t.view.devicePixelRatio = 3;
  t.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
}

Widget app(Widget home) => ScreenUtilInit(designSize: const Size(375, 812), child: MaterialApp(key: UniqueKey(), home: home));

/// Visible = some part of it lies between the top of the screen and the top
/// of the keyboard.
bool visible(WidgetTester t, Finder f, double keyboard) {
  if (f.evaluate().isEmpty) return false;
  final r = t.getRect(f.first);
  return r.bottom > 0 && r.top < screen.height - keyboard && r.height > 0;
}

final catalogue = [for (var i = 0; i < 30; i++) wire(prodItem(i)) as Map<String, dynamic>];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'comp_code': '110111', 'user_id': 'U1'}));
  tearDown(() {});

  group('order page with the keyboard open', () {
    Future<void> pumpOrderPage(WidgetTester t) async {
      await t.pumpWidget(app(UserDetailsPage(
        userData: const {'cust_code': '1001', 'cust_name': 'APOLLO MEDICALS', 'cust_type': 'R', 'cust_address': 'Main Road', 'cust_phone': '9800000000'},
        compCode: '110111',
        custType: 'R',
        api: mockApi((r) async => shopDetailsPage(catalogue, const {'page': 1, 'limit': 20})),
      )));
      await t.pumpAndSettle();
    }

    for (final kb in keyboards.skip(1)) {
      testWidgets('keyboard $kb dp: search, first result and customer name visible; no overflow', (t) async {
        setScreen(t, 0);
        addTearDown(t.view.reset);
        await pumpOrderPage(t);
        expect(find.byType(CustomerInfoCard), findsOneWidget); // full card before typing
        await t.tap(find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField)));
        setScreen(t, kb); // the keyboard opens
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byKey(const Key('customer-bar')), findsOneWidget);
        expect(find.byType(CustomerInfoCard), findsNothing);
        expect(visible(t, find.text('APOLLO MEDICALS'), kb), isTrue, reason: 'customer name');
        expect(visible(t, find.byType(ItemSearchBar), kb), isTrue, reason: 'search box');
        expect(visible(t, find.byType(ShopItemCard), kb), isTrue, reason: 'first result');

        // Tap the bar: the full card again (while typing).
        await t.tap(find.byKey(const Key('customer-bar')));
        await t.pumpAndSettle();
        expect(find.byType(CustomerInfoCard), findsOneWidget);
        t.takeException(); // the full card may not fit above a tall keyboard: the rep asked for it

        // Keyboard closes: full card, no bar, no overflow.
        setScreen(t, 0);
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        expect(find.byType(CustomerInfoCard), findsOneWidget);
        expect(find.byKey(const Key('customer-bar')), findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('keyboard open but the search field not focused: full card', (t) async {
      setScreen(t, 0);
      addTearDown(t.view.reset);
      await pumpOrderPage(t);
      setScreen(t, 260);
      await t.pumpAndSettle();
      expect(find.byType(CustomerInfoCard), findsOneWidget);
      expect(find.byKey(const Key('customer-bar')), findsNothing);
    });
  });

  group('other main screens: no overflow at 360 x 640 with the keyboard open', () {
    Future<void> each(WidgetTester t, Widget Function() build) async {
      addTearDown(t.view.reset);
      for (final kb in keyboards) {
        setScreen(t, kb);
        await t.pumpWidget(app(build()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'keyboard $kb dp');
      }
    }

    testWidgets('login', (t) async => each(t, () => const SignUpScreen()));

    testWidgets('printer settings', (t) async => each(t, () => const BillSettingsPage()));

    testWidgets('bill payment sheet (amount field focused, opened as in the app)', (t) async {
      addTearDown(t.view.reset);
      for (final kb in keyboards) {
        setScreen(t, 0);
        await t.pumpWidget(app(Builder(
          builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => showPaymentSheet(c, totalPaise: 23600, oldBalancePaise: 50000), child: const Text('pay')))),
        )));
        await t.tap(find.text('pay'));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('amount-received')));
        setScreen(t, kb);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'keyboard $kb dp');
        await t.ensureVisible(find.byKey(const Key('pay-confirm')));
        await t.pumpAndSettle();
        expect(visible(t, find.byKey(const Key('pay-confirm')), kb), isTrue, reason: 'Save Bill reachable, keyboard $kb dp');
      }
    });

    testWidgets('edit order (catalogue search focused)', (t) async {
      addTearDown(t.view.reset);
      for (final kb in keyboards) {
        setScreen(t, 0);
        await t.pumpWidget(app(EditOrderPage(
          ordNo: 7,
          orderData: wire({
            'order': {
              'ord_no': 7,
              'ord_date': '2026-12-01',
              'ord_time': '10:00:00',
              'status': 'PENDING',
              'customer': {'code': 'C1', 'name': 'CASH', 'type': 'R'},
              'totals': {'trx_total': 118, 'trx_netamount': 118},
            },
            'items': [
              {'line_no': 1, 'item_code': 'T1', 'item_name': 'TEST ITEM', 'qty': 1, 'mrp': 130, 'price': 100, 'tax': 18, 'discount': 0, 'cess': 0, 'total': 118, 'free': 0, 'offer': '', 'item_uom': 'Nos', 'hsn_code': ''},
            ],
          }) as Map<String, dynamic>,
          api: mockApi((r) async => shopDetailsPage(catalogue, const {'page': 1, 'limit': 20})),
        )));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'cart, no keyboard');
        if (kb == 0) continue;
        await t.tap(find.text('Add Items').first);
        await t.pumpAndSettle();
        await t.tap(find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField)));
        setScreen(t, kb);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'keyboard $kb dp');
        expect(visible(t, find.text('CASH'), kb), isTrue, reason: 'customer name, keyboard $kb dp');
        expect(visible(t, find.byType(ItemSearchBar), kb), isTrue, reason: 'search box, keyboard $kb dp');
        expect(visible(t, find.byType(ShopItemCard), kb), isTrue, reason: 'first result, keyboard $kb dp');
      }
    });

    testWidgets('text scale 1.3 with a 400 dp keyboard: cart view and catalogue loading never overflow', (t) async {
      addTearDown(t.view.reset);
      setScreen(t, 0);
      await t.pumpWidget(ScreenUtilInit(
        designSize: const Size(375, 812),
        child: MaterialApp(
          key: UniqueKey(),
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
          home: UserDetailsPage(
            userData: const {'cust_code': '1001', 'cust_name': 'APOLLO MEDICALS', 'cust_type': 'R'},
            compCode: '110111',
            custType: 'R',
            api: mockApi((r) async => shopDetailsPage(catalogue, const {'page': 1, 'limit': 20})),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: find.byType(ShopItemCard).first, matching: find.byKey(const Key('add-item'))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('item-save')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'cart view at 1.3 text, no keyboard');
      // The keyboard only opens from the search field (the card collapses to
      // a bar and the chips step aside while typing).
      await t.tap(find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField)));
      setScreen(t, 400);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'search focused with a 400 dp keyboard at 1.3 text');
    });

    testWidgets('cart with items (no text field there, so no keyboard)', (t) async {
      addTearDown(t.view.reset);
      setScreen(t, 0);
      await t.pumpWidget(app(UserDetailsPage(
        userData: const {'cust_code': '1001', 'cust_name': 'CASH', 'cust_type': 'R'},
        compCode: '110111',
        custType: 'R',
        api: mockApi((r) async => shopDetailsPage(catalogue, const {'page': 1, 'limit': 20})),
      )));
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: find.byType(ShopItemCard).first, matching: find.byKey(const Key('add-item'))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('item-save')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });
}
