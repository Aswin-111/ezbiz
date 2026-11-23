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

/// Tax-inclusive net rate -> tax-exclusive rate.
double netRateToRate(double netRate, double taxPercent) {
  if (taxPercent <= 0) return netRate;
  return netRate / (1 + (taxPercent / 100));
}

/// Rate the order cart (userdetail.dart) starts an item with:
/// the 2-dp text in the rate field, parsed back.
/// NOTE (unchanged, needs owner approval): the cart also applies this to an
/// item that is already in the cart when it is re-opened, which removes the
/// tax a second time. See fix_report.md "Needs owner approval".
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
