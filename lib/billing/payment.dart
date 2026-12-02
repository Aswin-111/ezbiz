// Payment sheet arithmetic, in exact paise, the same way the server computes
// balance_before / balance_after (billService.js).
import 'package:ezbiz/helper/money.dart';

enum PayMode { cash, upi, credit }

extension PayModeCode on PayMode {
  String get code => switch (this) { PayMode.cash => 'CASH', PayMode.upi => 'UPI', PayMode.credit => 'CREDIT' };
  String get label => switch (this) { PayMode.cash => 'Cash', PayMode.upi => 'UPI', PayMode.credit => 'Credit' };
}

/// Default amount received: the full total for Cash and UPI, 0 for Credit.
int defaultReceivedPaise(PayMode mode, int totalPaise) => mode == PayMode.credit ? 0 : totalPaise;

class BalanceView {
  final int oldPaise;
  final int billPaise;
  final int receivedPaise;
  const BalanceView({required this.oldPaise, required this.billPaise, required this.receivedPaise});

  /// new balance = old balance + this bill − received.
  int get newPaise => oldPaise + billPaise - receivedPaise;
}

/// Parses the "amount received" field: null when not a number ≥ 0.
int? parseReceivedPaise(String text) {
  final v = double.tryParse(text.trim());
  if (v == null || !v.isFinite || v < 0) return null;
  return toPaise(v);
}
