// Drives the real item dialogs of the order screens (userdetail.dart cart,
// edit_order_page.dart) the way a rep does: tap a field, type, tap Add.
// Used by test/money_ui_random_test.dart. Reads state only through widgets
// on screen (TextFormField controllers, CartItemCard.item, CheckoutBar.total)
// and through the HTTP body the screen sends.
import 'package:ezbiz/DetailWidgets/cart_item_card.dart';
import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/DetailWidgets/item_searchbar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double num2(Object? v, [double fb = 0]) {
  if (v == null) return fb;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fb;
}

/// 2-dp text parsed back, exactly as the dialog's rate field does.
double r2(double x) => double.parse(x.toStringAsFixed(2));

/// What the rep intends a line to be. The reference for every check is
/// money.dart computeLine on these inputs (= a fresh add with them).
class ModelLine {
  final String code;
  double rate;
  double tax;
  double disc;
  double qty;
  double free;
  final double initialRate;
  bool rateEdited;

  ModelLine({
    required this.code,
    required this.rate,
    required this.tax,
    required this.disc,
    this.qty = 1,
    this.free = 0,
    required this.initialRate,
    this.rateEdited = false,
  });

  ModelLine copy() => ModelLine(
        code: code,
        rate: rate,
        tax: tax,
        disc: disc,
        qty: qty,
        free: free,
        initialRate: initialRate,
        rateEdited: rateEdited,
      );

  MoneyLine get money =>
      computeLine(qty: qty, rate: rate, tax: tax, disc: disc, free: free);

  @override
  String toString() =>
      '$code{rate:$rate tax:$tax disc:$disc qty:$qty free:$free '
      'initialRate:$initialRate rateEdited:$rateEdited}';
}

/// Collects money violations by kind so one run reports every kind of bug.
class Violations {
  final Map<String, List<String>> byKind = {};
  void add(String kind, String msg) => (byKind[kind] ??= []).add(msg);
  bool get isEmpty => byKind.isEmpty;
  int get count => byKind.values.fold(0, (s, l) => s + l.length);
  String summary({int perKind = 4}) {
    final b = StringBuffer();
    byKind.forEach((k, l) {
      b.writeln('[$k] ${l.length} violation(s), first ${l.length < perKind ? l.length : perKind}:');
      for (final m in l.take(perKind)) {
        b.writeln('   - $m');
      }
    });
    return b.toString();
  }
}

// ---------------------------------------------------------------- finders

Finder dialogField(String label) => find.widgetWithText(TextFormField, label);

String fieldText(WidgetTester t, String label) =>
    t.widget<TextFormField>(dialogField(label)).controller!.text;

Finder shopCard(String code) => find.byWidgetPredicate(
    (w) => w is ShopItemCard && w.item['item_code'].toString() == code);

Finder cartCard(String code) => find.byWidgetPredicate(
    (w) => w is CartItemCard && w.item['item_code'].toString() == code);

/// Cart lines as the screen holds them (the map each CartItemCard renders).
List<Map<String, dynamic>> screenLines(WidgetTester t) => t
    .widgetList<CartItemCard>(find.byType(CartItemCard))
    .map((c) => c.item)
    .toList();

double? checkoutTotal(WidgetTester t) {
  final f = find.byType(CheckoutBar);
  if (f.evaluate().isEmpty) return null;
  return t.widget<CheckoutBar>(f).total;
}

bool get dialogOpen => dialogField('Quantity').evaluate().isNotEmpty;

// ---------------------------------------------------------------- actions

void clearSnackBars(WidgetTester t) {
  for (final s in t.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
    s.clearSnackBars();
  }
}

/// Tap the field (as a rep does: zero-like text is cleared on tap), then
/// type. [charByChar] fires onChanged once per keystroke like a keyboard.
Future<void> typeInto(
  WidgetTester t,
  String label,
  String text, {
  bool charByChar = false,
}) async {
  await t.tap(dialogField(label), warnIfMissed: false);
  await t.pump();
  if (charByChar) {
    await t.enterText(dialogField(label), '');
    await t.pump();
    for (var i = 1; i <= text.length; i++) {
      await t.enterText(dialogField(label), text.substring(0, i));
      await t.pump();
    }
  } else {
    await t.enterText(dialogField(label), text);
    await t.pump();
  }
}

Future<void> tapDialogAdd(WidgetTester t) async {
  await t.tap(find.widgetWithText(ElevatedButton, 'Add'));
  await t.pumpAndSettle();
  clearSnackBars(t);
  await t.pump();
}

Future<void> tapDialogCancel(WidgetTester t) async {
  await t.tap(find.widgetWithText(TextButton, 'Cancel'));
  await t.pumpAndSettle();
}

Future<void> openFromCatalogue(WidgetTester t, String code) async {
  await t.tap(find.descendant(of: shopCard(code), matching: find.byKey(const Key('add-item'))));
  await t.pumpAndSettle();
}

Future<void> reopenFromCart(WidgetTester t, String code) async {
  await t.tap(find.descendant(of: cartCard(code), matching: find.byKey(const Key('cart-edit'))));
  await t.pumpAndSettle();
}

Future<void> removeFromCart(WidgetTester t, String code) async {
  await t.tap(find.descendant(of: cartCard(code), matching: find.byKey(const Key('cart-delete'))));
  await t.pumpAndSettle();
  await t.tap(find.widgetWithText(ElevatedButton, 'Remove'));
  await t.pumpAndSettle();
  clearSnackBars(t);
  await t.pump();
}

/// userdetail.dart: the catalogue is shown by tapping the search bar.
Future<void> showCartCatalogue(WidgetTester t) async {
  if (find.byType(ShopItemCard).evaluate().isNotEmpty) return;
  await t.tap(find.descendant(of: find.byType(ItemSearchBar), matching: find.byType(TextField)));
  await t.pumpAndSettle();
}

/// edit_order_page.dart: "Add Items" (header button, or the empty-cart one).
Future<void> showEditCatalogue(WidgetTester t) async {
  if (find.byType(ShopItemCard).evaluate().isNotEmpty) return;
  await t.tap(find.text('Add Items').first);
  await t.pumpAndSettle();
}

/// Hide the catalogue (userdetail close icon / edit "Back to Cart").
Future<void> showCart(WidgetTester t) async {
  if (find.byType(ShopItemCard).evaluate().isEmpty) return;
  final back = find.text('Back to Cart');
  if (back.evaluate().isNotEmpty) {
    await t.tap(back);
  } else {
    await t.tap(find.byKey(const Key('catalogue-close')).first);
  }
  await t.pumpAndSettle();
}

// ---------------------------------------------------------------- checks

/// Compare every cart line on screen with the model; record violations and
/// then re-sync the model to the screen so later checks stay independent.
void checkCart(
  WidgetTester t,
  Map<String, ModelLine> model,
  Violations v,
  String ctx,
) {
  final lines = screenLines(t);
  final seen = <String>{};
  for (final l in lines) {
    final code = l['item_code'].toString();
    seen.add(code);
    final m = model[code];
    if (m == null) {
      v.add('line-set', '$ctx: unexpected line $code');
      continue;
    }
    final rate = num2(l['item_price1']);
    final qty = num2(l['qty']);
    final disc = num2(l['item_disc']);
    final tax = num2(l['item_tax']);
    final free = num2(l['free']);
    final sub = num2(l['subtotal']);
    if (rate != m.rate) {
      v.add(
        m.rateEdited ? 'rate-mismatch' : 'rate-drift',
        '$ctx: $code rate on line $rate, rep ${m.rateEdited ? 'set' : 'never edited; fresh add'} ${m.rate}',
      );
    }
    if (!m.rateEdited && rate != m.initialRate) {
      v.add('rate-drift', '$ctx: $code unit rate $rate != fresh-add rate ${m.initialRate} (rate never edited)');
    }
    if (qty != m.qty || disc != m.disc || tax != m.tax || free != m.free) {
      v.add('input-mismatch',
          '$ctx: $code line qty/disc/tax/free $qty/$disc/$tax/$free, rep entered ${m.qty}/${m.disc}/${m.tax}/${m.free}');
    }
    final own = computeLine(qty: qty, rate: rate, tax: tax, disc: disc).total;
    if (sub != own) {
      v.add('subtotal-formula', '$ctx: $code line subtotal $sub != computeLine(its inputs) $own');
    }
    final want = m.money.total;
    if (sub != want) {
      v.add('subtotal', '$ctx: $code line subtotal $sub != fresh add ${want.toStringAsFixed(2)} ($m)');
    }
    // re-sync to what the screen now holds
    m
      ..rate = rate
      ..qty = qty
      ..disc = disc
      ..tax = tax
      ..free = free;
  }
  for (final code in model.keys.where((c) => !seen.contains(c)).toList()) {
    v.add('line-set', '$ctx: line $code missing from cart');
    model.remove(code);
  }
  final total = checkoutTotal(t);
  final want = model.values.fold<int>(0, (s, m) => s + m.money.totalPaise);
  if (model.isNotEmpty) {
    if (total == null) {
      v.add('total', '$ctx: no CheckoutBar with ${model.length} line(s)');
    } else if (toPaise(total) != want) {
      v.add('total', '$ctx: CheckoutBar total $total != sum of fresh adds ${paiseToFixed(want)}');
    }
  }
}

/// Dialog fields right after it opened.
void checkDialogOpened(
  WidgetTester t,
  ModelLine m,
  Violations v,
  String ctx, {
  required bool reopen,
}) {
  final rate = num2(fieldText(t, 'Rate'), double.nan);
  if (rate != m.rate) {
    v.add(reopen ? 'reopen-rate' : 'add-rate',
        '$ctx: ${m.code} dialog Rate "${fieldText(t, 'Rate')}" != ${m.rate.toStringAsFixed(2)}');
  }
  final qty = num2(fieldText(t, 'Quantity'), double.nan);
  final disc = num2(fieldText(t, 'Discount'), double.nan);
  final free = num2(fieldText(t, 'Free'), 0);
  if (qty != m.qty || disc != m.disc || free != m.free) {
    v.add('dialog-inputs',
        '$ctx: ${m.code} dialog qty/disc/free "${fieldText(t, 'Quantity')}"/"${fieldText(t, 'Discount')}"/"${fieldText(t, 'Free')}" != ${m.qty}/${m.disc}/${m.free}');
  }
  if (reopen) {
    final sub = fieldText(t, 'Subtotal');
    if (sub != m.money.total.toStringAsFixed(2)) {
      v.add('dialog-subtotal', '$ctx: ${m.code} re-opened Subtotal "$sub" != ${m.money.total.toStringAsFixed(2)}');
    }
  }
}

/// Before tapping Add: the Subtotal the rep sees must be what will be billed.
void checkDialogBeforeAdd(WidgetTester t, ModelLine p, Violations v, String ctx) {
  final rate = num2(fieldText(t, 'Rate'), double.nan);
  if (rate != p.rate) {
    v.add(p.rateEdited ? 'rate-mismatch' : 'rate-drift',
        '$ctx: ${p.code} dialog Rate "${fieldText(t, 'Rate')}" != ${p.rate} before Add');
  }
  final sub = fieldText(t, 'Subtotal');
  if (sub.isNotEmpty && sub != p.money.total.toStringAsFixed(2)) {
    v.add('dialog-subtotal',
        '$ctx: ${p.code} dialog shows Subtotal $sub, cart will bill ${p.money.total.toStringAsFixed(2)} ($p)');
  }
}

/// One line of a request body, normalised.
class SentLine {
  final String code;
  final double rate, qty, disc, tax, free;
  final double? subtotal;
  SentLine(this.code, this.rate, this.qty, this.disc, this.tax, this.free, this.subtotal);
}

void checkSent(
  List<SentLine> sent,
  Map<String, ModelLine> model,
  Violations v,
  String ctx,
) {
  final codes = sent.map((s) => s.code).toList();
  if (codes.toSet().length != codes.length ||
      codes.toSet().difference(model.keys.toSet()).isNotEmpty ||
      model.keys.toSet().difference(codes.toSet()).isNotEmpty) {
    v.add('payload-lines', '$ctx: sent $codes, cart has ${model.keys.toList()}');
  }
  var sum = 0;
  for (final s in sent) {
    final m = model[s.code];
    if (m == null) continue;
    if (s.rate != m.rate || s.qty != m.qty || s.disc != m.disc || s.tax != m.tax || s.free != m.free) {
      v.add('payload',
          '$ctx: ${s.code} sent rate/qty/disc/tax/free ${s.rate}/${s.qty}/${s.disc}/${s.tax}/${s.free} != $m');
    }
    final line = computeLine(qty: s.qty, rate: s.rate, tax: s.tax, disc: s.disc);
    sum += line.totalPaise;
    if (s.subtotal != null && s.subtotal != m.money.total) {
      v.add('payload', '$ctx: ${s.code} sent subtotal ${s.subtotal} != ${m.money.total}');
    }
  }
  final want = model.values.fold<int>(0, (s, m) => s + m.money.totalPaise);
  if (sum != want) {
    v.add('payload-total', '$ctx: server will bill ${paiseToFixed(sum)} != cart ${paiseToFixed(want)}');
  }
}
