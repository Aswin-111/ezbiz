// Canonical order money maths: the Dart port of backend/utils/money.js.
// Reproduces exactly what the order cart billed at creation:
//
//   base     = rate - (rate * disc / 100)
//   subtotal = (base + (base * tax / 100)) * qty   -> rounded to 2 dp
//
// Rounding is toStringAsFixed(2) of the IEEE double. Amounts are then held
// as integer paise, rounded per line and summed. Cess and free quantity do
// not change the amount (the cart never charged them).
// Both ports are checked against test/fixtures/money-vectors.json.

/// Round a double to integer paise the way the cart always has.
int toPaise(double x) {
  if (x.isNaN || x.isInfinite) throw RangeError('amount is not finite');
  if (x.abs() >= 1e15) throw RangeError('amount too large');
  final neg = x < 0;
  final parts = x.abs().toStringAsFixed(2).split('.');
  final paise = int.parse(parts[0]) * 100 + int.parse(parts[1]);
  return neg && paise != 0 ? -paise : paise;
}

double fromPaise(int paise) => paise / 100;

/// Plain 2-dp string for an amount in paise.
String paiseToFixed(int paise) => fromPaise(paise).toStringAsFixed(2);

class MoneyLine {
  final double qty;
  final double rate;
  final double tax;
  final double disc;
  final double cess;
  final double free;
  final double netrate;
  final int totalPaise;
  final int taxablePaise;
  final int taxPaise;
  final int discPaise;

  const MoneyLine._({
    required this.qty,
    required this.rate,
    required this.tax,
    required this.disc,
    required this.cess,
    required this.free,
    required this.netrate,
    required this.totalPaise,
    required this.taxablePaise,
    required this.taxPaise,
    required this.discPaise,
  });

  /// Line total in rupees, exactly 2 dp.
  double get total => fromPaise(totalPaise);
}

MoneyLine computeLine({
  required double qty,
  required double rate,
  double tax = 0,
  double disc = 0,
  double cess = 0,
  double free = 0,
}) {
  final base = rate - (rate * disc / 100);
  final gross = (base + (base * tax / 100)) * qty;
  final totalPaise = toPaise(gross);
  final taxablePaise = toPaise(base * qty);
  return MoneyLine._(
    qty: qty,
    rate: rate,
    tax: tax,
    disc: disc,
    cess: cess,
    free: free,
    netrate: rate + (rate * tax / 100),
    totalPaise: totalPaise,
    taxablePaise: taxablePaise,
    taxPaise: totalPaise - taxablePaise,
    discPaise: toPaise(rate * disc / 100 * qty),
  );
}

class MoneyOrder {
  final List<MoneyLine> lines;
  const MoneyOrder(this.lines);

  int _sum(int Function(MoneyLine) f) => lines.fold(0, (s, l) => s + f(l));
  int get totalPaise => _sum((l) => l.totalPaise);
  int get taxablePaise => _sum((l) => l.taxablePaise);
  int get taxPaise => _sum((l) => l.taxPaise);
  int get discPaise => _sum((l) => l.discPaise);
  double get total => fromPaise(totalPaise);
}

MoneyOrder computeOrder(List<MoneyLine> lines) => MoneyOrder(lines);

double _d(dynamic v, [double fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().trim()) ?? fallback;
}

/// Line from a cart/edit map as the screens store it
/// (item_price1/item_tax/item_disc/qty/free, or price/tax/discount).
MoneyLine lineFromItemMap(Map<String, dynamic> item) {
  return computeLine(
    qty: _d(item['qty'], 1),
    rate: _d(item['item_price1'] ?? item['price']),
    tax: _d(item['item_tax'] ?? item['tax']),
    disc: _d(item['item_disc'] ?? item['discount']),
    cess: _d(item['item_cess'] ?? item['cess']),
    free: _d(item['free']),
  );
}

/// Cart total in paise for a list of item maps.
int cartTotalPaise(List<Map<String, dynamic>> items) =>
    items.fold(0, (s, item) => s + lineFromItemMap(item).totalPaise);
