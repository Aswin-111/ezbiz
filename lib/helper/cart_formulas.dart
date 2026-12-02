import 'package:ezbiz/helper/num_parse.dart';
import 'money.dart';

// Pricing formulas used by the order screens, extracted as pure functions
// so they can be unit-tested. Amount maths lives in money.dart.

double _toDouble(dynamic value) {
  if (value == null) return 0.0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim()) ?? 0.0;
}

/// The price list value shown for a catalogue item. Item master prices are
/// tax-INCLUSIVE ("net rate"). Wholesale customers ('W') use item_price2
/// when it is set.
double catalogueNetRate(Map<String, dynamic> item, String custType) {
  final p1 = _toDouble(item['item_price1']);
  final p2 = _toDouble(item['item_price2']);
  if (custType == 'W') return p2 > 0 ? p2 : p1;
  return p1;
}

/// Wholesale rate (item_price2, the price list wholesale 'W' customers get).
/// Display only: reps can't edit it and the cart never reads it from here.
double wholesaleRate(Map<String, dynamic> item) => _toDouble(item['item_price2']);

/// Wholesale rate for the item dialog: the line's own item_price2, else the
/// already-loaded catalogue's (matched by item_code), else 0 (shown as "—").
double wholesaleFor(
  Map<String, dynamic> item,
  Iterable<Map<String, dynamic>> catalogue,
) {
  final own = wholesaleRate(item);
  if (own > 0) return own;
  final code = (item['item_code'] ?? '').toString();
  if (code.isEmpty) return 0;
  for (final c in catalogue) {
    if ((c['item_code'] ?? '').toString() == code) return wholesaleRate(c);
  }
  return 0;
}

/// Carries the wholesale rate on a cart line so a re-opened line can show it.
/// Display only: [orderDetailsPayload] strips it before the order is sent.
Map<String, dynamic> withWholesale(Map<String, dynamic> line, double wholesale) =>
    wholesale > 0 ? {...line, 'item_price2': wholesale} : line;

/// Cart lines exactly as POST /orders received them before the wholesale
/// rate was carried on the line (same keys, same order).
List<Map<String, dynamic>> orderDetailsPayload(
  List<Map<String, dynamic>> lines,
) => [for (final l in lines) Map<String, dynamic>.from(l)..remove('item_price2')];

/// A rate for display: 2 decimals, or "—" when missing / 0.
String rateText(double value) => value > 0 ? value.toStringAsFixed(2) : '—';

/// Tax-inclusive net rate -> tax-exclusive rate.
double netRateToRate(double netRate, double taxPercent) {
  if (taxPercent <= 0) return netRate;
  return netRate / (1 + (taxPercent / 100));
}

/// Rate the order cart (userdetail.dart) starts an item with:
/// the 2-dp text in the rate field, parsed back.
/// For an item already in the cart use [cartDialogTexts], which keeps the
/// saved rate (re-opening must not remove tax a second time).
double cartInitialRate(Map<String, dynamic> item, String custType) {
  final tax = _toDouble(item['item_tax']);
  final rate = netRateToRate(catalogueNetRate(item, custType), tax);
  return double.parse(rate.toStringAsFixed(2));
}

/// Rate the edit screen (edit_order_page.dart) opens the item dialog with.
/// - an order/cart line (has 'subtotal'): its stored tax-exclusive rate;
/// - a catalogue item: priced exactly like the order cart (net rate -> rate,
///   wholesale price2), so adding an item while editing costs the same as
///   adding it to a new order.
double editInitialRate(Map<String, dynamic> item, String custType) {
  if (item.containsKey('subtotal')) {
    return double.parse(
      _toDouble(item['item_price1'] ?? item['price']).toStringAsFixed(2),
    );
  }
  return cartInitialRate(item, custType);
}

/// Line subtotal in rupees (2 dp), via the canonical money module.
double lineSubtotal({
  required double rate,
  required double tax,
  required double discount,
  required double quantity,
}) {
  return computeLine(qty: quantity, rate: rate, tax: tax, disc: discount).total;
}

int _toInt(dynamic value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is num) return value.toInt();
  final text = value.toString().trim();
  return int.tryParse(text) ?? double.tryParse(text)?.toInt() ?? 0;
}

/// Initial text of every field in the order cart's item dialog
/// (userdetail.dart). `item` is a catalogue item (first add) or a line that
/// is already in the cart (re-open).
Map<String, String> cartDialogTexts(Map<String, dynamic> item, String custType) {
  final tax = _toDouble(item['item_tax']);
  final double rate;
  final double netrate;
  if (item.containsKey('subtotal')) {
    // Already in the cart: its rate is tax-EXCLUSIVE already. Re-open with
    // exactly what was saved (owner-approved fix: never remove tax twice).
    rate = _toDouble(item['item_price1']);
    netrate = item['netrate'] != null
        ? _toDouble(item['netrate'])
        : rate + (rate * tax / 100);
  } else {
    netrate = catalogueNetRate(item, custType);
    rate = netRateToRate(netrate, tax);
  }
  return {
    // Display only; may be fractional. display_stock (billing mode) when sent.
    'stock': qtyText(item['display_stock'] ?? item['item_qty']),
    'mrp': _toDouble(item['item_mrp']).toStringAsFixed(2),
    'tax': tax.toStringAsFixed(2),
    'rate': rate.toStringAsFixed(2),
    'netrate': netrate.toStringAsFixed(2),
    'qty': item['qty'] != null ? _toDouble(item['qty']).toString() : '1',
    'free': item['free'] != null ? _toDouble(item['free']).toString() : '',
    'discount': _toDouble(item['discount'] ?? item['item_disc']).toStringAsFixed(2),
    'offer': item['offer']?.toString() ?? '',
    'subtotal': item['subtotal'] != null ? _toDouble(item['subtotal']).toStringAsFixed(2) : '',
  };
}

/// The cart line the item dialog saves (userdetail.dart _collectUpdatedItem).
Map<String, dynamic> collectCartLine(Map<String, dynamic> item, Map<String, String> texts) {
  final rate = double.tryParse(texts['rate'] ?? '') ?? 0.0;
  final tax = double.tryParse(texts['tax'] ?? '') ?? 0.0;
  final discount = double.tryParse(texts['discount'] ?? '') ?? 0.0;
  final quantity = double.tryParse(texts['qty'] ?? '') ?? 1.0;
  return {
    'item_code': item['item_code'],
    'item_name': item['item_name'],
    'item_uom': item['item_uom'],
    'hsn_code': item['hsn_code'],
    'item_qty': _toInt(texts['stock']),
    'item_price1': rate,
    'item_mrp': _toDouble(texts['mrp']),
    'item_tax': tax,
    'item_disc': discount,
    'qty': double.tryParse((texts['qty'] ?? '').trim()) ?? 1.0,
    'free': _toDouble(texts['free']),
    'offer': texts['offer'] ?? '',
    // Display only (the server recomputes it from the rate): keep the Net
    // Rate the rep saw, so re-opening shows 45.00, not 45.01.
    'netrate': double.tryParse((texts['netrate'] ?? '').trim()) ??
        rate + (rate * tax / 100),
    'subtotal': computeLine(qty: quantity, rate: rate, tax: tax, disc: discount).total,
  };
}

/// The line the stock screen's item dialog saves (stock.dart). Same fields
/// as before, plus the wholesale rate carried for display when the line is
/// re-opened (item_price2: the item's own, else the loaded catalogue's).
Map<String, dynamic> stockCartLine(
  Map<String, dynamic> item,
  Map<String, String> texts,
  Iterable<Map<String, dynamic>> catalogue,
) {
  final rate = double.tryParse(texts['rate'] ?? '') ?? 0.0;
  final tax = double.tryParse(texts['tax'] ?? '') ?? 0.0;
  final discount = double.tryParse(texts['discount'] ?? '') ?? 0.0;
  final qty = double.tryParse(texts['qty'] ?? '') ?? 1.0;
  return withWholesale({
    'item_code': item['item_code'],
    'item_name': item['item_name'],
    'item_uom': item['item_uom'],
    'hsn_code': item['hsn_code'],
    'item_qty': int.tryParse(texts['stock'] ?? '') ?? 0,
    'item_price1': rate,
    'item_mrp': double.tryParse(texts['mrp'] ?? '') ?? 0.0,
    'item_tax': tax,
    'item_disc': discount,
    'qty': int.tryParse(texts['qty'] ?? '') ?? 0,
    'free': int.tryParse(texts['free'] ?? '') ?? 0,
    'offer': texts['offer'] ?? '',
    'netrate': rate + (rate * tax / 100),
    'subtotal': computeLine(qty: qty, rate: rate, tax: tax, disc: discount).total,
  }, wholesaleFor(item, catalogue));
}

