import 'dart:convert';

import 'package:ezbiz/pages/order_detail.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

ApiClient _api(Map<String, dynamic> order) => ApiClient(
  client: MockClient((_) async => http.Response(jsonEncode(order), 200)),
  baseUrl: 'https://test.invalid',
  headers: () async => {'Content-Type': 'application/json'},
  onUnauthorized: () {},
);

Widget _wrap(Widget child) => ScreenUtilInit(
  designSize: const Size(375, 812),
  child: MaterialApp(home: child),
);

AppButton _button(WidgetTester t, String key) =>
    t.widget<AppButton>(find.byKey(Key(key)));

/// The tooltip wrapping the keyed action button.
String? _tooltip(WidgetTester t, String key) => t
    .widget<Tooltip>(
      find.ancestor(of: find.byKey(Key(key)), matching: find.byType(Tooltip)).first,
    )
    .message;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('billed order: Edit and Delete are disabled', (tester) async {
    await tester.pumpWidget(
      _wrap(
        OrderDetailPage(
          ordNo: 7,
          api: _api({
            'order': {
              'ord_no': 7,
              'status': 'BILLED',
              'customer': {'name': 'A'},
              'totals': {'trx_total': 10, 'trx_netamount': 10},
            },
            'items': [],
            'computed_summary': {'tax': 1.5, 'discount': 2},
          }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_button(tester, 'order-edit').onPressed, isNull);
    expect(_button(tester, 'order-delete').onPressed, isNull);
  });

  testWidgets('cancelled order: shows Cancelled, Edit and Delete disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        OrderDetailPage(
          ordNo: 9,
          api: _api({
            'order': {
              'ord_no': 9,
              'status': 'CANCELLED',
              'customer': {'name': 'A'},
              'totals': {'trx_total': 10, 'trx_netamount': 10},
            },
            'items': [],
            'computed_summary': {'tax': 0, 'discount': 0},
          }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancelled'), findsWidgets);
    expect(find.text('Pending'), findsNothing);
    expect(_button(tester, 'order-edit').onPressed, isNull);
    expect(_button(tester, 'order-delete').onPressed, isNull);
    expect(
      _tooltip(tester, 'order-edit'),
      'Cancelled in the billing software',
    );
  });

  testWidgets('pending order: Edit and Delete enabled; summary in rupees', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        OrderDetailPage(
          ordNo: 8,
          api: _api({
            'order': {
              'ord_no': 8,
              'status': 'PENDING',
              'customer': {'name': 'A'},
              'totals': {'trx_total': 10, 'trx_netamount': 10},
            },
            'items': [],
            'computed_summary': {'tax': 1.5, 'discount': 2},
          }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_button(tester, 'order-edit').onPressed, isNotNull);
    expect(_button(tester, 'order-delete').onPressed, isNotNull);
    expect(find.text('1.5%'), findsNothing);
    expect(find.text('2%'), findsNothing);
    expect(find.text('₹1.50'), findsOneWidget);
    expect(find.text('₹2.00'), findsOneWidget);
    expect(find.text('₹0.00'), findsOneWidget); // missing subtotal
  });

  testWidgets('missing totals, items, customer and summary do not crash', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        OrderDetailPage(
          ordNo: 9,
          api: _api({
            'order': {'ord_no': 9, 'status': 'PENDING'},
          }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('SUMMARY'), findsOneWidget); // totals card rendered
  });
}
