// On-device end-to-end suite: the real app against the local backend over
// `adb reverse`, driven by backend/scripts/e2e-run.ps1. Nothing here is in
// the app itself; the app runs unchanged (debug build).
//
//   flutter drive --driver test_driver/integration_test.dart \
//     --target integration_test/e2e_test.dart \
//     --dart-define=API_BASE_URL=http://127.0.0.1:8080 \
//     --dart-define=E2E_USER=TESTBILL --dart-define=E2E_PASSWORD=... \
//     [--use-application-binary <the same APK for every phase>]
//
// One APK serves every phase (a rebuilt APK is reinstalled, which resets the
// device ID). The phase comes from the server, so nothing is passed per run;
// the orchestrator switches gst_type between runs:
//   probe  login refused (device not approved): report the device ID
//   main   gst N: 1 item list, 2 cart, 3 edit order, 6 printer test prints,
//          4 bills N (cash, credit + part payment, history, reprint, PDF)
//   R / C  gst R / C: 5 the same bill checks for that gst_type, printed
// Optional flow filter: /sdcard/Android/data/<app>/files/e2e-flows.txt
// (e.g. "6,4"), written by the orchestrator for `-Only print`.
//
// Every check is compared with money.dart and then with the server. The
// report (checks, screenshots, print-job manifest, PDF names) goes to the
// driver (test_driver/integration_test.dart) as JSON.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ezbiz/Consts/consts.dart';
import 'package:ezbiz/DetailWidgets/cart_item_card.dart';
import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/DetailWidgets/item_searchbar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/billing/bill_pdf.dart';
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/billing/device_settings.dart';
import 'package:ezbiz/billing/payment_sheet.dart';
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:ezbiz/main.dart' as app;
import 'package:ezbiz/pages/app_shell.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/pages/home.dart';
import 'package:ezbiz/pages/order_pdf.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/widgets/list_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

var phase = 'start';
const user = String.fromEnvironment('E2E_USER', defaultValue: 'TESTBILL');
const password = String.fromEnvironment('E2E_PASSWORD');
/// Flows to run in the main phase (`-Only print` runs 6,4 only).
var flows = '1,2,3,4,6';
bool want(String n) => flows.split(',').map((e) => e.trim()).contains(n);

late final IntegrationTestWidgetsFlutterBinding binding;
final report = <String, dynamic>{'checks': <Map<String, dynamic>>[], 'print_jobs': <Map<String, dynamic>>[], 'pdfs': <String>[], 'screens': <String>[]};
List<Map<String, dynamic>> get checks => report['checks'] as List<Map<String, dynamic>>;
var _shot = 0;

// ------------------------------------------------------------------ helpers

void check(String flow, String name, bool ok, [Object? detail]) {
  checks.add({'flow': flow, 'name': name, 'ok': ok, if (detail != null) 'detail': '$detail'});
  // ignore: avoid_print
  print('E2E ${ok ? 'PASS' : 'FAIL'} [$flow] $name${detail != null ? ' — $detail' : ''}');
}

Future<void> shot(WidgetTester t, String name) async {
  await t.pump();
  final n = '${phase}_${(++_shot).toString().padLeft(2, '0')}_$name';
  try {
    await binding.takeScreenshot(n);
    (report['screens'] as List).add(n);
  } catch (e) {
    // ignore: avoid_print
    print('E2E screenshot $n failed: $e');
  }
}

Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

/// Screens shot once per phase (redesign review), not on every visit.
final _shotOnce = <String>{};
Future<void> shotOnce(WidgetTester t, String name) async {
  if (_shotOnce.add(name)) await shot(t, name);
}

/// Pumps real time until [f] finds something (the app talks to a real server).
Future<void> waitFor(WidgetTester t, Finder f, {int seconds = 30, String? what}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    await t.pump();
    if (f.evaluate().isNotEmpty) return;
    await wait(150);
  }
  throw TestFailure('Timed out after ${seconds}s waiting for ${what ?? f}');
}

Future<void> waitGone(WidgetTester t, Finder f, {int seconds = 30}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    await t.pump();
    if (f.evaluate().isEmpty) return;
    await wait(150);
  }
  throw TestFailure('Timed out after ${seconds}s waiting for $f to go away');
}

/// pumpAndSettle that tolerates endless animations (spinners).
Future<void> settle(WidgetTester t, [int ms = 400]) async {
  await wait(ms);
  try {
    await t.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 4));
  } catch (_) {
    await t.pump();
  }
}

/// Lazy lists only build what is near the screen: scroll until [f] exists.
Future<void> reveal(WidgetTester t, Finder f) async {
  if (f.evaluate().isNotEmpty) return;
  final s = find.byType(Scrollable);
  if (s.evaluate().isEmpty) return;
  for (final delta in [300.0, -300.0]) {
    try {
      await t.scrollUntilVisible(f, delta, scrollable: s.first, maxScrolls: 40);
      return;
    } catch (_) {}
  }
}

Future<void> tap(WidgetTester t, Finder f, {int ms = 400}) async {
  await reveal(t, f);
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first, warnIfMissed: false);
  await settle(t, ms);
}

void clearSnackBars(WidgetTester t) {
  for (final s in t.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
    s.clearSnackBars();
  }
}

Finder dialogField(String label) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == label);

Future<void> typeField(WidgetTester t, String label, String text) async {
  final f = dialogField(label);
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f, warnIfMissed: false);
  await t.pump();
  await t.enterText(f, text);
  await t.pump();
}

String fieldText(WidgetTester t, String label) => t.widget<TextField>(dialogField(label)).controller!.text;

Finder shopCard(String code) => find.byWidgetPredicate((w) => w is ShopItemCard && w.item['item_code'].toString() == code);
Finder cartCard(String code) => find.byWidgetPredicate((w) => w is CartItemCard && w.item['item_code'].toString() == code);

double? checkoutTotal(WidgetTester t) {
  final f = find.byType(CheckoutBar);
  return f.evaluate().isEmpty ? null : t.widget<CheckoutBar>(f.first).total;
}

Future<Map<String, dynamic>> shopPage(int page, {int limit = 50}) async {
  final r = await ApiClient.shared.post('/shopdetails', body: {'page': page, 'limit': limit});
  if (r.statusCode != 200) throw TestFailure('POST /shopdetails → ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
}

Future<Map<String, dynamic>> apiGet(String path, [Map<String, String>? query]) async {
  final r = await ApiClient.shared.get(path, query: query);
  if (r.statusCode != 200) throw TestFailure('GET $path → ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
}

double d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? double.nan;
int p(Object? v) => toPaise(d(v));

/// Back to the customer list (the Customers tab of the app shell) with a
/// clean stack (after a flow, or after a failure).
Future<void> goHome(WidgetTester t) async {
  clearSnackBars(t);
  navigatorKey.currentState!.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const AppShell(initialTab: ShellTab.customers)), (_) => false);
  await waitFor(t, find.byType(UserDataPage), what: 'Customers');
  await settle(t, 800);
}

/// History tab (bottom nav), then Orders or Bills.
Future<void> openHistory(WidgetTester t, {required bool bills}) async {
  await tap(t, find.byKey(const Key('nav-history')));
  final seg = find.byKey(Key(bills ? 'history-bills' : 'history-orders'));
  if (seg.evaluate().isNotEmpty) await tap(t, seg);
  await settle(t, 1200);
  await shotOnce(t, bills ? 'history_bills' : 'history_orders');
  if (_shotOnce.add('date_sheet')) {
    await tap(t, find.byKey(const Key('history-date')));
    if (find.byKey(const Key('date-sheet')).evaluate().isNotEmpty) {
      await shot(t, 'date_sheet');
      navigatorKey.currentState!.pop(); // close without choosing
      await settle(t, 600);
    }
  }
}

/// Home's settings gear → Printer and bill logo.
Future<void> openPrinterSettings(WidgetTester t) async {
  await tap(t, find.byKey(const Key('nav-home')));
  await tap(t, find.byKey(const Key('home-settings')));
  await shotOnce(t, 'settings');
  await tap(t, find.byKey(const Key('settings-printer')));
}

/// Runs one flow; a failure is recorded with a screenshot and the next flow
/// starts from Home.
Future<void> flow(WidgetTester t, String name, Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    check(name, 'flow completed', false, '$e\n${st.toString().split('\n').take(6).join('\n')}');
    await shot(t, 'FAIL_$name');
    try {
      await goHome(t);
    } catch (_) {}
  }
}

// ------------------------------------------------------------------ login

Future<String?> startAndLogin(WidgetTester t) async {
  // Every run logs in fresh (the company's gst_type may have changed, and a
  // re-created TEST01 has not approved this device yet): drop the session
  // the previous run left, as an expired token would.
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('auth_token');
  app.main();
  const loginKey = Key('login-submit'), homeKey = Key('home-dashboard'), refusedKey = Key('device-approval');
  final login = find.byKey(loginKey);
  // The splash decides: sign-in screen, or Home when a session is kept.
  await waitFor(t, find.byWidgetPredicate((w) => w.key == loginKey || w.key == homeKey), what: 'first screen after the splash');
  await settle(t, 800);
  if (login.evaluate().isNotEmpty) {
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), user);
    await t.enterText(fields.at(1), password);
    await t.pump();
    await shot(t, 'login');
    // Close the keyboard first (as a rep would): it can cover the button.
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t, 300);
    await tap(t, login);
    await waitFor(t, find.byWidgetPredicate((w) => w.key == refusedKey || w.key == homeKey).hitTestable(), what: 'login result');
    await settle(t, 600);
    if (find.byKey(refusedKey).evaluate().isNotEmpty) {
      final id = t.widget<SelectableText>(find.descendant(of: find.byKey(refusedKey), matching: find.byKey(const Key('device-id')))).data!;
      await shot(t, 'device_not_approved');
      return id;
    }
  }
  await waitFor(t, find.byKey(homeKey), what: 'Home dashboard');
  await settle(t, 1500);
  await shot(t, 'home');
  await tap(t, find.byKey(const Key('nav-insights')));
  await shot(t, 'insights');
  await goHome(t);
  await shot(t, 'customers');
  return null;
}

// ------------------------------------------------------------------ home → cart

Future<Map<String, dynamic>> findCustomer(String namePattern) async {
  final r = await apiGet('/allcust', {'page': '1', 'limit': '20', 'name': namePattern});
  final users = (r['users'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  return users.firstWhere((u) => '${u['cust_name']}'.toUpperCase().startsWith(namePattern.toUpperCase()));
}

Future<void> openCustomer(WidgetTester t, Map<String, dynamic> cust, {required bool bill}) async {
  final search = find.descendant(of: find.byType(UserDataPage), matching: find.byType(TextField)).first;
  await t.enterText(search, '${cust['cust_name']}');
  await settle(t, 1500);
  // A Text, not the search field that holds the same text.
  final name = find.byWidgetPredicate((w) => w is Text && w.data == '${cust['cust_name']}');
  await waitFor(t, name, what: 'customer ${cust['cust_code']} in the list');
  // The card opens with New order / New bill (only the company's modules).
  await tap(t, name, ms: 600);
  final start = find.byKey(Key(bill ? 'cust-new-bill' : 'cust-new-order'));
  await waitFor(t, start, what: bill ? 'New bill on the customer card' : 'New order on the customer card');
  await shotOnce(t, 'customer_card_open');
  await tap(t, start, ms: 1200);
  await waitFor(t, find.byType(UserDetailsPage), what: 'cart page');
  if (find.byType(CartItemCard).evaluate().isEmpty && _shotOnce.add('empty_cart')) {
    final cartChip = find.byKey(const Key('chip-cart'));
    if (cartChip.evaluate().isNotEmpty) {
      await tap(t, cartChip);
      await shot(t, 'empty_cart');
    }
  }
  await settle(t, 800);
}

Future<void> showCatalogue(WidgetTester t) async {
  if (find.byType(ShopItemCard).evaluate().isEmpty) {
    await tap(t, find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField)), ms: 800);
  }
  await waitFor(t, find.byType(ShopItemCard), what: 'catalogue');
}

Future<void> searchItem(WidgetTester t, Map<String, dynamic> item) async {
  await showCatalogue(t);
  final field = find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField));
  if (_shotOnce.add('no_results')) {
    // Once per phase: the "no results" state (screenshot only).
    await t.enterText(field, 'zzzz no such item 0000');
    await settle(t, 1500);
    if (find.text('No items found').evaluate().isNotEmpty) await shot(t, 'no_results');
  }
  await t.enterText(field, '${item['item_name']}');
  await settle(t, 1500);
  await waitFor(t, shopCard('${item['item_code']}'), what: 'item ${item['item_code']}');
}

Future<void> addItem(WidgetTester t, Map<String, dynamic> item, {required String qty, String? disc}) async {
  await searchItem(t, item);
  await tap(t, find.descendant(of: shopCard('${item['item_code']}'), matching: find.byKey(const Key('add-item'))));
  await waitFor(t, dialogField('Quantity'), what: 'item dialog');
  await shotOnce(t, 'item_sheet');
  if (disc != null) await typeField(t, 'Discount', disc);
  await typeField(t, 'Quantity', qty);
  await tapAdd(t);
  await settle(t);
}

/// The item dialog's Add, then wait until the dialog has really closed.
Future<void> tapAdd(WidgetTester t) async {
  await tap(t, find.byKey(const Key('item-save')));
  await waitGone(t, dialogField('Quantity'));
  clearSnackBars(t);
  await settle(t, 200);
}

Future<void> setQtyInCart(WidgetTester t, String code, String qty) async {
  await tap(t, find.descendant(of: cartCard(code), matching: find.byKey(const Key('cart-edit'))));
  await waitFor(t, dialogField('Quantity'), what: 'item dialog (reopen)');
  await typeField(t, 'Quantity', qty);
  await tapAdd(t);
  await settle(t);
}

// ------------------------------------------------------------------ flows

late Map<String, dynamic> cashCust;
Map<String, dynamic>? taxItem; // 18 % item for flows 2–5
int? orderNo;

/// 1. Item list: scroll to the last item; every row has a name and prices;
/// wholesale shown read-only.
Future<void> flowItems(WidgetTester t) async {
  const f = '1-items';
  await openCustomer(t, cashCust, bill: false);
  await showCatalogue(t);
  await shot(t, 'catalogue_top');
  final first = await shopPage(1, limit: 1);
  final serverTotal = (first['total'] as num?)?.toInt();
  final seen = <String, Map<String, dynamic>>{};
  var dups = 0, badRows = 0, wholesaleRows = 0, wholesaleMissing = 0;
  // The list that holds the item cards (closest scrollable ancestor), not
  // the page or the search field.
  final scrollable = find.ancestor(of: find.byType(ShopItemCard).first, matching: find.byType(Scrollable)).first;
  final position = t.state<ScrollableState>(scrollable).position;
  final sw = Stopwatch()..start();
  // Timings for the slow-scroll question: time per 100 rows, how long each
  // page load shows the app's spinner, and frame build times by position.
  final per100 = <int>[];
  var last100At = 0;
  final pageMs = <List<int>>[]; // [rows seen when it started, ms]
  final frames = <List<int>>[]; // [rows seen, build µs]
  void onTimings(List<FrameTiming> ts) {
    for (final ft in ts) {
      frames.add([seen.length, ft.buildDuration.inMicroseconds]);
    }
  }
  SchedulerBinding.instance.addTimingsCallback(onTimings);
  final spinner = find.byType(PageLoadingIndicator);
  var lastSeen = <String>{};
  var endChecks = 0;
  try {
    // Stop when the list is at its end and the app starts no further page
    // (its listener requests one as soon as the end is near, and shows
    // PageLoadingIndicator). The cap only guards against a hang.
    while (sw.elapsed < const Duration(minutes: 20)) {
      final cards = t.widgetList<ShopItemCard>(find.byType(ShopItemCard)).toList();
      final now = <String>{};
      for (final c in cards) {
        final code = '${c.item['item_code']}';
        now.add(code);
        if (lastSeen.contains(code)) continue; // still on screen from the last step
        if (seen.containsKey(code)) {
          dups++;
          continue;
        }
        seen[code] = c.item;
        if (seen.length % 100 == 0) {
          per100.add(sw.elapsedMilliseconds - last100At);
          last100At = sw.elapsedMilliseconds;
        }
        final name = '${c.item['item_name'] ?? ''}'.trim();
        if (name.isEmpty || !c.rate.isFinite || c.rate < 0) badRows++;
        final w2 = d(c.item['item_price2']);
        if (w2 > 0) {
          wholesaleRows++;
          if (c.wholesale == null) wholesaleMissing++;
        }
        if (taxItem == null && d(c.item['item_tax']) == 18 && d(c.item['item_price1']) > 50 && d(c.item['item_price2']) <= 0) {
          taxItem = Map<String, dynamic>.from(c.item);
        }
      }
      lastSeen = now;
      if (spinner.evaluate().isNotEmpty) {
        final rowsAt = seen.length;
        final t0 = sw.elapsedMilliseconds;
        await waitGone(t, spinner, seconds: 60);
        pageMs.add([rowsAt, sw.elapsedMilliseconds - t0]);
        endChecks = 0;
        continue;
      }
      final pos = position;
      if (pos.pixels >= pos.maxScrollExtent - 1) {
        // At the end with no page loading: give the app's scroll listener
        // one more frame to start a page; if it doesn't, there are no more.
        if (++endChecks >= 2) break;
        await t.pump();
        continue;
      }
      endChecks = 0;
      pos.jumpTo((pos.pixels + pos.viewportDimension * 0.9).clamp(0, pos.maxScrollExtent));
      await t.pump();
    }
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(onTimings);
  }
  double avg(Iterable<int> xs) => xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;
  final n = seen.length;
  report['item_scroll'] = {
    'rows': n,
    'ms_per_100_rows': per100,
    'first_100_ms': per100.isEmpty ? null : per100.first,
    'last_100_ms': per100.isEmpty ? null : per100.last,
    'pages': pageMs.length,
    'page_ms_first_10': avg(pageMs.take(10).map((e) => e[1])),
    'page_ms_last_10': avg(pageMs.skip(pageMs.length > 10 ? pageMs.length - 10 : 0).map((e) => e[1])),
    'frame_build_us_first_300_rows': avg(frames.where((f) => f[0] < 300).map((f) => f[1])),
    'frame_build_us_last_300_rows': avg(frames.where((f) => f[0] > n - 300).map((f) => f[1])),
  };
  report['item_scroll_seconds'] = sw.elapsed.inMilliseconds / 1000;
  await shot(t, 'catalogue_end');
  check(f, 'scrolled to the end: rows seen = server total', seen.length == serverTotal, 'seen ${seen.length}, server $serverTotal');
  check(f, 'no duplicate rows while scrolling', dups == 0, 'duplicates $dups');
  check(f, 'every row has a name and a valid rate', badRows == 0, 'bad rows $badRows');
  check(f, 'wholesale rate shown (read-only) on every row that has one', wholesaleMissing == 0 && wholesaleRows > 0, '$wholesaleRows rows with wholesale, $wholesaleMissing missing');
  final w = find.byKey(const Key('wholesale-rate'));
  check(f, 'wholesale is a Text, not an input', w.evaluate().every((e) => e.widget is Text));
  check(f, 'found an 18 % item for the cart', taxItem != null, taxItem?['item_code']);
}

/// 2. Cart: 18 %/15 % item for CASH, qty 1→2→3→1; submit; server = screen.
Future<void> flowCart(WidgetTester t) async {
  const f = '2-cart';
  final item = taxItem!;
  final code = '${item['item_code']}';
  if (find.byType(UserDetailsPage).evaluate().isEmpty) await openCustomer(t, cashCust, bill: false);
  final rate = cartInitialRate(item, '${cashCust['cust_type'] ?? 'R'}');
  int expect(double q) => computeLine(qty: q, rate: rate, tax: 18, disc: 15).totalPaise;
  await addItem(t, item, qty: '1', disc: '15');
  await shot(t, 'cart_qty1');
  final t1 = checkoutTotal(t);
  check(f, 'qty 1 total = money.dart', t1 != null && toPaise(t1) == expect(1), 'screen $t1, expected ${paiseToFixed(expect(1))}');
  for (final q in [2, 3, 1]) {
    await setQtyInCart(t, code, '$q');
    final tq = checkoutTotal(t);
    check(f, 'qty $q total = money.dart', tq != null && toPaise(tq) == expect(q.toDouble()), 'screen $tq, expected ${paiseToFixed(expect(q.toDouble()))}');
  }
  await shot(t, 'cart_back_to_qty1');
  check(f, 'qty 1→2→3→1 returns to the original total', toPaise(checkoutTotal(t)!) == toPaise(t1!));
  final screenTotal = checkoutTotal(t)!;
  final before = await apiGet('/order-reports', {'page': '1', 'limit': '5'});
  final maxBefore = (before['data'] as List).map((o) => (o as Map)['ord_no'] as num).fold<num>(0, (a, b) => b > a ? b : a);
  // After saving the app goes straight to the PDF (as before the redesign)
  // and a short floating snackbar names the new order. A plain tap, then
  // poll: the helper's settle would pump through the 0.9 s snackbar.
  final place = find.text('Place order');
  await t.ensureVisible(place.first);
  await t.pump();
  await t.tap(place.first, warnIfMissed: false);
  final placedSnack = find.byWidgetPredicate((w) => w is Text && RegExp(r'^Order #\d+ placed$').hasMatch(w.data ?? ''));
  String? snackText;
  try {
    await waitFor(t, placedSnack, seconds: 30, what: '"Order #N placed" snackbar');
    snackText = t.widget<Text>(placedSnack.first).data;
    await shotOnce(t, 'order_placed_snackbar');
  } on TestFailure {
    snackText = null;
  }
  final snackNo = int.tryParse(RegExp(r'#(\d+)').firstMatch(snackText ?? '')?.group(1) ?? '');
  check(f, '"Order #N placed" snackbar names a new order', snackNo != null && snackNo > maxBefore, 'snackbar "$snackText", previous max $maxBefore');
  await settle(t, 1500);
  await waitFor(t, find.byType(PdfPreviewScreen), seconds: 60, what: 'order PDF screen');
  await settle(t, 2000);
  await shot(t, 'order_pdf');
  final after = await apiGet('/order-reports', {'page': '1', 'limit': '5'});
  orderNo = (after['data'] as List).map((o) => ((o as Map)['ord_no'] as num).toInt()).reduce((a, b) => b > a ? b : a);
  check(f, 'order saved with a new number', orderNo! > maxBefore, 'ord_no $orderNo');
  final o = await apiGet('/orders/$orderNo');
  final tot = (o['order'] as Map)['totals'] as Map;
  check(f, 'server trx_total = screen total', p(tot['trx_total']) == toPaise(screenTotal), 'server ${tot['trx_total']}, screen $screenTotal');
  final line = (o['items'] as List).first as Map;
  check(f, 'server line: qty 1, discount 15, tax 18, rate unchanged',
      d(line['qty']) == 1 && d(line['discount']) == 15 && d(line['tax']) == 18 && p(line['price']) == toPaise(rate), line);
  report['order_no'] = orderNo;
}

/// 3. Edit the order: save without change → unchanged; change qty → new totals.
Future<void> flowEdit(WidgetTester t) async {
  const f = '3-edit';
  final item = taxItem!;
  final code = '${item['item_code']}';
  final original = await apiGet('/orders/$orderNo');
  final origTotals = Map<String, dynamic>.from((original['order'] as Map)['totals'] as Map);
  final origLine = Map<String, dynamic>.from((original['items'] as List).first as Map);

  Future<void> openEdit() async {
    await goHome(t);
    await openHistory(t, bills: false);
    final tile = find.text('Order #$orderNo');
    await waitFor(t, tile, what: 'order $orderNo in history');
    await tap(t, tile, ms: 1500);
    await waitFor(t, find.byKey(const Key('order-edit')), what: 'order detail');
    await settle(t, 800);
    await shotOnce(t, 'order_detail');
    await tap(t, find.byKey(const Key('order-edit')), ms: 1200);
    await waitFor(t, cartCard(code), what: 'edit page line');
  }

  Future<void> save() async {
    await tap(t, find.byKey(const Key('checkout-action')));
    await waitFor(t, find.text('Save changes?'), what: 'save confirmation');
    await tap(t, find.widgetWithText(ElevatedButton, 'Save'));
    // Saved: the confirmation is gone and the edit page has closed.
    await waitGone(t, find.text('Save changes?'));
    await waitGone(t, cartCard(code), seconds: 30);
    await settle(t, 500);
  }

  await openEdit();
  await shot(t, 'edit_open');
  await save();
  final same = await apiGet('/orders/$orderNo');
  final sameTotals = (same['order'] as Map)['totals'] as Map;
  final sameLine = (same['items'] as List).first as Map;
  final keys = ['trx_total', 'trx_netamount'];
  check(f, 'save without change keeps every amount',
      keys.every((k) => p(sameTotals[k]) == p(origTotals[k])) &&
          ['qty', 'price', 'tax', 'discount', 'total'].every((k) => '${sameLine[k]}' == '${origLine[k]}'),
      'before $origTotals / after $sameTotals');

  await openEdit();
  await tap(t, find.descendant(of: cartCard(code), matching: find.byKey(const Key('cart-edit'))));
  await waitFor(t, dialogField('Quantity'));
  final discShown = d(fieldText(t, 'Discount'));
  check(f, 're-opened line keeps its discount (15)', discShown == 15, fieldText(t, 'Discount'));
  await shot(t, 'edit_reopened_line');
  await typeField(t, 'Quantity', '2');
  await tapAdd(t);
  final rate = d(origLine['price']);
  final expected = computeLine(qty: 2, rate: rate, tax: 18, disc: 15).totalPaise;
  final screen = checkoutTotal(t);
  check(f, 'qty 2 on the edit screen = money.dart', screen != null && toPaise(screen) == expected, 'screen $screen, expected ${paiseToFixed(expected)}');
  await save();
  await shot(t, 'edit_saved_qty2');
  final changed = await apiGet('/orders/$orderNo');
  final ct = (changed['order'] as Map)['totals'] as Map;
  check(f, 'server total after qty 2 = money.dart', p(ct['trx_total']) == expected, 'server ${ct['trx_total']}, expected ${paiseToFixed(expected)}');
}

// ---- printing (flow 6) ----

Future<Uint8List> makeLogo() async {
  final im = img.Image(width: 360, height: 120);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  img.drawRect(im, x1: 4, y1: 4, x2: 355, y2: 115, color: img.ColorRgb8(0, 0, 0), thickness: 6);
  img.fillCircle(im, x: 60, y: 60, radius: 36, color: img.ColorRgb8(0, 0, 0));
  img.drawString(im, 'EZBIZ E2E', font: img.arial48, x: 110, y: 36, color: img.ColorRgb8(0, 0, 0));
  return Uint8List.fromList(img.encodePng(im));
}

void printed(String label, int paper, String mode, {String? billNo, String? gst}) {
  (report['print_jobs'] as List).add({'label': label, 'paper_mm': paper, 'mode': mode, if (billNo != null) 'bill_no': billNo, if (gst != null) 'gst_type': gst});
}

Future<void> selectSegment(WidgetTester t, String key, String label) async {
  await tap(t, find.descendant(of: find.byKey(Key(key)), matching: find.text(label)));
}

Future<void> waitSent(WidgetTester t, String what) async {
  final ok = find.textContaining('Sent to the printer');
  final failed = find.textContaining('fail');
  await waitFor(t, find.byWidgetPredicate((w) => w is Text && ((w.data ?? '').contains('Sent to the printer') || (w.data ?? '').toLowerCase().contains('fail') || (w.data ?? '').contains("Couldn't"))), seconds: 90, what: what);
  final good = ok.evaluate().isNotEmpty && failed.evaluate().isEmpty;
  check('6-print', '$what sent', good, good ? null : t.widgetList<Text>(find.descendant(of: find.byType(SnackBar), matching: find.byType(Text))).map((e) => e.data).join(' | '));
  clearSnackBars(t);
  await settle(t, 300);
}

Future<void> flowPrinterSetup(WidgetTester t) async {
  const f = '6-print';
  // The logo through the app's own settings code (no gallery picker).
  await DeviceBillSettings().saveLogo(await makeLogo());
  await goHome(t);
  await openPrinterSettings(t);
  await waitFor(t, find.byKey(const Key('logo-preview')), what: 'logo preview on Settings');
  await selectSegment(t, 'connection', 'Wi-Fi / LAN');
  await reveal(t, find.byKey(const Key('printer-host')));
  await t.enterText(find.byKey(const Key('printer-host')), '127.0.0.1');
  await t.enterText(find.byKey(const Key('printer-port')), '9100');
  await tap(t, find.byKey(const Key('save-network')));
  clearSnackBars(t);
  final saved = await PrinterSettings.load();
  check(f, 'network printer saved', saved.isConfigured && saved.connection == PrinterConnection.network && saved.host == '127.0.0.1' && saved.port == 9100);
  await shot(t, 'settings_printer');
  for (final paper in [58, 80]) {
    await selectSegment(t, 'paper-width', '$paper mm');
    await selectSegment(t, 'print-mode', 'Text (fast)');
    await tap(t, find.byKey(const Key('test-ruler')), ms: 200);
    await waitSent(t, 'width ruler $paper mm');
    printed('ruler', paper, 'text');
    await tap(t, find.byKey(const Key('test-logo')), ms: 200);
    await waitSent(t, 'logo $paper mm');
    printed('logo', paper, 'text');
    for (final mode in ['text', 'image']) {
      await selectSegment(t, 'print-mode', mode == 'text' ? 'Text (fast)' : 'Image');
      await tap(t, find.byKey(const Key('test-bill-N')), ms: 200);
      await waitSent(t, 'sample bill N $paper mm $mode');
      printed('sample-N', paper, mode, gst: 'N');
    }
  }
  await shot(t, 'settings_after_test_prints');
  // Real bills print at 80 mm, text mode (text checks possible).
  await selectSegment(t, 'paper-width', '80 mm');
  await selectSegment(t, 'print-mode', 'Text (fast)');
}

// ---- bills (flows 4 and 5) ----

Future<Map<String, dynamic>> makeBill(WidgetTester t, String gst, {required String mode, String? received}) async {
  final f = gst == 'N' ? '4-bill-N' : '5-bill-$gst';
  final item = taxItem!;
  await goHome(t);
  final balBefore = await findCustomer('${cashCust['cust_name']}');
  await openCustomer(t, cashCust, bill: true);
  check(f, 'bill cart title says New Bill', find.textContaining('NEW BILL').evaluate().isNotEmpty);
  await addItem(t, item, qty: '2');
  final rate = cartInitialRate(item, '${cashCust['cust_type'] ?? 'R'}');
  final expected = computeLine(qty: 2, rate: rate, tax: d(item['item_tax'])).totalPaise;
  final screenTotal = checkoutTotal(t);
  check(f, '$mode: cart total = money.dart', screenTotal != null && toPaise(screenTotal) == expected, 'screen $screenTotal, expected ${paiseToFixed(expected)}');
  await tap(t, find.text('Continue to payment').last);
  final warn = find.text(kBillConfirmText);
  check(f, '"can\'t edit" warning shown before saving', warn.evaluate().isNotEmpty);
  await shot(t, 'bill_${gst}_${mode}_warning');
  // The warning sits next to the swipe on the payment sheet (no dialog).
  await waitFor(t, find.byKey(const Key('pay-confirm')), what: 'payment sheet');
  check(f, 'the cannot-edit warning is shown next to the swipe', find.descendant(of: find.byType(PaymentSheet), matching: find.text(kBillConfirmText)).evaluate().isNotEmpty);
  if (mode != 'Cash') await tap(t, find.text(mode));
  if (received != null) {
    await t.enterText(find.byKey(const Key('amount-received')), received);
    await t.pump();
  }
  String keyText(String k) => t.widget<Text>(find.byKey(Key(k))).data ?? '';
  final shownNew = keyText('pay-new');
  await shot(t, 'bill_${gst}_${mode}_payment');
  // Swipe to save bill: drag the thumb to the end of the track.
  await t.drag(find.byKey(const Key('pay-confirm')), const Offset(1200, 0));
  await settle(t, 1500);
  await waitFor(t, find.byType(BillViewPage), seconds: 60, what: 'bill view');
  await settle(t, 1500);
  await shot(t, 'bill_${gst}_${mode}_saved');
  final view = t.widget<BillViewPage>(find.byType(BillViewPage));
  final bill = view.bill;
  final billNo = '${bill['bill_no']}';
  check(f, '$mode: bill number format', RegExp(r'^TEST-\d{3}/\d\d-\d\d$').hasMatch(billNo), billNo);
  final title = switch (gst) { 'R' => 'TAX INVOICE', 'C' => 'BILL OF SUPPLY', _ => 'BILL' };
  check(f, '$mode: heading $title on screen', find.text(title).evaluate().isNotEmpty);
  check(f, '$mode: server bill total = screen cart total', p(bill['trx_total']) == expected, 'bill ${bill['trx_total']}, expected ${paiseToFixed(expected)}');
  // Balance: old + bill − received (paise), the server agrees with the sheet.
  final rec = received != null ? toPaise(d(received)) : (mode == 'Credit' ? 0 : expected);
  final oldBal = p(balBefore['display_balance'] ?? balBefore['old_bal']);
  final after = await findCustomer('${cashCust['cust_name']}');
  final newBal = p(after['display_balance']);
  check(f, '$mode: display_balance moved by bill − received', newBal == oldBal + expected - rec, 'old ${paiseToFixed(oldBal)} new ${paiseToFixed(newBal)} bill ${paiseToFixed(expected)} rec ${paiseToFixed(rec)}');
  check(f, '$mode: payment sheet new balance = server', shownNew.replaceAll(RegExp(r'[^0-9.\-]'), '') == paiseToFixed(newBal), 'sheet $shownNew');
  if (gst == 'R') {
    final kind = '${(bill['tax_summary'] is Map ? bill['tax_summary'] as Map : const {})['kind']}';
    check(f, '$mode: R bill: server tax kind CGST_SGST (same-state CASH customer)', kind == 'CGST_SGST', kind);
    check(f, '$mode: R bill shows CGST/SGST on screen', find.textContaining('CGST').evaluate().isNotEmpty && find.textContaining('SGST').evaluate().isNotEmpty);
  }
  if (gst == 'C') {
    check(f, '$mode: C bill shows the composition line', find.textContaining('omposition').evaluate().isNotEmpty);
    check(f, '$mode: C bill shows no CGST/SGST/IGST', find.textContaining('CGST').evaluate().isEmpty && find.textContaining('IGST').evaluate().isEmpty);
  }
  return {'bill': bill, 'items': view.items, 'bill_no': billNo};
}

Future<void> savePdf(Map<String, dynamic> b, String name) async {
  final logo = await DeviceBillSettings().logo();
  final pdf = await renderBillPdf(buildBillDocument(b['bill'] as Map<String, dynamic>, b['items'] as List, logo: logo));
  final dir = await getExternalStorageDirectory();
  final f = File('${dir!.path}/e2e/$name.pdf');
  await f.create(recursive: true);
  await f.writeAsBytes(pdf);
  (report['pdfs'] as List).add('$name.pdf');
}

Future<void> printOpenBill(WidgetTester t, String gst, String billNo, String f) async {
  await tap(t, find.byKey(const Key('bill-print')));
  await waitFor(t, find.byKey(const Key('copies-print')), what: 'copies dialog');
  await t.tap(find.byKey(const Key('copies-print')), warnIfMissed: false);
  for (var i = 0; i < 10 && find.byKey(const Key('printing-overlay')).evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  if (find.byKey(const Key('printing-overlay')).evaluate().isNotEmpty) await shotOnce(t, 'printing');
  await settle(t, 300);
  await waitFor(t, find.byWidgetPredicate((w) => w is Text && ((w.data ?? '').startsWith('Printed') || (w.data ?? '').contains('saved; you can print'))), seconds: 90, what: 'print result');
  final ok = find.textContaining('Printed').evaluate().isNotEmpty;
  check(f, 'bill $billNo printed', ok);
  printed('bill', 80, 'text', billNo: billNo, gst: gst);
  clearSnackBars(t);
  await settle(t, 300);
}

Future<void> flowBills(WidgetTester t, String gst) async {
  final f = gst == 'N' ? '4-bill-N' : '5-bill-$gst';
  final cash = await makeBill(t, gst, mode: 'Cash');
  await savePdf(cash, 'bill_${gst}_cash');
  await printOpenBill(t, gst, cash['bill_no'] as String, f);
  final credit = await makeBill(t, gst, mode: 'Credit', received: '50');
  check(f, 'bill numbers consecutive', _seq(credit['bill_no'] as String) == _seq(cash['bill_no'] as String) + 1, '${cash['bill_no']} → ${credit['bill_no']}');
  await savePdf(credit, 'bill_${gst}_credit');
  ((report['bills'] ??= <String>[]) as List<String>).addAll(<String>['${cash['bill_no']}', '${credit['bill_no']}']);

  // History → open → reprint.
  await goHome(t);
  await openHistory(t, bills: true);
  final tile = find.text('${cash['bill_no']}');
  await waitFor(t, tile, what: 'bill ${cash['bill_no']} in history');
  await shot(t, 'bill_${gst}_history');
  final status = find.text('Saved');
  check(f, 'history shows status Saved', status.evaluate().isNotEmpty);
  await tap(t, tile, ms: 1500);
  await waitFor(t, find.byType(BillViewPage), what: 'bill from history');
  await settle(t, 1200);
  final v = t.widget<BillViewPage>(find.byType(BillViewPage));
  check(f, 'history bill = saved bill (number and total)', '${v.bill['bill_no']}' == cash['bill_no'] && p(v.bill['trx_total']) == p((cash['bill'] as Map)['trx_total']));
  await shot(t, 'bill_${gst}_reopened');
  await printOpenBill(t, gst, cash['bill_no'] as String, f);
}

/// Merges the report into reportData (takeScreenshot keeps its images there).
void publishReport() => binding.reportData = {...?binding.reportData, ...report};

int _seq(String billNo) => int.parse(RegExp(r'(\d{3})/').firstMatch(billNo)!.group(1)!);

// ------------------------------------------------------------------ main

void main() {
  binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('ezbiz on-device E2E', (t) async {
    if (password.isEmpty) fail('E2E_PASSWORD dart-define is missing');
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    final refusedId = await startAndLogin(t);
    if (refusedId != null) {
      report['phase'] = phase = 'probe';
      report['device_id'] = refusedId;
      report['approved'] = false;
      publishReport();
      return;
    }
    report['approved'] = true;
    final gst = (await CompanyInfo.load()).gstType;
    report['phase'] = phase = switch (gst) { 'R' => 'R', 'C' => 'C', 'N' => 'main', _ => 'unknown-$gst' };
    try {
      final f = File('${(await getExternalStorageDirectory())!.path}/e2e-flows.txt');
      if (await f.exists()) flows = (await f.readAsString()).trim();
    } catch (_) {}
    report['flows'] = flows;
    if (phase.startsWith('unknown')) fail('company gst_type is $gst');
    await shot(t, 'home');
    cashCust = await findCustomer('CASH');
    try {
      Future<void> pickTaxItem() async {
        // The 18 % item without scrolling the whole list.
        final r = await shopPage(1, limit: 200);
        final items = (r['data'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e));
        taxItem = items.firstWhere((i) => d(i['item_tax']) == 18 && d(i['item_price1']) > 50 && d(i['item_price2']) <= 0,
            orElse: () => throw TestFailure('no 18 % item on the first page'));
      }
      if (phase == 'main') {
        if (want('1')) await flow(t, '1-items', () => flowItems(t));
        if (taxItem == null) await pickTaxItem();
        if (want('2')) await flow(t, '2-cart', () => flowCart(t));
        if (want('3') && orderNo != null) await flow(t, '3-edit', () => flowEdit(t));
        if (want('6')) await flow(t, '6-print', () => flowPrinterSetup(t));
        if (want('4')) await flow(t, '4-bill-N', () => flowBills(t, 'N'));
      } else {
        await pickTaxItem();
        await flow(t, '5-bill-$phase', () => flowBills(t, phase));
      }
    } finally {
      await shot(t, 'end');
      publishReport();
    }
    final failed = checks.where((c) => c['ok'] != true).toList();
    expect(failed, isEmpty, reason: failed.map((c) => '[${c['flow']}] ${c['name']}: ${c['detail'] ?? ''}').join('\n'));
  }, timeout: const Timeout(Duration(minutes: 25)));
}
