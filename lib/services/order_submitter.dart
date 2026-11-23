import 'dart:convert';

import 'package:ezbiz/helper/device_id.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

enum OrderSubmitStatus {
  /// Order created (or duplicate recognised); [OrderSubmitResult.response]
  /// holds the PDF.
  success,

  /// A submit is already in flight; nothing was sent.
  busy,

  /// Timeout, network error or 5xx. Keep the cart and offer Retry; the
  /// retry reuses the same client_order_id.
  retryable,

  /// 4xx (e.g. 400 invalid line). Keep the cart and show the message.
  rejected,

  /// 401. The draft was saved and the app is navigating to login.
  unauthorized,
}

class OrderSubmitResult {
  final OrderSubmitStatus status;
  final String? message;
  final http.Response? response;

  const OrderSubmitResult(this.status, {this.message, this.response});
}

/// Sends POST /orders with an idempotency key (`client_order_id`).
///
/// The key is created once per cart submit, reused on every retry, and
/// reset only after success or when the cart changes ([cartChanged]).
class OrderSubmitter {
  OrderSubmitter(this.api);

  final ApiClient api;

  String? _clientOrderId;
  bool _sending = false;

  bool get isSending => _sending;
  String? get clientOrderId => _clientOrderId;

  /// Restores a key from a saved draft so the resend stays idempotent.
  void restoreClientOrderId(String? id) {
    if (id != null && id.isNotEmpty) _clientOrderId = id;
  }

  void cartChanged() => _clientOrderId = null;

  Future<OrderSubmitResult> submit(
    Map<String, dynamic> body, {
    Future<void> Function(String clientOrderId)? before401,
  }) async {
    if (_sending) return const OrderSubmitResult(OrderSubmitStatus.busy);
    _sending = true;
    final id = _clientOrderId ??= randomUuidV4();
    try {
      final response = await api.post(
        '/orders',
        body: {...body, 'client_order_id': id},
        before401: before401 == null ? null : () => before401(id),
      );
      final code = response.statusCode;
      if (code == 200 || code == 201) {
        _clientOrderId = null;
        return OrderSubmitResult(OrderSubmitStatus.success, response: response);
      }
      if (code == 401) {
        return const OrderSubmitResult(OrderSubmitStatus.unauthorized);
      }
      final message = ApiClient.messageOf(response);
      if (code >= 400 && code < 500) {
        return OrderSubmitResult(
          OrderSubmitStatus.rejected,
          message: message ?? 'Order rejected (status $code).',
        );
      }
      return OrderSubmitResult(
        OrderSubmitStatus.retryable,
        message: message ?? 'Server error (status $code). Please retry.',
      );
    } on ApiException {
      return const OrderSubmitResult(
        OrderSubmitStatus.retryable,
        message: kCantReachServer,
      );
    } finally {
      _sending = false;
    }
  }
}

/// Unsent cart saved when a submit hits 401, restored on the next visit to
/// the same customer's page.
class CartDraft {
  static const key = 'cart_draft_v1';

  final String custCode;
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>> lines;
  final String? clientOrderId;

  const CartDraft({
    required this.custCode,
    required this.customer,
    required this.lines,
    this.clientOrderId,
  });

  Map<String, dynamic> toJson() => {
    'cust_code': custCode,
    'customer': customer,
    'lines': lines,
    'client_order_id': clientOrderId,
  };

  static CartDraft? fromJson(Object? json) {
    if (json is! Map) return null;
    final lines = json['lines'];
    if (lines is! List) return null;
    return CartDraft(
      custCode: (json['cust_code'] ?? '').toString(),
      customer: Map<String, dynamic>.from(json['customer'] as Map? ?? {}),
      lines: [for (final l in lines) Map<String, dynamic>.from(l as Map)],
      clientOrderId: json['client_order_id']?.toString(),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(toJson()));
  }

  static Future<CartDraft?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      return fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
