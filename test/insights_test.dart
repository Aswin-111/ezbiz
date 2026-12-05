// GET /insights: model parsing, fetchInsights fallbacks (404, 500, timeout,
// network), the Insights tab and the Home dashboard's use of it.
import 'dart:async';
import 'dart:convert';

import 'package:ezbiz/pages/home_dashboard.dart';
import 'package:ezbiz/pages/insights_page.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/services/insights_api.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/prod_data.dart';

// 11:30 IST on Sat 5 Dec 2026.
final _now = DateTime.utc(2026, 12, 5, 6);

String _d(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _totals({int orders = 0, int ordersCount = 0, int bills = 0, int billsCount = 0, int collected = 0}) => {
      'sales_paise': orders + bills,
      'orders_paise': orders,
      'orders_count': ordersCount,
      'bills_paise': bills,
      'bills_count': billsCount,
      'collected_paise': collected,
      'avg_bill_paise': billsCount == 0 ? 0 : (bills / billsCount).round(),
    };

List<Map<String, dynamic>> _days(DateTime from, int n, int Function(int i) sales, {int Function(int i)? orders, int Function(int i)? bills, int Function(int i)? collected}) => [
      for (var i = 0; i < n; i++)
        {
          'date': _d(DateTime(from.year, from.month, from.day + i)),
          'sales_paise': sales(i),
          'orders_paise': sales(i),
          'bills_paise': 0,
          'orders_count': orders?.call(i) ?? 0,
          'bills_count': bills?.call(i) ?? 0,
          'collected_paise': collected?.call(i) ?? 0,
        },
    ];

/// A 30-day response like the backend's, 5 Nov–4 Dec style numbers.
Map<String, dynamic> _insights30({bool zero = false}) {
  final from = DateTime(2026, 11, 6), prevFrom = DateTime(2026, 10, 7);
  return {
    'range': {'from': '2026-11-06', 'to': '2026-12-05', 'days': 30},
    'previous': {'from': '2026-10-07', 'to': '2026-11-05', 'days': 30},
    'totals': zero ? _totals() : _totals(orders: 44516000, ordersCount: 214, bills: 3680000, billsCount: 20, collected: 3000000),
    'previous_totals': zero ? _totals() : _totals(orders: 40736000, ordersCount: 200, bills: 3420000, billsCount: 18, collected: 2500000),
    'daily': _days(from, 30, (i) => zero ? 0 : 1000000 + i * 50000),
    'previous_daily': _days(prevFrom, 30, (i) => zero ? 0 : 900000 + i * 40000),
    'months': [
      for (final (i, m) in ['2026-07', '2026-08', '2026-09', '2026-10', '2026-11', '2026-12'].indexed)
        {'month': m, 'sales_paise': zero ? 0 : [31000000, 36000000, 33000000, 42000000, 46000000, 19000000][i], 'orders_paise': 0, 'bills_paise': 0, 'mtd': i == 5},
    ],
    'top_items': zero
        ? []
        : [
            {'item_code': '821', 'item_name': '3 PLY SURGICAL MASK 50', 'value_paise': 4820000, 'qty': 120},
            {'item_code': '822', 'item_name': '20 20 BISCUIT 25/-', 'value_paise': 3150000, 'qty': 90},
            {'item_code': '823', 'item_name': '', 'value_paise': 2200000, 'qty': 44.5},
          ],
    'payment_mix': {'cash_paise': 1000000, 'upi_paise': 2000000, 'credit_paise': 680000, 'cash_count': 5, 'upi_count': 10, 'credit_count': 5},
  };
}

http.Response _json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void _prefs({List<String> modules = const ['O', 'B']}) => SharedPreferences.setMockInitialValues({
      'user_name': 'Ravi',
      'company': jsonEncode({'modules': modules}),
    });

Widget _app(Widget page, {double textScale = 1}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: page),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: c!),
    );

void _size(WidgetTester t, Size s) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  group('Insights model', () {
    test('parses the full contract (paise ints)', () {
      final i = Insights.fromJson(wire(_insights30()));
      expect(i.range.from, '2026-11-06');
      expect(i.range.days, 30);
      expect(i.range.toDate, DateTime(2026, 12, 5));
      expect(i.previous.to, '2026-11-05');
      expect(i.totals.salesPaise, 48196000);
      expect(i.totals.ordersCount, 214);
      expect(i.totals.billsCount, 20);
      expect(i.totals.avgBillPaise, 184000);
      expect(i.previousTotals.ordersCount, 200);
      expect(i.daily, hasLength(30));
      expect(i.daily.first.day, DateTime(2026, 11, 6));
      expect(i.daily.last.salesPaise, 1000000 + 29 * 50000);
      expect(i.previousDaily, hasLength(30));
      expect(i.months, hasLength(6));
      expect(i.months.last.mtd, isTrue);
      expect(i.months.first.start, DateTime(2026, 7));
      expect(i.topItems.first.itemName, '3 PLY SURGICAL MASK 50');
      expect(i.topItems.last.label, '823', reason: 'code when the name is empty');
      expect(i.topItems.last.qty, 44.5);
      expect(i.paymentMix.upiPaise, 2000000);
      expect(i.paymentMix.creditCount, 5);
      expect(i.isEmpty, isFalse);
    });

    test('missing fields read as zero / empty; strings and doubles tolerated', () {
      final i = Insights.fromJson({
        'totals': {'orders_paise': '1500', 'bills_paise': 2500.4, 'bills_count': 2},
        'daily': [
          {'date': '2026-12-05'},
          'junk',
          {'date': 'not a date', 'orders_paise': 100},
        ],
        'months': [
          {'month': '2026-13', 'sales_paise': 5},
        ],
      });
      expect(i.totals.ordersPaise, 1500);
      expect(i.totals.billsPaise, 2500);
      expect(i.totals.salesPaise, 4000, reason: 'orders + bills when sales_paise is missing');
      expect(i.totals.avgBillPaise, 1250, reason: 'computed when missing');
      expect(i.totals.collectedPaise, 0);
      expect(i.previousTotals.isZero, isTrue);
      expect(i.daily, hasLength(2));
      expect(i.daily.first.salesPaise, 0);
      expect(i.daily.last.day, isNull);
      expect(i.daily.last.salesPaise, 100);
      expect(i.months.single.start, isNull);
      expect(i.months.single.mtd, isFalse);
      expect(i.topItems, isEmpty);
      expect(i.previous.from, '');
      expect(i.paymentMix.cashPaise, 0);

      final empty = Insights.fromJson(null);
      expect(empty.isEmpty, isTrue);
      expect(empty.daily, isEmpty);
      expect(Insights.fromJson(wire(_insights30(zero: true))).isEmpty, isTrue);
    });
  });

  group('fetchInsights', () {
    final range = DateRange(from: DateTime(2026, 11, 6), to: DateTime(2026, 12, 5));

    test('sends from/to as yyyy-MM-dd and parses 200', () async {
      Uri? seen;
      final api = mockApi((r) async {
        seen = r.url;
        return _json(_insights30());
      });
      final i = await fetchInsights(api, range: range);
      expect(seen!.path, '/insights');
      expect(seen!.queryParameters, {'from': '2026-11-06', 'to': '2026-12-05'});
      expect(i, isNotNull);
      expect(i!.totals.ordersCount, 214);
    });

    test('null on 404 (older server), 500, 401 and a non-insights body', () async {
      for (final res in [
        _json({'message': 'Not found'}, 404),
        http.Response('<html>Cannot GET /insights</html>', 404),
        _json({'message': 'boom'}, 500),
        _json({'message': 'unauthorised'}, 401),
        _json([1, 2, 3]),
        _json({'data': []}),
        http.Response('not json', 200),
      ]) {
        expect(await fetchInsights(mockApi((_) async => res), range: range), isNull, reason: '${res.statusCode} ${res.body}');
      }
    });

    test('null on timeout and on network errors; never throws', () async {
      final slow = ApiClient(
        client: MockClient((_) => Future.delayed(const Duration(seconds: 2), () => _json(_insights30()))),
        baseUrl: 'https://test.invalid',
        headers: () async => {},
        onUnauthorized: () {},
        defaultTimeout: const Duration(milliseconds: 50),
      );
      expect(await fetchInsights(slow, range: range), isNull);
      final hanging = mockApi((_) => Completer<http.Response>().future);
      expect(await fetchInsights(hanging, range: range, timeout: const Duration(milliseconds: 50)), isNull);
      expect(await fetchInsights(mockApi((_) async => throw http.ClientException('offline')), range: range), isNull);
      expect(await fetchInsights(mockApi((_) async => throw StateError('bad')), range: range), isNull);
    });
  });

  group('InsightsPage', () {
    testWidgets('data: KPI tiles, trend, monthly and top items (default last 30 days)', (t) async {
      _size(t, const Size(420, 2200));
      _prefs();
      Uri? seen;
      await t.pumpWidget(_app(InsightsPage(
        now: () => _now,
        api: mockApi((r) async {
          seen = r.url;
          return _json(_insights30());
        }),
      )));
      await t.pumpAndSettle();
      expect(seen!.queryParameters, {'from': '2026-11-06', 'to': '2026-12-05'});
      expect(find.byKey(const Key('insights-page')), findsOneWidget);
      expect(find.text('Insights'), findsOneWidget);
      expect(find.byType(DateRangePill), findsOneWidget);
      expect(find.text('6 Nov – 5 Dec 2026'), findsOneWidget);
      // Sales ₹4,81,960 vs ₹4,41,560 → +9.1 %.
      expect(find.text('₹4.82L'), findsOneWidget);
      expect(find.text('9.1%'), findsOneWidget);
      expect(find.text('214'), findsOneWidget);
      expect(find.text('+14'), findsOneWidget);
      expect(find.byKey(const Key('kpi-avg-bill')), findsOneWidget);
      expect(find.text('₹1,840'), findsOneWidget);
      expect(find.byKey(const Key('kpi-bills')), findsNothing);
      expect(find.text('Sales trend'), findsOneWidget);
      expect(find.text('Daily, 6 Nov – 5 Dec'), findsOneWidget);
      expect(find.byType(LineChart), findsOneWidget);
      expect(find.text('Monthly sales'), findsOneWidget);
      expect(find.text('Jul – Dec 2026'), findsOneWidget);
      expect(find.byType(BarChart), findsOneWidget);
      expect(find.text('Top items'), findsOneWidget);
      expect(find.text('3 PLY SURGICAL MASK 50'), findsOneWidget);
      expect(find.text('823'), findsOneWidget);
      expect(find.byType(EmptyState), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('orders-only company: no Avg bill tile', (t) async {
      _size(t, const Size(420, 2200));
      _prefs(modules: ['O']);
      await t.pumpWidget(_app(InsightsPage(now: () => _now, api: mockApi((_) async => _json(_insights30())))));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('kpi-orders')), findsOneWidget);
      expect(find.byKey(const Key('kpi-avg-bill')), findsNothing);
    });

    testWidgets('bills-only company: Bills and Avg bill tiles, no Orders', (t) async {
      _size(t, const Size(420, 2200));
      _prefs(modules: ['B']);
      await t.pumpWidget(_app(InsightsPage(now: () => _now, api: mockApi((_) async => _json(_insights30())))));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('kpi-orders')), findsNothing);
      expect(find.byKey(const Key('kpi-bills')), findsOneWidget);
      expect(find.byKey(const Key('kpi-avg-bill')), findsOneWidget);
    });

    testWidgets('all totals zero: empty state, no charts', (t) async {
      _size(t, const Size(420, 1400));
      _prefs();
      await t.pumpWidget(_app(InsightsPage(now: () => _now, api: mockApi((_) async => _json(_insights30(zero: true))))));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('insights-empty')), findsOneWidget);
      expect(find.text('No sales in these dates yet'), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
      expect(find.byType(BarChart), findsNothing);
      expect(find.byType(KpiTile), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('404: calm server-update state; Try again loads the charts', (t) async {
      _size(t, const Size(420, 2200));
      _prefs();
      var status = 404;
      await t.pumpWidget(_app(InsightsPage(
        now: () => _now,
        api: mockApi((_) async => status == 404 ? _json({'message': 'Not found'}, 404) : _json(_insights30())),
      )));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('insights-update')), findsOneWidget);
      expect(find.text('Insights need a server update'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
      status = 200;
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('insights-update')), findsNothing);
      expect(find.byType(LineChart), findsOneWidget);
    });

    testWidgets('choosing dates refetches with the new range', (t) async {
      _size(t, const Size(420, 2200));
      _prefs();
      final queries = <Map<String, String>>[];
      await t.pumpWidget(_app(InsightsPage(
        now: () => _now,
        api: mockApi((r) async {
          queries.add(r.url.queryParameters);
          return _json(_insights30());
        }),
      )));
      await t.pumpAndSettle();
      await t.tap(find.byType(DateRangePill));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('date-preset-last7')));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Apply'));
      await t.pumpAndSettle();
      expect(queries.last, {'from': '2026-11-29', 'to': '2026-12-05'});
      expect(find.text('Last 7 days'), findsOneWidget);
    });

    testWidgets('360×640 at 130 % text: no overflow while scrolling through', (t) async {
      _size(t, const Size(360, 640));
      _prefs();
      await t.pumpWidget(_app(InsightsPage(now: () => _now, api: mockApi((_) async => _json(_insights30()))), textScale: 1.3));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      for (var i = 0; i < 6; i++) {
        await t.drag(find.byKey(const Key('insights-page')), const Offset(0, -300));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      expect(find.text('Top items'), findsOneWidget);
    });

    testWidgets('360×640 at 130 % text: empty and server-update states fit', (t) async {
      _size(t, const Size(360, 640));
      _prefs();
      await t.pumpWidget(_app(InsightsPage(now: () => _now, api: mockApi((_) async => _json(_insights30(zero: true)))), textScale: 1.3));
      await t.pumpAndSettle();
      expect(find.text('No sales in these dates yet'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(_app(InsightsPage(key: UniqueKey(), now: () => _now, api: mockApi((_) async => _json({}, 404))), textScale: 1.3));
      await t.pumpAndSettle();
      expect(find.text('Insights need a server update'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('HomeDashboard', () {
    final order = {
      'ord_no': 41,
      'cust_name': 'ANIL STORES',
      'ord_date': '2026-12-05',
      'trx_netamount': 1500,
      'status_flag': 'N',
      'createdAt': '2026-12-05T04:00:00.000Z',
    };

    Map<String, dynamic> week() => {
          'range': {'from': '2026-11-29', 'to': '2026-12-05', 'days': 7},
          'previous': {'from': '2026-11-22', 'to': '2026-11-28', 'days': 7},
          'totals': _totals(orders: 5000000, ordersCount: 30),
          'previous_totals': _totals(orders: 4000000, ordersCount: 25),
          'daily': _days(DateTime(2026, 11, 29), 7, (i) => i == 6 ? 1234500 : (i == 5 ? 987600 : 400000), orders: (i) => i == 6 ? 3 : 1, bills: (i) => i == 6 ? 2 : 0, collected: (i) => i == 6 ? 500000 : 0),
          'previous_daily': _days(DateTime(2026, 11, 22), 7, (_) => 500000),
          'months': [],
          'top_items': [],
          'payment_mix': {},
        };

    Future<List<Uri>> pump(WidgetTester t, {required bool insights}) async {
      _size(t, const Size(420, 1600));
      _prefs();
      final seen = <Uri>[];
      await t.pumpWidget(_app(HomeDashboard(
        now: () => _now,
        api: mockApi((r) async {
          seen.add(r.url);
          return switch (r.url.path) {
            '/insights' => insights ? _json(week()) : _json({'message': 'Not found'}, 404),
            '/order-reports' => _json({'data': [order]}),
            '/bill-reports' => _json({'data': []}),
            _ => _json({}, 404),
          };
        }),
      )));
      await t.pumpAndSettle();
      return seen;
    }

    testWidgets('uses /insights numbers for Today and the week when available', (t) async {
      final seen = await pump(t, insights: true);
      final ins = seen.firstWhere((u) => u.path == '/insights');
      expect(ins.queryParameters, {'from': '2026-11-29', 'to': '2026-12-05'});
      expect(find.byKey(const Key('home-dashboard')), findsOneWidget);
      final today = find.byKey(const Key('today-card'));
      expect(find.descendant(of: today, matching: find.text('₹12,345.00')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.text('25.0% vs yesterday')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.text('Sat, 5 Dec')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.text('3')), findsOneWidget, reason: 'orders today');
      expect(find.descendant(of: today, matching: find.text('2')), findsOneWidget, reason: 'bills today');
      expect(find.descendant(of: today, matching: find.text('₹5k')), findsOneWidget, reason: 'collected today');
      final weekCard = find.byKey(const Key('week-card'));
      expect(weekCard, findsOneWidget);
      expect(find.descendant(of: weekCard, matching: find.text('₹50,000')), findsOneWidget);
      expect(find.descendant(of: weekCard, matching: find.text('+25.0%')), findsOneWidget);
      expect(find.descendant(of: weekCard, matching: find.byType(WeekColumns)), findsOneWidget);
      expect(t.widget<WeekColumns>(find.byType(WeekColumns)).values.last, 12345);
      // Recent activity still comes from the order list.
      expect(find.text('Order #41'), findsOneWidget);
      expect(find.byKey(const Key('tile-new-order')), findsOneWidget);
      expect(find.byKey(const Key('tile-new-bill')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('404 on /insights: on-device numbers, no week chart, no error', (t) async {
      final seen = await pump(t, insights: false);
      expect(seen.map((u) => u.path), containsAll(['/insights', '/order-reports', '/bill-reports']));
      final today = find.byKey(const Key('today-card'));
      expect(find.descendant(of: today, matching: find.text('₹1,500.00')), findsOneWidget);
      expect(find.textContaining('vs yesterday'), findsNothing);
      expect(find.byKey(const Key('week-card')), findsNothing);
      expect(find.byType(InfoBanner), findsNothing);
      expect(find.text('Order #41'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
