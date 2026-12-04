// Real screens + production-shaped data (critical_audit_3c.md):
//  * customer list (home.dart + customer_list.dart, GET /allcust): 1,600
//    customers incl. empty/missing names and numeric phones;
//  * order history (order_history.dart, GET /order-reports): 1,300 orders
//    with int/double totals and a subtotal count;
//  * search + paging + refresh races, errors and stalled requests;
//  * catalogue stock that is fractional.
//
// home.dart and order_history.dart call the top-level `http.get` with no
// injection point, so their tests run inside FakeHttp.run (http.runWithClient).
// A row whose builder throws becomes an ErrorWidget — blank in a release build.
import 'dart:convert';
import 'dart:math';

import 'package:ezbiz/DetailWidgets/customer_info_card.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/HomeWidgets/customer_list.dart';
import 'package:ezbiz/pages/edit_order_page.dart';
import 'package:ezbiz/pages/history_tab.dart' show HistoryListRow;
import 'package:ezbiz/pages/home.dart';
import 'package:ezbiz/pages/order_history.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:ezbiz/ui/format.dart' show formatRupees;
import 'package:ezbiz/ui/shell.dart' show SkeletonList;
import 'package:ezbiz/widgets/list_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/prod_data.dart';
import 'support/prod_lists.dart';

const nCust = 1600;
const nOrders = 1300;

/// The test font draws every glyph 1 em wide (Roboto averages ~0.55 em), so
/// fixed rows such as "All Customers  N Results" (home.dart) and the date
/// filter row (order_history.dart) overflow in tests only. Scale text to
/// real-font widths so layout errors here are never test artefacts.
Widget app(Widget home) => ScreenUtilInit(
      designSize: const Size(375, 812),
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(0.55)),
          child: child!,
        ),
        home: home,
      ),
    );

/// A 390 x 844 phone: 8 customers / 5 orders per page.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Runs [body] with FlutterError reports captured instead of failing the
/// test immediately, so a walk can count every blank row first.
Future<List<FlutterErrorDetails>> captureErrors(Future<void> Function() body) async {
  final errors = <FlutterErrorDetails>[];
  final old = FlutterError.onError;
  FlutterError.onError = errors.add;
  try {
    await body();
  } finally {
    FlutterError.onError = old;
  }
  return errors;
}

String firstErrors(List<FlutterErrorDetails> e) => e
    .map((d) => d.exceptionAsString().split('\n').first)
    .toSet()
    .take(3)
    .join(' | ');

/// How far to scroll for the next step: one viewport, or past the visible
/// ErrorWidget rows. RenderErrorBox sizes itself to 100,000 px in an
/// unbounded list axis, so a row that threw is a 100k-px blank block — in a
/// release build the list is practically impossible to scroll past it.
double stepFor(WidgetTester tester, ScrollPosition p, Finder scrollable) {
  final step = p.viewportDimension * 0.9;
  final top = tester.getRect(scrollable).top;
  var past = 0.0;
  for (final e in find.byType(ErrorWidget).evaluate()) {
    final box = e.renderObject as RenderBox;
    past = max(past, box.localToGlobal(Offset.zero).dy + box.size.height - top - 1);
  }
  return max(step, past);
}

/// Height of the first blank row on screen (0 if none).
double blankRowHeight(WidgetTester tester) {
  final f = find.byType(ErrorWidget);
  return f.evaluate().isEmpty ? 0 : tester.getSize(f.first).height;
}

/// List indices currently rendered as ErrorWidget (the row threw in build).
Set<int> blankIndices(WidgetTester tester) => {
      for (final e in find.byType(ErrorWidget).evaluate())
        if (e.findAncestorWidgetOfExactType<IndexedSemantics>() case final s?) s.index,
    };

bool isErrorText(Widget w) =>
    w is Text &&
    RegExp(r"error|failed|retry|try again|can't reach|could not", caseSensitive: false)
        .hasMatch(w.data ?? '');

// ---------------------------------------------------------------- customers

List<dynamic> loadedUsers(WidgetTester tester) =>
    tester.widget<CustomerList>(find.byType(CustomerList)).users;

Finder customerScrollable() =>
    find.descendant(of: find.byType(CustomerList), matching: find.byType(Scrollable)).first;

ScrollPosition customerScroll(WidgetTester tester) =>
    tester.state<ScrollableState>(customerScrollable()).position;

/// Scrolls the customer list viewport by viewport (so every loaded row is
/// built) until [expected] customers are loaded or paging stalls.
/// Returns the indices of rows that rendered blank.
double maxBlankHeight = 0;
Future<Set<int>> walkCustomers(WidgetTester tester, int expected) async {
  final blank = <int>{};
  maxBlankHeight = 0;
  var stalled = 0;
  while (stalled < 5) {
    final before = loadedUsers(tester).length;
    final p = customerScroll(tester);
    while (true) {
      blank.addAll(blankIndices(tester));
      maxBlankHeight = max(maxBlankHeight, blankRowHeight(tester));
      if (p.pixels >= p.maxScrollExtent) break;
      p.jumpTo(min(p.pixels + stepFor(tester, p, customerScrollable()), p.maxScrollExtent));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    if (loadedUsers(tester).length >= expected && before == loadedUsers(tester).length) break;
    stalled = loadedUsers(tester).length == before ? stalled + 1 : 0;
    if (stalled > 0) {
      // Nudge like a user would: in debug builds a scroll notification sent
      // during layout (offset correction around a 100k-px blank row) makes
      // _fetchNextPage's setState throw "Build scheduled during frame", which
      // home.dart swallows, so that page request is skipped.
      p.jumpTo(max(0, p.pixels - 400));
      await tester.pump();
      p.jumpTo(p.maxScrollExtent);
      await tester.pumpAndSettle();
    }
  }
  blank.addAll(blankIndices(tester));
  return blank;
}

Future<http.Response> Function(http.Request) allcustHandler(List<Map<String, dynamic>> all,
        {Duration Function(Uri u)? delay, int Function(Uri u)? status}) =>
    (r) async {
      if (!r.url.path.endsWith('/allcust')) return http.Response('{}', 404);
      final d = delay?.call(r.url);
      if (d != null && d > Duration.zero) await Future<void>.delayed(d);
      final s = status?.call(r.url) ?? 200;
      if (s != 200) return http.Response('{"message":"Internal server error"}', s);
      return allcustResponse(all, r.url);
    };

Future<void> openHome(WidgetTester tester) async {
  phone(tester);
  await tester.pumpWidget(app(UserDataPage()));
  await tester.pump(); // post-frame: computes limit, fetches page 1
  await tester.pumpAndSettle();
}

String nameOf(dynamic u) => (u is Map ? u['cust_name'] : null)?.toString() ?? '';
List<String> codesOf(List<dynamic> users) => [for (final u in users) (u as Map)['cust_code'].toString()];

// ------------------------------------------------------------------ orders

ScrollPosition? orderScroll(WidgetTester tester) {
  final f = find.ancestor(of: find.textContaining('Order #').first, matching: find.byType(Scrollable));
  return f.evaluate().isEmpty ? null : tester.state<ScrollableState>(f.first).position;
}

/// index → ord_no for every order row built so far; blank = ErrorWidget rows.
class OrderWalk {
  final byIndex = <int, int>{};
  final blank = <int>{};
  void sample(WidgetTester tester) {
    for (final e in find.textContaining('Order #').evaluate()) {
      final idx = e.findAncestorWidgetOfExactType<IndexedSemantics>()?.index;
      final text = (e.widget as Text).data ?? '';
      final no = int.tryParse(text.replaceFirst('Order #', ''));
      if (idx != null && no != null) {
        if (byIndex[idx] != null && byIndex[idx] != no) {
          throw StateError('row $idx changed from ${byIndex[idx]} to $no');
        }
        byIndex[idx] = no;
      }
    }
    blank.addAll(blankIndices(tester));
  }

  List<int> get inOrder => [for (final k in (byIndex.keys.toList()..sort())) byIndex[k]!];
}

Future<OrderWalk> walkOrders(WidgetTester tester, {int maxStalls = 4}) async {
  final w = OrderWalk();
  var stalled = 0;
  while (stalled < maxStalls) {
    final before = w.byIndex.length + w.blank.length;
    final p = orderScroll(tester);
    if (p == null) break;
    final scrollable = find.ancestor(of: find.textContaining('Order #').first, matching: find.byType(Scrollable)).first;
    while (true) {
      w.sample(tester);
      if (p.pixels >= p.maxScrollExtent) break;
      p.jumpTo(min(p.pixels + stepFor(tester, p, scrollable), p.maxScrollExtent));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    w.sample(tester);
    stalled = (w.byIndex.length + w.blank.length) == before ? stalled + 1 : 0;
  }
  return w;
}

Future<http.Response> Function(http.Request) ordersHandler(List<Map<String, dynamic>> all,
        {Duration Function(Uri u, int nth)? delay, int Function(Uri u)? status}) {
  var nth = 0;
  return (r) async {
    if (!r.url.path.endsWith('/order-reports')) return http.Response('{}', 404);
    final d = delay?.call(r.url, nth++);
    if (d != null && d > Duration.zero) await Future<void>.delayed(d);
    final s = status?.call(r.url) ?? 200;
    if (s != 200) return http.Response('{"message":"Internal server error"}', s);
    return orderReportsResponse(all, r.url);
  };
}

Future<void> openOrders(WidgetTester tester) async {
  phone(tester);
  await tester.pumpWidget(app(const OrderHistoryPage()));
  await tester.pump();
  await tester.pumpAndSettle();
}

int pageOf(Uri u) => int.parse(u.queryParameters['page'] ?? '1');

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'comp_code': '110111', 'user_id': 'U1', 'auth_token': 'tok', 'device_id_v1': 'dev-1'});
  });

  group('customer list (home.dart, GET /allcust)', () {
    testWidgets('customers: 1,600 production customers scroll to the end with no blank rows',
        (tester) async {
      final all = prodCustomers(nCust);
      final server = FakeHttp(allcustHandler(all));
      late Set<int> blank;
      final errors = await captureErrors(() => server.run(() async {
            await openHome(tester);
            blank = await walkCustomers(tester, nCust);
          }));
      final users = loadedUsers(tester);
      final codes = codesOf(users);
      final blankRows = [
        for (final i in blank.toList()..sort())
          if (i < users.length) 'idx $i name=${jsonEncode((users[i] as Map)['cust_name'])} phone=${jsonEncode((users[i] as Map)['cust_phone'])}'
      ];
      // Blank rows first: at HEAD each is a 100,000-px block and the walk
      // cannot get through them (nor could a user).
      expect(blankRows, isEmpty,
          reason: '${blankRows.length} rows render blank, each ${maxBlankHeight.round()} px tall '
              '(walk reached ${codes.length} of $nCust); first: ${blankRows.take(3).join('; ')}; '
              'errors: ${firstErrors(errors)}');
      expect(errors, isEmpty, reason: firstErrors(errors));
      expect(codes.toSet().length, codes.length, reason: 'duplicate customers in the list');
      expect(codes, [for (final c in all) c['cust_code']], reason: 'reached ${codes.length} of $nCust, in server order');
    });

    Future<void> oneCustomer(WidgetTester tester, Map<String, dynamic> c, String mustShow) async {
      final all = [c];
      final server = FakeHttp(allcustHandler(all));
      final errors = await captureErrors(() => server.run(() => openHome(tester)));
      expect(find.byType(ErrorWidget), findsNothing,
          reason: 'row for ${jsonEncode(c)} renders as a ${blankRowHeight(tester).round()} px blank block: '
              '${firstErrors(errors)}');
      expect(errors, isEmpty, reason: firstErrors(errors));
      // The redesign shows "area · phone" on one line (missing parts hidden).
      expect(find.textContaining(mustShow), findsWidgets);
    }

    testWidgets('customers: row with empty cust_name "" renders', (tester) async {
      final c = prodCustomer(7)..['cust_name'] = '';
      await oneCustomer(tester, c, c['cust_phone'].toString());
    });

    testWidgets('customers: row with missing cust_name renders', (tester) async {
      final c = prodCustomer(13)..remove('cust_name');
      await oneCustomer(tester, c, c['cust_phone'].toString());
    });

    testWidgets('customers: row with numeric cust_phone renders the number', (tester) async {
      final c = prodCustomer(5); // cust_phone: 9000000005 (int on the wire)
      expect(c['cust_phone'], isA<int>());
      await oneCustomer(tester, c, '9000000005');
    });

    testWidgets('customers: results badge shows the server total, not the loaded count',
        (tester) async {
      final all = prodCustomers(nCust);
      final server = FakeHttp(allcustHandler(all));
      await captureErrors(() => server.run(() => openHome(tester)));
      final badge = tester.widget<Text>(find.byKey(const Key('customer-count')));
      expect(badge.data, '$nCust', reason: 'badge shows "${badge.data}"');
    });

    testWidgets('customers: search pages through every match with no duplicates', (tester) async {
      // Only named, string-phone customers so this isolates paging from 3c-1/3c-2.
      final all = prodCustomers(nCust)
          .where((c) => c['cust_name'] is String && (c['cust_name'] as String).isNotEmpty && c['cust_phone'] is String)
          .toList();
      final matches = all.where((c) => (c['cust_name'] as String).toLowerCase().contains('stores 1')).toList();
      final server = FakeHttp(allcustHandler(all));
      await server.run(() async {
        await openHome(tester);
        await tester.enterText(find.byType(TextField).first, 'stores 1');
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        await walkCustomers(tester, matches.length);
      });
      final codes = codesOf(loadedUsers(tester));
      expect(codes.toSet().length, codes.length, reason: 'duplicates');
      expect(codes, [for (final c in matches) c['cust_code']], reason: 'reached ${codes.length} of ${matches.length}');
    });

    testWidgets('customers: search typed while the next page is in flight never shows stale rows',
        (tester) async {
      final all = prodCustomers(nCust)
          .where((c) => c['cust_name'] is String && (c['cust_name'] as String).isNotEmpty && c['cust_phone'] is String)
          .toList();
      final server = FakeHttp(allcustHandler(all,
          delay: (u) => (u.queryParameters['name'] == null && pageOf(u) >= 2)
              ? const Duration(seconds: 2)
              : Duration.zero));
      await server.run(() async {
        await openHome(tester);
        final p = customerScroll(tester);
        p.jumpTo(p.maxScrollExtent); // asks for page 2 (slow)
        await tester.pump();
        expect(server.path('/allcust').where((u) => pageOf(u) == 2), isNotEmpty);
        await tester.enterText(find.byType(TextField).first, 'apollo');
        await tester.pump(const Duration(milliseconds: 450)); // debounce → page 1 of "apollo"
        await tester.pump();
        await tester.pump(const Duration(seconds: 3)); // stale page 2 lands
        await tester.pumpAndSettle();
      });
      final users = loadedUsers(tester);
      final stale = [for (final u in users) if (!nameOf(u).toLowerCase().contains('apollo')) nameOf(u)];
      final codes = codesOf(users);
      expect(stale, isEmpty, reason: '${stale.length} rows from the unfiltered page 2 mixed into "apollo" results: ${stale.take(3)}');
      expect(codes.toSet().length, codes.length, reason: 'duplicates');
    });

    testWidgets('customers: out-of-order search responses (ap slow, apollo fast) show only apollo results',
        (tester) async {
      final all = prodCustomers(nCust)
          .where((c) => c['cust_name'] is String && (c['cust_name'] as String).isNotEmpty && c['cust_phone'] is String)
          .toList();
      final expected = all.where((c) => (c['cust_name'] as String).toLowerCase().contains('apollo')).toList();
      final server = FakeHttp(allcustHandler(all,
          delay: (u) => u.queryParameters['name'] == 'ap' ? const Duration(seconds: 2) : Duration.zero));
      await server.run(() async {
        await openHome(tester);
        await tester.enterText(find.byType(TextField).first, 'ap');
        await tester.pump(const Duration(milliseconds: 450)); // "ap" request (slow)
        await tester.enterText(find.byType(TextField).first, 'apollo');
        await tester.pump(const Duration(milliseconds: 450)); // "apollo" request (fast)
        await tester.pump();
        await tester.pump(const Duration(seconds: 3)); // "ap" lands last
        await tester.pumpAndSettle();
      });
      final users = loadedUsers(tester);
      final wrong = [for (final u in users) if (!nameOf(u).toLowerCase().contains('apollo')) nameOf(u)];
      final codes = codesOf(users);
      expect(wrong, isEmpty, reason: '${wrong.length} rows from the stale "ap" response: ${wrong.take(3)}');
      expect(codes.toSet().length, codes.length, reason: 'duplicates');
      expect(codes.take(expected.length).toList(), [for (final c in expected.take(codes.length)) c['cust_code']]);
    });

    testWidgets('customers: page-1 server error shows an error with retry, not an empty list',
        (tester) async {
      final server = FakeHttp(allcustHandler(prodCustomers(50), status: (_) => 500));
      await server.run(() => openHome(tester));
      expect(find.byWidgetPredicate(isErrorText), findsWidgets,
          reason: 'a 500 on /allcust shows "0 Results" and an empty list with no message or retry');
    });

    testWidgets('customers: a stalled /allcust request times out and leaves the screen usable',
        (tester) async {
      final server = FakeHttp(neverResponds);
      await server.run(() async {
        phone(tester);
        await tester.pumpWidget(app(UserDataPage()));
        await tester.pump();
        await tester.pump(const Duration(seconds: 31));
        await tester.pump();
      });
      expect(find.byType(ListLoading), findsNothing,
          reason: 'still spinning after 31 s: raw http.get has no timeout (ApiClient uses 20 s)');
      expect(find.byWidgetPredicate(isErrorText), findsWidgets);
      await tester.pumpWidget(const SizedBox()); // dispose before the spinner keeps frames alive
    });

    testWidgets('customers: pull-to-refresh reloads page 1 without blanking or duplicating',
        (tester) async {
      final all = prodCustomers(200)
          .where((c) => c['cust_name'] is String && (c['cust_name'] as String).isNotEmpty && c['cust_phone'] is String)
          .toList();
      final server = FakeHttp(allcustHandler(all));
      await server.run(() async {
        await openHome(tester);
        await tester.fling(find.byType(CustomerList), const Offset(0, 500), 1500);
        await tester.pumpAndSettle();
      });
      final page1 = server.path('/allcust').where((u) => pageOf(u) == 1).length;
      expect(page1, 2, reason: 'pulling down the customer list did not refetch (no RefreshIndicator)');
      final codes = codesOf(loadedUsers(tester));
      expect(codes.toSet().length, codes.length);
      expect(codes, isNotEmpty);
    });

    testWidgets('customer page: numeric cust_phone from /allcust renders the customer card',
        (tester) async {
      phone(tester);
      final user = wire(prodCustomer(5)) as Map<String, dynamic>; // cust_phone 9000000005 (int)
      final errors = await captureErrors(() async {
        await tester.pumpWidget(app(UserDetailsPage(
          userData: user,
          compCode: '110111',
          custType: 'W',
          api: mockApi((r) async => shopDetailsPage([for (var i = 0; i < 5; i++) wire(prodItem(i)) as Map<String, dynamic>],
              r.body.isEmpty ? {} : jsonDecode(r.body) as Map)),
        )));
        await tester.pumpAndSettle();
      });
      expect(errors, isEmpty, reason: 'customer page throws in build (blank page): ${firstErrors(errors)}');
      expect(find.byType(CustomerInfoCard), findsOneWidget);
      expect(find.text('9000000005'), findsOneWidget);
    });
  });

  group('order history (order_history.dart, GET /order-reports)', () {
    testWidgets('orders: 1,300 production orders scroll to the end; subtotal count and totals',
        (tester) async {
      final all = [for (var i = 0; i < nOrders; i++) prodOrder(i)];
      final server = FakeHttp(ordersHandler(all));
      late OrderWalk w;
      final errors = await captureErrors(() => server.run(() async {
            await openOrders(tester);
            w = await walkOrders(tester);
          }));
      final seen = w.inOrder;
      expect(w.blank, isEmpty, reason: '${w.blank.length} order rows render blank: ${firstErrors(errors)}');
      expect(seen.toSet().length, seen.length, reason: 'duplicate orders');
      expect(seen, [for (final o in all) o['ord_no']], reason: 'reached ${seen.length} of $nOrders');
      final billable = all.where((o) => o['status_flag'] != 'C').toList();
      expect(find.text('${billable.length} orders'), findsOneWidget);
      final t = billable.fold<int>(0, (s, o) => s + ((o['trx_total'] as num) * 100).round());
      final net = billable.fold<int>(0, (s, o) => s + ((o['trx_netamount'] as num) * 100).round());
      // Summary card amounts (AmountText: Indian grouping, two decimals).
      expect(find.text(formatRupees(t / 100)), findsOneWidget, reason: 'Total Amount');
      expect(find.text(formatRupees(net / 100)), findsOneWidget, reason: 'Net Amount');
      expect(errors, isEmpty, reason: firstErrors(errors));
    });

    testWidgets('orders: refresh while the next page is in flight leaves no duplicates or reordering',
        (tester) async {
      final all = [for (var i = 0; i < 60; i++) prodOrder(i)];
      // nth: 0 = initial page 1, 1 = page 2 (slow), 2 = page 1 after refresh (slower).
      final server = FakeHttp(ordersHandler(all,
          delay: (u, nth) => switch (nth) {
                1 => const Duration(seconds: 2),
                2 => const Duration(seconds: 3),
                _ => Duration.zero,
              }));
      late OrderWalk w;
      await server.run(() async {
        await openOrders(tester);
        final p = orderScroll(tester)!;
        p.jumpTo(p.maxScrollExtent); // page 2 requested
        await tester.pump();
        await tester.tap(find.byIcon(Icons.refresh)); // page 1 again
        await tester.pump();
        await tester.pump(const Duration(seconds: 4)); // page 2 lands, then page 1
        await tester.pumpAndSettle();
        orderScroll(tester)!.jumpTo(0);
        await tester.pump();
        w = await walkOrders(tester);
      });
      final seen = w.inOrder;
      expect(seen.toSet().length, seen.length, reason: 'duplicate orders after refresh: $seen');
      expect(seen, [for (final o in all) o['ord_no']]);
    });

    testWidgets('orders: status filter change while a page is in flight shows only the new filter',
        (tester) async {
      final all = [for (var i = 0; i < 60; i++) prodOrder(i)];
      final server = FakeHttp(ordersHandler(all,
          delay: (u, nth) => (u.queryParameters['status'] == null && pageOf(u) == 2)
              ? const Duration(seconds: 2)
              : Duration.zero));
      late OrderWalk w;
      await server.run(() async {
        await openOrders(tester);
        final p = orderScroll(tester)!;
        p.jumpTo(p.maxScrollExtent); // page 2 of ALL (slow)
        await tester.pump();
        await tester.tap(find.text('Billed').first); // filter chip
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        orderScroll(tester)?.jumpTo(0);
        await tester.pump();
        w = await walkOrders(tester);
      });
      final billed = {for (final o in all) if (o['status_flag'] == 'Y') o['ord_no']};
      final wrong = [for (final n in w.inOrder) if (!billed.contains(n)) n];
      expect(wrong, isEmpty, reason: '${wrong.length} non-billed orders from the old filter in the Billed list');
    });

    testWidgets('orders: a server error is shown as an error, not "No matching orders"', (tester) async {
      final server = FakeHttp(ordersHandler(const [], status: (_) => 500));
      await server.run(() => openOrders(tester));
      expect(find.text('No matching orders'), findsNothing,
          reason: 'a 500 is presented as an empty result');
    });

    testWidgets('orders: a stalled /order-reports request times out', (tester) async {
      final server = FakeHttp(neverResponds);
      await server.run(() async {
        phone(tester);
        await tester.pumpWidget(app(const OrderHistoryPage()));
        await tester.pump();
        await tester.pump(const Duration(seconds: 31));
        await tester.pump();
      });
      expect(find.byType(SkeletonList), findsNothing,
          reason: 'still loading after 31 s: raw http.get has no timeout');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('orders: pull-to-refresh works on an empty result', (tester) async {
      final server = FakeHttp(ordersHandler(const []));
      await server.run(() async {
        await openOrders(tester);
        expect(find.text('No matching orders'), findsOneWidget);
        await tester.fling(find.text('No matching orders'), const Offset(0, 400), 1500);
        await tester.pumpAndSettle();
      });
      expect(server.path('/order-reports').length, 2,
          reason: 'empty state is not scrollable, so RefreshIndicator never fires');
    });

    testWidgets('orders: an order with no trx_total shows — instead of ₹0', (tester) async {
      final o = prodOrder(1)..remove('trx_total')..remove('trx_netamount');
      final server = FakeHttp(ordersHandler([o]));
      await server.run(() => openOrders(tester));
      expect(find.text('Order #${o['ord_no']}'), findsOneWidget);
      // The order row shows one amount (net) and it reads "—", with no ₹
      // figure anywhere in the row (the subtotal card's ₹0 is a real sum of
      // no amounts, so only the row is checked).
      final row = find.ancestor(of: find.text('Order #${o['ord_no']}'), matching: find.byType(HistoryListRow));
      expect(find.descendant(of: row, matching: find.text('—')), findsOneWidget, reason: 'missing amount displayed as a real ₹0');
      expect(find.descendant(of: row, matching: find.textContaining('₹')), findsNothing, reason: 'missing amount displayed as a real ₹0');
    });
  });

  group('catalogue stock', () {
    Future<http.Response> Function(http.Request) catalogue(List<Map<String, dynamic>> items) =>
        (r) async {
          if (r.url.path.endsWith('/shopdetails')) {
            return shopDetailsPage(items, r.body.isEmpty ? {} : jsonDecode(r.body) as Map);
          }
          return http.Response('{"data":[]}', 200);
        };

    List<Map<String, dynamic>> items() {
      final list = [for (var i = 0; i < 30; i++) wire(prodItem(i)) as Map<String, dynamic>];
      list[0]['item_qty'] = 12.5; // MTR / KG items carry fractional stock
      list[1]['item_qty'] = -2.25;
      return list;
    }

    testWidgets('catalogue: fractional stock 12.5 / -2.25 is shown as is, not truncated', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(UserDetailsPage(
        userData: const {'cust_code': 'C1', 'cust_type': 'R'},
        compCode: '110111',
        custType: 'R',
        api: mockApi(catalogue(items())),
      )));
      await tester.pumpAndSettle();
      expect(find.byType(ShopItemCard), findsWidgets);
      expect(find.text('12.5 in stock'), findsOneWidget,
          reason: 'shown: ${tester.widgetList<Text>(find.descendant(of: find.byKey(const Key('item-stock')), matching: find.byType(Text))).take(2).map((t) => t.data)}');
      expect(find.text('Stock −2.25'), findsOneWidget);
    });

    testWidgets('edit-order: existing line dialog shows catalogue stock, not the ordered qty', (tester) async {
      phone(tester);
      final cat = items();
      cat[5]['item_qty'] = 120; // item_code 2005
      await tester.pumpWidget(app(EditOrderPage(
        ordNo: 5,
        orderData: wire({
          'order': {
            'ord_no': 5,
            'ord_date': '2026-11-30',
            'ord_time': '10:00:00',
            'status': 'PENDING',
            'customer': {'code': 'C1', 'name': 'A', 'type': 'R'},
            'totals': {'trx_total': 240, 'trx_netamount': 240},
          },
          'items': [
            {'line_no': 1, 'item_code': '2005', 'item_name': cat[5]['item_name'], 'qty': 3, 'mrp': 90, 'price': 80, 'tax': 0, 'discount': 0, 'cess': 0, 'total': 240, 'free': 0},
          ],
        }) as Map<String, dynamic>,
        api: mockApi(catalogue(cat)),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cart-edit')).first);
      await tester.pumpAndSettle();
      final stock = tester.widget<TextField>(find.widgetWithText(TextField, 'Stock')).controller!.text;
      expect(stock, anyOf('120', '—', ''), reason: 'Stock field shows "$stock" (the ordered qty)');
    });
  });
}
