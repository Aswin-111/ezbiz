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

/// Rate the order cart (userdetail.dart) starts a catalogue item with:
/// the 2-dp text in the rate field, parsed back.
double cartInitialRate(Map<String, dynamic> item, String custType) {
  final tax = _toDouble(item['item_tax']);
  final rate = netRateToRate(catalogueNetRate(item, custType), tax);
  return double.parse(rate.toStringAsFixed(2));
}

/// Rate the edit screen (edit_order_page.dart) starts a catalogue item with.
/// LEGACY (as found): treats the tax-inclusive price as the tax-exclusive
/// rate and ignores wholesale pricing.
double editInitialRate(Map<String, dynamic> item) {
  return double.parse(_toDouble(item['item_price1']).toStringAsFixed(2));
}

/// Line subtotal exactly as every screen computes it today.
double legacyLineSubtotal({
  required double rate,
  required double tax,
  required double discount,
  required double quantity,
}) {
  final subtotalTarget = rate - (rate * discount / 100);
  final subtotal = (subtotalTarget + (subtotalTarget * tax / 100)) * quantity;
  return double.parse(subtotal.toStringAsFixed(2));
}
