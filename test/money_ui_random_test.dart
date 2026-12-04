// Money correctness through the REAL item dialogs (critical audit 3a).
//
// Reference: the cart's create formula, money.dart computeLine. After any
// sequence of UI edits a cart line must equal a fresh add of the same item
// with the final qty/rate/discount/free, the unit rate must never move unless
// the rep edits Rate (or Net Rate), and the request body must carry exactly
// those values.
//
// Screens: userdetail.dart (order cart), edit_order_page.dart (edit order).
// stock.dart has no add button, so its item dialog cannot be opened (3a-5).
//
// The rep report (qty 1→2→3→1 moves the rate) is finding 3a-1: it reproduces
// on origin/main (the production build) and NOT on this branch; the "repro"
// tests below are its regression guards and pass here.
//
// Seed is fixed and printed; override with
//   flutter test test/money_ui_random_test.dart --dart-define=MONEY_UI_SEED=123
//
// Findings: backend/docs/critical_audit_3a.md. Tests that expose a finding
// are marked "FINDING 3a-N" and are expected to FAIL until it is fixed.
import 'dart:convert';
import 'dart:math';

import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/DetailWidgets/cart_item_card.dart';
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:ezbiz/pages/edit_order_page.dart';
import 'package:ezbiz/pages/stock.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/money_ui_driver.dart';
import 'support/prod_data.dart';

const seed = int.fromEnvironment('MONEY_UI_SEED', defaultValue: 20261201);
const itemsPerSession = 6;

/// Harness self-check: --dart-define=MONEY_UI_SELFCHECK=true makes the model
/// "forget" qty edits, so the random tests must report subtotal/input/payload
/// violations (proves the checks can see a wrong line).
const selfCheck = bool.fromEnvironment('MONEY_UI_SELFCHECK');

// --------------------------------------------------------------- harness

class Harness {
  List<Map<String, dynamic>> catalogue = [];
  final posts = <Map<String, dynamic>>[];
  final puts = <Map<String, dynamic>>[];
  late final api = mockApi((r) async {
    final p = r.url.path;
    if (p.endsWith('/shopdetails')) {
      return shopDetailsPage(catalogue, r.body.isEmpty ? {} : jsonDecode(r.body) as Map);
    }
    if (r.method == 'POST' && p.endsWith('/orders')) {
      posts.add(jsonDecode(r.body) as Map<String, dynamic>);
      return http.Response('{"message":"test: not saved"}', 400);
    }
    if (r.method == 'PUT' && p.contains('/orders/')) {
      puts.add(jsonDecode(r.body) as Map<String, dynamic>);
      return http.Response('{"message":"test: not saved"}', 400);
    }
    return http.Response('{"data":[]}', 200);
  });
}

void tallView(WidgetTester t) {
  // Tall enough that every dialog field and every catalogue/cart row is on
  // screen without scrolling (the dialog is 75% of the height).
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

Widget app(Widget home) => ScreenUtilInit(
      designSize: const Size(375, 812),
      child: MaterialApp(key: UniqueKey(), home: home),
    );

Future<void> pumpCart(WidgetTester t, Harness h, String custType) async {
  await t.pumpWidget(app(UserDetailsPage(
    userData: {'cust_code': 'C1', 'cust_name': 'CASH', 'cust_type': custType},
    compCode: '110111',
    custType: custType,
    api: h.api,
  )));
  await t.pumpAndSettle();
}

Map<String, dynamic> orderLine(int lineNo, ModelLine m, Map<String, dynamic> item) => {
      'line_no': lineNo,
      'item_code': m.code,
      'item_name': item['item_name'],
      'qty': m.qty == m.qty.roundToDouble() ? m.qty.toInt() : m.qty,
      'mrp': item['item_mrp'],
      'price': m.rate,
      'tax': m.tax,
      'discount': m.disc,
      'cess': 0,
      'total': m.money.total,
      'free': m.free.toInt(),
      'offer': '',
      'item_uom': 'Nos',
      'hsn_code': '',
    };

Future<void> pumpEdit(
  WidgetTester t,
  Harness h,
  String custType,
  List<Map<String, dynamic>> lines,
) async {
  await t.pumpWidget(app(EditOrderPage(
    ordNo: 7,
    orderData: wire({
      'order': {
        'ord_no': 7,
        'ord_date': '2026-12-01',
        'ord_time': '10:00:00',
        'status': 'PENDING',
        'customer': {'code': 'C1', 'name': 'CASH', 'type': custType},
        'totals': {'trx_total': 0, 'trx_netamount': 0},
      },
      'items': lines,
    }) as Map<String, dynamic>,
    api: h.api,
  )));
  await t.pumpAndSettle();
}

ModelLine freshModel(Map<String, dynamic> item, String custType) {
  final rate = cartInitialRate(item, custType);
  return ModelLine(
    code: item['item_code'].toString(),
    rate: rate,
    tax: num2(item['item_tax']),
    disc: num2(item['item_disc']),
    initialRate: rate,
  );
}

Future<void> submitCart(WidgetTester t, Harness h, Map<String, ModelLine> model, Violations v, String ctx) async {
  if (model.isEmpty) return;
  final before = h.posts.length;
  t.widget<CheckoutBar>(find.byType(CheckoutBar)).onPressed!();
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  await t.pumpAndSettle();
  clearSnackBars(t);
  await t.pump();
  if (h.posts.length != before + 1) {
    v.add('payload-lines', '$ctx: expected one POST /orders, got ${h.posts.length - before}');
    return;
  }
  final lines = (h.posts.last['order_details'] as List).cast<Map>();
  for (final l in lines) {
    if (l.containsKey('item_price2')) v.add('payload', '$ctx: ${l['item_code']} sent item_price2');
  }
  checkSent([
    for (final l in lines)
      SentLine(l['item_code'].toString(), num2(l['item_price1']), num2(l['qty']), num2(l['item_disc']),
          num2(l['item_tax']), num2(l['free']), num2(l['subtotal']))
  ], model, v, '$ctx POST');
}

Future<void> saveEdit(WidgetTester t, Harness h, Map<String, ModelLine> model, Violations v, String ctx) async {
  if (model.isEmpty) return;
  final before = h.puts.length;
  t.widget<CheckoutBar>(find.byType(CheckoutBar)).onPressed!();
  await t.pumpAndSettle();
  await t.tap(find.widgetWithText(ElevatedButton, 'Save'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  await t.pumpAndSettle();
  clearSnackBars(t);
  await t.pump();
  if (h.puts.length != before + 1) {
    v.add('payload-lines', '$ctx: expected one PUT /orders, got ${h.puts.length - before}');
    return;
  }
  final lines = (h.puts.last['items'] as List).cast<Map>();
  checkSent([
    for (final l in lines)
      SentLine(l['item_code'].toString(), num2(l['price']), num2(l['qty']), num2(l['discount']), num2(l['tax']),
          num2(l['free']), null)
  ], model, v, '$ctx PUT');
}

// --------------------------------------------------------------- random edits

String pickQty(Random r) {
  const common = ['1', '2', '3', '4', '5', '6', '10', '12', '24', '48'];
  const odd = ['1.5', '0.5', '2.25', '7', '100', '144'];
  return r.nextInt(6) == 0 ? odd[r.nextInt(odd.length)] : common[r.nextInt(common.length)];
}

String pickMoney(Random r, double around) {
  final v = max(1.0, around * (0.7 + r.nextDouble() * 0.6));
  switch (r.nextInt(3)) {
    case 0:
      return v.round().toString();
    case 1:
      return v.toStringAsFixed(2);
    default:
      return v.toStringAsFixed(1);
  }
}

String pickDisc(Random r) {
  switch (r.nextInt(5)) {
    case 0:
      return '0';
    case 1:
      return (r.nextInt(100) / 2).toString(); // 0..49.5
    default:
      return r.nextInt(51).toString();
  }
}

/// 0-4 random field edits in the open dialog; returns the line the rep now
/// intends (what the cart must hold after Add).
Future<ModelLine> randomEdits(WidgetTester t, ModelLine p, Random r, List<String> log) async {
  final n = [0, 1, 1, 1, 2, 2, 3, 4][r.nextInt(8)];
  for (var i = 0; i < n; i++) {
    final k = r.nextInt(100);
    final cbc = r.nextInt(4) == 0;
    if (k < 40) {
      final s = pickQty(r);
      await typeInto(t, 'Quantity', s, charByChar: cbc);
      if (!selfCheck) p.qty = double.parse(s);
      log.add('qty=$s');
    } else if (k < 52) {
      final s = pickMoney(r, p.rate);
      await typeInto(t, 'Rate', s, charByChar: cbc);
      p
        ..rate = double.parse(s)
        ..rateEdited = true;
      log.add('rate=$s');
    } else if (k < 64) {
      final s = pickMoney(r, p.rate * (1 + p.tax / 100));
      await typeInto(t, 'Net Rate', s, charByChar: cbc);
      p
        ..rate = r2(double.parse(s) / (1 + p.tax / 100))
        ..rateEdited = true;
      log.add('net=$s');
    } else if (k < 80) {
      final s = pickDisc(r);
      await typeInto(t, 'Discount', s, charByChar: cbc);
      p.disc = double.parse(s);
      log.add('disc=$s');
    } else if (k < 96) {
      final s = r.nextInt(6).toString();
      await typeInto(t, 'Free', s);
      p.free = double.parse(s);
      log.add('free=$s');
    } else {
      final s = taxes[r.nextInt(taxes.length)].toString();
      await typeInto(t, 'Tax', s);
      p.tax = double.parse(s);
      log.add('tax=$s');
    }
  }
  return p;
}

List<Map<String, dynamic>> sessionItems(Random r, int first, String custType) => [
      for (var i = first; i < first + itemsPerSession; i++)
        () {
          final it = prodItem(i, rng: Random(seed * 7919 + i));
          it['item_disc'] = switch (r.nextInt(5)) {
            0 => 0,
            1 => r.nextInt(100) / 2,
            _ => r.nextInt(51),
          };
          if (custType == 'W' && it['item_price2'] == 0 && r.nextInt(3) == 0) {
            final p1 = it['item_price1'] as num;
            it['item_price2'] = (p1 * 0.9).round();
          }
          return wire(it) as Map<String, dynamic>;
        }(),
    ];

/// One screen session: random add / re-open / edit / cancel / remove /
/// submit actions, checking cart lines and total after every action.
Future<int> runSession(
  WidgetTester t,
  Harness h, {
  required bool edit,
  required String custType,
  required List<Map<String, dynamic>> items,
  required Random r,
  required Violations v,
  required String tag,
  required int actions,
}) async {
  h.catalogue = items;
  final model = <String, ModelLine>{};
  final byCode = {for (final i in items) i['item_code'].toString(): i};
  if (edit) {
    // An existing order, created by the cart at today's prices.
    final lines = <Map<String, dynamic>>[];
    for (final item in items.take(1 + r.nextInt(3))) {
      final m = freshModel(item, custType)
        ..qty = (1 + r.nextInt(5)).toDouble()
        ..free = r.nextInt(3) == 0 ? 1 : 0;
      model[m.code] = m;
      lines.add(orderLine(lines.length + 1, m, item));
    }
    await pumpEdit(t, h, custType, lines);
    // Server order lines come back through JSON: take the model from them.
    checkCart(t, model, v, '$tag#load');
  } else {
    await pumpCart(t, h, custType);
  }

  var dialogs = 0;
  for (var a = 0; a < actions; a++) {
    final ctx = '$tag#$a';
    final log = <String>[];
    final notInCart = items.where((i) => !model.containsKey(i['item_code'].toString())).toList();
    final k = r.nextInt(100);
    if (model.isEmpty || (notInCart.isNotEmpty && k < 30)) {
      final item = notInCart[r.nextInt(notInCart.length)];
      final code = item['item_code'].toString();
      edit ? await showEditCatalogue(t) : await showCartCatalogue(t);
      await openFromCatalogue(t, code);
      dialogs++;
      final init = freshModel(item, custType);
      checkDialogOpened(t, init, v, '$ctx add $code', reopen: false);
      final p = await randomEdits(t, init.copy(), r, log);
      if (r.nextInt(10) == 0) {
        await tapDialogCancel(t);
        await showCart(t);
        log.add('cancel');
      } else {
        checkDialogBeforeAdd(t, p, v, '$ctx add $code [${log.join(' ')}]');
        await tapDialogAdd(t);
        model[code] = p;
      }
    } else if (k < 82) {
      final code = model.keys.elementAt(r.nextInt(model.length));
      await showCart(t);
      await reopenFromCart(t, code);
      dialogs++;
      checkDialogOpened(t, model[code]!, v, '$ctx reopen $code', reopen: true);
      final p = await randomEdits(t, model[code]!.copy(), r, log);
      if (r.nextInt(10) == 0) {
        await tapDialogCancel(t);
        log.add('cancel');
      } else {
        checkDialogBeforeAdd(t, p, v, '$ctx reopen $code [${log.join(' ')}]');
        await tapDialogAdd(t);
        model[code] = p;
      }
    } else if (k < 92) {
      final code = model.keys.elementAt(r.nextInt(model.length));
      await showCart(t);
      await removeFromCart(t, code);
      model.remove(code);
    } else {
      await showCart(t);
      edit ? await saveEdit(t, h, model, v, ctx) : await submitCart(t, h, model, v, ctx);
    }
    await showCart(t);
    checkCart(t, model, v, '$ctx [${log.join(' ')}]');
  }
  await showCart(t);
  edit ? await saveEdit(t, h, model, v, '$tag#end') : await submitCart(t, h, model, v, '$tag#end');
  assert(byCode.isNotEmpty);
  return dialogs;
}

// --------------------------------------------------------------- the item

/// The item from the rep report, with a given price list value.
Map<String, dynamic> tubeItem(num price1, {num price2 = 0, String code = 'TUBE'}) => wire({
      'comp_code': '110111',
      'item_code': code,
      'item_name': '1 1/2 MTR TUBE WATER TECH',
      'item_mrp': price1 + 10,
      'item_price1': price1,
      'item_price2': price2,
      'item_price3': 0,
      'item_price4': 0,
      'item_price5': 0,
      'item_tax': 18,
      'item_disc': 15,
      'item_cess': 0,
      'item_qty': 40,
      'item_uom': 'Nos',
      'hsn_code': '',
    }) as Map<String, dynamic>;

const tubePrices = <num>[145, 45, 99.5, 1234.56, 18, 7.2];

void main() {
  // ignore: avoid_print
  print('money_ui_random_test seed=$seed (rerun: --dart-define=MONEY_UI_SEED=$seed)');

  setUp(() {
    SharedPreferences.setMockInitialValues({'comp_code': '110111', 'user_id': 'U1'});
  });

  // ------------------------------------------------ the rep report: 1→2→3→1
  // Regression guards for FINDING 3a-1 (origin/main re-open removes tax
  // again: 122.88 → 104.14 → 88.25 → 74.79). Pass on this branch.

  for (final type in ['R', 'W']) {
    testWidgets('repro cart (userdetail) [$type]: tax 18, disc 15, qty 1→2→3→1 via re-open keeps rate', (t) async {
      tallView(t);
      final v = Violations();
      final trace = <String>[];
      for (final p1 in tubePrices) {
        final h = Harness();
        final item = tubeItem(p1, price2: type == 'W' ? (p1 * 0.9).round() : 0);
        h.catalogue = [item];
        await pumpCart(t, h, type);
        final m = freshModel(item, type);
        final model = {'TUBE': m};
        await openFromCatalogue(t, 'TUBE');
        checkDialogOpened(t, m, v, '$p1 add', reopen: false);
        trace.add('$type p1=$p1 add: Rate=${fieldText(t, 'Rate')} Net=${fieldText(t, 'Net Rate')}');
        await tapDialogAdd(t);
        checkCart(t, model, v, '$p1 qty1');
        for (final q in [2, 3, 1]) {
          await reopenFromCart(t, 'TUBE');
          checkDialogOpened(t, m, v, '$p1 reopen→$q', reopen: true);
          await typeInto(t, 'Quantity', '$q');
          m.qty = q.toDouble();
          checkDialogBeforeAdd(t, m, v, '$p1 qty$q');
          trace.add('$type p1=$p1 qty=$q: Rate=${fieldText(t, 'Rate')} Net=${fieldText(t, 'Net Rate')} '
              'Subtotal=${fieldText(t, 'Subtotal')} fresh=${m.money.total.toStringAsFixed(2)}');
          await tapDialogAdd(t);
          checkCart(t, model, v, '$p1 qty$q');
        }
        // Same sequence typed inside one dialog.
        await reopenFromCart(t, 'TUBE');
        for (final q in ['1', '2', '3', '1']) {
          await typeInto(t, 'Quantity', q, charByChar: true);
        }
        checkDialogBeforeAdd(t, m, v, '$p1 in-dialog 1→2→3→1');
        await tapDialogAdd(t);
        checkCart(t, model, v, '$p1 in-dialog');
        await submitCart(t, h, model, v, '$p1');
      }
      // ignore: avoid_print
      print(trace.join('\n'));
      expect(v.isEmpty, isTrue, reason: v.summary());
    });
  }

  // Regression guards for FINDING 3a-2 (origin/main prices a catalogue item
  // added while editing at the tax-inclusive price). Pass on this branch.
  for (final type in ['R', 'W']) {
    testWidgets('repro edit order [$type]: tax 18, disc 15, qty 1→2→3→1 on saved and newly added lines', (t) async {
      tallView(t);
      final v = Violations();
      for (final p1 in tubePrices) {
        final h = Harness();
        final p2 = type == 'W' ? (p1 * 0.9).round() : 0;
        final saved = tubeItem(p1, price2: p2);
        final added = tubeItem(p1, price2: p2, code: 'TUBE2');
        h.catalogue = [saved, added];
        final ms = freshModel(saved, type);
        final model = {'TUBE': ms};
        await pumpEdit(t, h, type, [orderLine(1, ms, saved)]);
        checkCart(t, model, v, '$p1 load');
        // Saved order line.
        for (final q in [2, 3, 1]) {
          await reopenFromCart(t, 'TUBE');
          checkDialogOpened(t, ms, v, '$p1 saved reopen→$q', reopen: true);
          await typeInto(t, 'Quantity', '$q');
          ms.qty = q.toDouble();
          checkDialogBeforeAdd(t, ms, v, '$p1 saved qty$q');
          await tapDialogAdd(t);
          checkCart(t, model, v, '$p1 saved qty$q');
        }
        // Newly added from the catalogue while editing.
        await showEditCatalogue(t);
        await openFromCatalogue(t, 'TUBE2');
        final ma = freshModel(added, type);
        checkDialogOpened(t, ma, v, '$p1 add', reopen: false);
        await tapDialogAdd(t);
        model['TUBE2'] = ma;
        checkCart(t, model, v, '$p1 added qty1');
        for (final q in [2, 3, 1]) {
          await reopenFromCart(t, 'TUBE2');
          checkDialogOpened(t, ma, v, '$p1 added reopen→$q', reopen: true);
          await typeInto(t, 'Quantity', '$q');
          ma.qty = q.toDouble();
          checkDialogBeforeAdd(t, ma, v, '$p1 added qty$q');
          await tapDialogAdd(t);
          checkCart(t, model, v, '$p1 added qty$q');
        }
        await saveEdit(t, h, model, v, '$p1');
      }
      expect(v.isEmpty, isTrue, reason: v.summary());
    });
  }

  // FINDING 3a-5 (documentation, passes): the stock screen's cart dialog
  // is dead code — the catalogue has no add button and nothing else opens it.
  testWidgets('stock: no add button, its item dialog cannot be opened', (t) async {
    tallView(t);
    final h = Harness()..catalogue = [tubeItem(145)];
    await t.pumpWidget(app(StockPage(compCode: '110111', custType: 'R', api: h.api)));
    await t.pumpAndSettle();
    expect(find.byType(ShopItemCard), findsOneWidget);
    expect(find.descendant(of: find.byType(ShopItemCard), matching: find.byKey(const Key('add-item'))), findsNothing);
    // build() never shows _subtotalBar/_buildCartView: no way into a cart.
    expect(find.text('View Cart'), findsNothing);
    expect(find.byType(CartItemCard), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
  });

  // ------------------------------------------------ display findings

  // FINDING 3a-4 (expected to FAIL): typing Quantity re-derives the Net Rate field from the
  // 2-dp tax-exclusive rate, so the price the rep sees moves (45.00 → 45.01).
  for (final edit in [false, true]) {
    testWidgets('${edit ? 'edit order' : 'cart'}: typing Quantity does not change the Net Rate shown', (t) async {
      tallView(t);
      final h = Harness()..catalogue = [tubeItem(45)];
      if (edit) {
        await pumpEdit(t, h, 'R', []);
        await showEditCatalogue(t);
      } else {
        await pumpCart(t, h, 'R');
      }
      // The price the catalogue card shows for this item.
      final card = catalogueNetRate(h.catalogue.single, 'R').toStringAsFixed(2);
      await openFromCatalogue(t, 'TUBE');
      final shown = fieldText(t, 'Net Rate');
      await typeInto(t, 'Quantity', '2');
      final afterQty = fieldText(t, 'Net Rate');
      await tapDialogAdd(t);
      await reopenFromCart(t, 'TUBE');
      final reopened = fieldText(t, 'Net Rate');
      expect([shown, afterQty, reopened], [card, card, card],
          reason: 'catalogue card 45.00 (tax 18, Rate 38.14): dialog opened with Net Rate $shown, '
              'after typing qty $afterQty, on re-open $reopened');
    });
  }

  // FINDING 3a-3 (expected to FAIL): after a Net Rate edit the dialog's Subtotal is computed
  // from the unrounded rate, but the cart bills the 2-dp rate.
  for (final edit in [false, true]) {
    testWidgets('${edit ? 'edit order' : 'cart'}: Subtotal shown after a Net Rate edit is what the cart bills', (t) async {
      tallView(t);
      final item = wire({...tubeItem(100), 'item_tax': 28, 'item_disc': 0}) as Map<String, dynamic>;
      final h = Harness()..catalogue = [item];
      if (edit) {
        await pumpEdit(t, h, 'R', []);
        await showEditCatalogue(t);
      } else {
        await pumpCart(t, h, 'R');
      }
      await openFromCatalogue(t, 'TUBE');
      await typeInto(t, 'Quantity', '10');
      await typeInto(t, 'Net Rate', '100');
      final shown = fieldText(t, 'Subtotal');
      await tapDialogAdd(t);
      final billed = num2(screenLines(t).single['subtotal']).toStringAsFixed(2);
      expect(shown, billed, reason: 'Net Rate 100, tax 28, qty 10: dialog Subtotal $shown, cart line $billed');
    });
  }

  // FINDING 3a-6 (expected to FAIL): re-editing a saved order line drops
  // its cess; the PUT then sends cess 0 for that line.
  testWidgets('edit order: re-editing a saved line keeps its cess in the PUT body', (t) async {
    tallView(t);
    final item = tubeItem(145);
    final h = Harness()..catalogue = [item];
    final m = freshModel(item, 'R');
    await pumpEdit(t, h, 'R', [
      {...orderLine(1, m, item), 'cess': 2},
    ]);
    await reopenFromCart(t, 'TUBE');
    await typeInto(t, 'Quantity', '2');
    m.qty = 2;
    await tapDialogAdd(t);
    final v = Violations();
    await saveEdit(t, h, {'TUBE': m}, v, 'cess');
    expect(v.isEmpty, isTrue, reason: v.summary());
    expect((h.puts.single['items'] as List).single['cess'], 2);
  });

  // Re-check finding: a catalogue item added while editing must send the
  // same cess as on a new order (none), not its catalogue cess.
  testWidgets('edit order: a catalogue item added while editing sends cess 0, like a new order', (t) async {
    tallView(t);
    final item = wire({...tubeItem(145), 'item_cess': 12}) as Map<String, dynamic>;
    final h = Harness()..catalogue = [item];
    final m = freshModel(item, 'R');
    await pumpEdit(t, h, 'R', []);
    await showEditCatalogue(t);
    await openFromCatalogue(t, 'TUBE');
    await tapDialogAdd(t);
    final v = Violations();
    await saveEdit(t, h, {'TUBE': m}, v, 'cess-new');
    expect(v.isEmpty, isTrue, reason: v.summary());
    expect((h.puts.single['items'] as List).single['cess'], 0);
  });

  // ------------------------------------------------ randomized, ≥300 items

  // FINDING 3a-3 (expected to FAIL until fixed): the only violations seen are
  // [dialog-subtotal] after a Net Rate edit; every cart line, CheckoutBar
  // total and request body equals a fresh add.
  // Each session gets 6 fresh production-shaped items; R, W and blank ("CASH"
  // customer with no type) customers rotate.
  const types = ['R', 'W', ''];
  for (final edit in [false, true]) {
    final sessions = edit ? 24 : 28;
    testWidgets(
      'random ${edit ? 'edit order' : 'cart'}: $sessions sessions × $itemsPerSession items, every line = fresh add',
      (t) async {
        tallView(t);
        final r = Random(seed + (edit ? 1 : 0));
        final v = Violations();
        var dialogs = 0;
        final base = edit ? 1000 : 0;
        for (var s = 0; s < sessions; s++) {
          final type = types[s % types.length];
          final h = Harness();
          dialogs += await runSession(
            t,
            h,
            edit: edit,
            custType: type,
            items: sessionItems(r, base + s * itemsPerSession, type),
            r: r,
            v: v,
            tag: '${edit ? 'E' : 'C'}$s/$type',
            actions: 12,
          );
        }
        // ignore: avoid_print
        print('random ${edit ? 'edit' : 'cart'} seed=$seed: ${sessions * itemsPerSession} items, '
            '$dialogs dialogs, ${v.count} violations\n${v.summary()}');
        expect(v.isEmpty, isTrue, reason: 'seed=$seed\n${v.summary()}');
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
