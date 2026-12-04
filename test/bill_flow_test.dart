// New Bill flow through the real order screen in bill mode, plus modules on
// Home. Server responses are production-shaped (support/prod_data.dart,
// support/bill_fixtures.dart).
import 'dart:async';
import 'dart:convert';

import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/billing/payment.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/pages/home.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bill_fixtures.dart';
import 'support/prod_data.dart';

Widget app(Widget home) => ScreenUtilInit(designSize: const Size(375, 812), child: MaterialApp(home: home));

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(420, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

/// Item: price 118 incl. 18% → rate 100.00, line 118.00.
Map<String, dynamic> item118() => wire({...prodItem(1), 'item_code': 'T1', 'item_name': 'TEST ITEM', 'item_price1': 118, 'item_tax': 18, 'item_disc': 0}) as Map<String, dynamic>;

class BillServer {
  final bills = <Map<String, dynamic>>[];
  final List<Future<http.Response> Function(http.Request)> responders = [];
  Completer<void>? hold;

  Future<http.Response> handle(http.Request r) async {
    if (r.url.path.endsWith('/shopdetails')) return shopDetailsPage([item118()], r.body.isEmpty ? {} : jsonDecode(r.body) as Map);
    if (r.url.path.endsWith('/bills')) {
      bills.add(jsonDecode(r.body) as Map<String, dynamic>);
      if (hold != null) await hold!.future;
      if (responders.isNotEmpty) return responders.removeAt(0)(r);
      return http.Response(jsonEncode({'bill': billR(), 'items': billItems()}), 201);
    }
    return http.Response('{"data":[]}', 200);
  }
}

Future<void> openBillCart(WidgetTester t, BillServer s, {Map<String, dynamic>? user}) async {
  tall(t);
  await t.pumpWidget(app(UserDetailsPage(
    userData: user ?? const {'cust_code': '1001', 'cust_name': 'Apollo', 'cust_type': 'R', 'display_balance': 500, 'old_bal': 400},
    compCode: 'C001',
    custType: 'R',
    api: mockApi(s.handle),
    billMode: true,
  )));
  await t.pumpAndSettle();
  await t.tap(find.descendant(of: find.byType(ShopItemCard), matching: find.byKey(const Key('add-item'))));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const Key('item-save')));
  await t.pumpAndSettle();
  // The "Item added to cart!" SnackBar covers the bottom bar until it times out.
  t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
  await t.pumpAndSettle();
}

Future<void> confirmAndPay(WidgetTester t, {PayMode? mode, String? amount}) async {
  await t.tap(find.text('Continue to payment').last);
  await t.pumpAndSettle();
  await t.tap(find.text('Save'));
  await t.pumpAndSettle();
  if (mode != null) {
    await t.tap(find.text(mode.label));
    await t.pumpAndSettle();
  }
  if (amount != null) {
    await t.enterText(find.byKey(const Key('amount-received')), amount);
    await t.pump();
  }
  await t.tap(find.byKey(const Key('pay-confirm')));
  // Pump briefly: error SnackBars disappear after 1.2 s.
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

String keyText(WidgetTester t, String key) => (t.widget<Text>(find.byKey(Key(key)))).data!;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'comp_code': 'C001', 'user_id': 'U1'}));

  group('company and modules', () {
    test('no company (older server) → orders only; garbage modules ignored', () {
      expect(CompanyInfo.fromJson(null).modules, ['O']);
      expect(CompanyInfo.fromJson({'modules': 'B'}).modules, ['O']);
      expect(CompanyInfo.fromJson({'modules': ['b', 'X']}).modules, ['B']);
      expect(CompanyInfo.fromJson({'modules': ['B', 'O'], 'gst_type': 'r'}).modules, ['O', 'B']);
      expect(CompanyInfo.fromJson({'gst_type': 'L'}).gstType, isNull);
    });

    Future<void> home(WidgetTester t, Object? company) async {
      await CompanyInfo.saveFromLogin(company);
      tall(t);
      // One customer: the redesign shows New order / New bill on the tapped card.
      final client = MockClient((r) async => http.Response(
          jsonEncode({
            'users': [
              {'cust_code': 'C1', 'cust_name': 'APOLLO MEDICALS', 'cust_type': 'R', 'display_balance': 0}
            ],
            'areas': [],
            'total': 1
          }),
          200));
      await http.runWithClient(() async {
        // The test font is far wider than real glyphs; scaled so the existing
        // header row fits (same workaround as prod_lists_extra_test.dart).
        await t.pumpWidget(ScreenUtilInit(
          designSize: const Size(375, 812),
          child: MaterialApp(
            builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(0.55)), child: child!),
            home: UserDataPage(),
          ),
        ));
        await t.pump();
        await t.pumpAndSettle();
      }, () => client);
    }

    // Module gating moved from Home's mode buttons to the customer card: a
    // tapped card offers only the flows the company has.
    Future<void> openCard(WidgetTester t) async {
      await t.tap(find.text('APOLLO MEDICALS'));
      await t.pumpAndSettle();
    }

    testWidgets('O only (and no company at all): order only, no bill button', (t) async {
      for (final c in [null, {'modules': ['O']}]) {
        await t.pumpWidget(const SizedBox()); // a fresh page each round
        await home(t, c);
        await openCard(t);
        expect(find.byKey(const Key('cust-new-bill')), findsNothing);
        expect(find.byKey(const Key('cust-new-order')), findsOneWidget);
      }
    });

    testWidgets('B only: "New bill" only', (t) async {
      await home(t, {'modules': ['B'], 'gst_type': 'N'});
      await openCard(t);
      expect(find.byKey(const Key('cust-new-bill')), findsOneWidget);
      expect(find.text('New bill'), findsOneWidget);
      expect(find.byKey(const Key('cust-new-order')), findsNothing);
      expect(find.text('New order'), findsNothing);
    });

    testWidgets('O + B: both buttons on the card; tapping again closes it', (t) async {
      await home(t, {'modules': ['O', 'B'], 'gst_type': 'R'});
      expect(find.byKey(const Key('cust-new-order')), findsNothing, reason: 'card starts closed');
      await openCard(t);
      expect(find.text('New order'), findsOneWidget);
      expect(find.text('New bill'), findsOneWidget);
      await openCard(t);
      expect(find.byKey(const Key('cust-new-order')), findsNothing);
      expect(find.byKey(const Key('cust-new-bill')), findsNothing);
    });
  });

  group('payment arithmetic', () {
    test('defaults and balances in paise, like the server', () {
      expect(defaultReceivedPaise(PayMode.cash, 23600), 23600);
      expect(defaultReceivedPaise(PayMode.upi, 23600), 23600);
      expect(defaultReceivedPaise(PayMode.credit, 23600), 0);
      expect(const BalanceView(oldPaise: 50000, billPaise: 23600, receivedPaise: 10000).newPaise, 63600);
      expect(parseReceivedPaise('100.10'), 10010);
      expect(parseReceivedPaise('-1'), isNull);
      expect(parseReceivedPaise('abc'), isNull);
    });
  });

  group('New Bill flow', () {
    testWidgets('title and button say Bill; confirmation shown; payment defaults; part payment; request; cart cleared; result screen', (t) async {
      final s = BillServer();
      await openBillCart(t, s);
      expect(find.textContaining('NEW BILL'), findsOneWidget);
      expect(find.text('Continue to payment'), findsOneWidget);
      expect(find.text('Place order'), findsNothing);

      await t.tap(find.text('Continue to payment'));
      await t.pumpAndSettle();
      expect(find.text(kBillConfirmText), findsOneWidget);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();

      // Cash: full total; balances from display_balance (500).
      expect(keyText(t, 'pay-old'), '₹500.00');
      expect(keyText(t, 'pay-bill'), '₹118.00');
      expect(keyText(t, 'pay-received'), '₹118.00');
      expect(keyText(t, 'pay-new'), '₹500.00');
      await t.tap(find.text('Credit'));
      await t.pump();
      expect(keyText(t, 'pay-received'), '₹0.00');
      expect(keyText(t, 'pay-new'), '₹618.00');
      await t.tap(find.text('UPI'));
      await t.pump();
      await t.enterText(find.byKey(const Key('amount-received')), '18.50');
      await t.pump();
      expect(keyText(t, 'pay-new'), '₹599.50'); // 500 + 118 − 18.50
      await t.tap(find.byKey(const Key('pay-confirm')));
      await t.pumpAndSettle();

      expect(s.bills, hasLength(1));
      final body = s.bills.single;
      expect(body['client_bill_id'], isA<String>());
      expect(body['payment'], {'mode': 'UPI', 'amount_received': 18.5});
      expect((body['order_details'] as List).single['subtotal'], 118.0);
      expect(find.byType(BillViewPage), findsOneWidget);
      expect(find.text('Share PDF'), findsOneWidget);
      expect(find.byKey(const Key('bill-print')), findsOneWidget); // Stage 3: Print is live (printing_test.dart)
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(find.text('Continue to payment'), findsNothing, reason: 'cart cleared after success');
    });

    testWidgets('double tap → one request', (t) async {
      final s = BillServer()..hold = Completer<void>();
      await openBillCart(t, s);
      await t.tap(find.text('Continue to payment'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('pay-confirm')));
      await t.pump();
      // While the first save is in flight the button is disabled and a second press does nothing.
      final bar = t.widget<CheckoutBar>(find.byType(CheckoutBar));
      expect(bar.onPressed, isNull);
      s.hold!.complete();
      await t.pumpAndSettle();
      expect(s.bills, hasLength(1));
    });

    testWidgets('timeout / network → Retry reuses the same client_bill_id, no second confirmation; cart kept until success', (t) async {
      final s = BillServer()..responders.add((_) async => throw http.ClientException('offline'));
      await openBillCart(t, s);
      await confirmAndPay(t);
      await t.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Continue to payment'), findsOneWidget, reason: 'cart kept');
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text(kBillConfirmText), findsNothing);
      expect(s.bills, hasLength(2));
      expect(s.bills[1]['client_bill_id'], s.bills[0]['client_bill_id']);
      expect(s.bills[1]['payment'], s.bills[0]['payment']);
      expect(find.byType(BillViewPage), findsOneWidget);
    });

    for (final (code, msg) in [
      (409, 'Company GST type not set — sync company settings first'),
      (403, 'Billing is not enabled for this company'),
    ]) {
      testWidgets('$code → message shown, cart kept, next Save asks again', (t) async {
        // UTF-8 like the real server (the 409 message has an em dash).
        final s = BillServer()
          ..responders.add((_) async => http.Response.bytes(utf8.encode(jsonEncode({'msg': msg, 'message': msg})), code,
              headers: {'content-type': 'application/json; charset=utf-8'}));
        await openBillCart(t, s);
        await confirmAndPay(t);
        expect(find.text(msg), findsOneWidget);
        expect(find.byType(BillViewPage), findsNothing);
        expect(find.text('Continue to payment'), findsOneWidget);
        t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
        await t.pumpAndSettle();
        await t.tap(find.text('Continue to payment'));
        await t.pumpAndSettle();
        expect(find.text(kBillConfirmText), findsOneWidget);
      });
    }

    testWidgets('production-shaped customer (numeric phone, string balance, no display_balance) never breaks the bill screen', (t) async {
      final s = BillServer();
      await openBillCart(t, s, user: wire({'cust_code': 1001, 'cust_name': 'X', 'cust_phone': 9800000000, 'old_bal': '250.5'}) as Map<String, dynamic>);
      await t.tap(find.text('Continue to payment'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(keyText(t, 'pay-old'), '₹250.50'); // falls back to old_bal
      expect(t.takeException(), isNull);
    });
  });
}
