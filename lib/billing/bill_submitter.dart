import 'package:ezbiz/helper/device_id.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:http/http.dart' as http;

enum BillSubmitStatus {
  /// Bill saved (or the same client_bill_id recognised). [BillSubmitResult.response] holds the bill JSON.
  success,

  /// A save is already in flight; nothing was sent.
  busy,

  /// Timeout, network error or 5xx: keep the cart, offer Retry with the same client_bill_id.
  retryable,

  /// 4xx (400 bad line, 403 billing not enabled, 409 settings): keep the cart, show the message.
  rejected,

  /// 401: the app is navigating to login.
  unauthorized,
}

class BillSubmitResult {
  final BillSubmitStatus status;
  final String? message;
  final http.Response? response;
  const BillSubmitResult(this.status, {this.message, this.response});
}

/// Sends POST /bills with an idempotency key (`client_bill_id`): one UUID per
/// save, reused on every retry, reset only after success ([markCompleted]) or
/// when the cart changes ([cartChanged]). Never creates two bills.
class BillSubmitter {
  BillSubmitter(this.api);

  final ApiClient api;
  String? _clientBillId;
  bool _sending = false;

  bool get isSending => _sending;
  String? get clientBillId => _clientBillId;

  void cartChanged() => _clientBillId = null;
  void markCompleted() => _clientBillId = null;

  Future<BillSubmitResult> submit(Map<String, dynamic> body) async {
    if (_sending) return const BillSubmitResult(BillSubmitStatus.busy);
    _sending = true;
    final id = _clientBillId ??= randomUuidV4();
    try {
      final response = await api.post('/bills', body: {...body, 'client_bill_id': id});
      final code = response.statusCode;
      if (code == 200 || code == 201) return BillSubmitResult(BillSubmitStatus.success, response: response);
      if (code == 401) return const BillSubmitResult(BillSubmitStatus.unauthorized);
      final message = ApiClient.messageOf(response);
      if (code >= 400 && code < 500) {
        return BillSubmitResult(BillSubmitStatus.rejected, message: message ?? 'Bill not saved (status $code).');
      }
      return BillSubmitResult(BillSubmitStatus.retryable, message: message ?? 'Server error (status $code). Please retry.');
    } on ApiException {
      return const BillSubmitResult(BillSubmitStatus.retryable, message: kCantReachServer);
    } finally {
      _sending = false;
    }
  }
}
