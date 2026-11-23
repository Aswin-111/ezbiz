import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ezbiz/Consts/consts.dart' as consts;
import 'package:ezbiz/helper/helper.dart';
import 'package:http/http.dart' as http;

/// Why a request never produced an HTTP response.
enum ApiFailure { timeout, network }

/// Thrown when no HTTP response was received (timeout / socket error).
/// HTTP error statuses are returned as normal responses, not thrown.
class ApiException implements Exception {
  final ApiFailure failure;
  final Object? cause;

  const ApiException(this.failure, [this.cause]);

  @override
  String toString() => 'ApiException($failure, $cause)';
}

/// Thin HTTP wrapper shared by every page.
///
/// - Base URL from `API_BASE_URL` (see [baseUrl]).
/// - Auth headers (Bearer + x-mac-address) via [authHeaders].
/// - Timeouts: [orderTimeout] for `POST /orders`, [defaultTimeout] otherwise.
/// - Any 401 on an authenticated call runs [onUnauthorized]
///   (defaults to [clearAuthAndNavigateToLogin]).
class ApiClient {
  ApiClient({
    http.Client? client,
    String? baseUrl,
    Future<Map<String, String>> Function()? headers,
    void Function()? onUnauthorized,
    this.defaultTimeout = const Duration(seconds: 20),
    this.orderTimeout = const Duration(seconds: 60),
  }) : _client = client,
       baseUrl = baseUrl ?? _defaultBaseUrl,
       _headers = headers ?? authHeaders,
       _onUnauthorized = onUnauthorized ?? clearAuthAndNavigateToLogin;

  static const _defaultBaseUrl = consts.baseUrl;

  static ApiClient? _shared;

  /// Process-wide default instance used when a page is not given one.
  static ApiClient get shared => _shared ??= ApiClient();

  http.Client? _client;
  http.Client get _http => _client ??= http.Client();

  final String baseUrl;
  final Future<Map<String, String>> Function() _headers;
  final void Function() _onUnauthorized;
  final Duration defaultTimeout;
  final Duration orderTimeout;

  Uri uri(String path, [Map<String, String>? query]) {
    final u = Uri.parse('$baseUrl$path');
    return query == null ? u : u.replace(queryParameters: query);
  }

  Duration timeoutFor(String method, String path) =>
      (method == 'POST' && path == '/orders') ? orderTimeout : defaultTimeout;

  Future<http.Response> get(
    String path, {
    Map<String, String>? query,
    Future<void> Function()? before401,
  }) => _send('GET', path, query: query, before401: before401);

  Future<http.Response> post(
    String path, {
    Object? body,
    Future<void> Function()? before401,
  }) => _send('POST', path, body: body, before401: before401);

  Future<http.Response> put(String path, {Object? body}) =>
      _send('PUT', path, body: body);

  Future<http.Response> delete(String path) => _send('DELETE', path);

  /// Unauthenticated POST (login). Sends only Content-Type, no 401 handling.
  Future<http.Response> postPublic(String path, {Object? body}) =>
      _send('POST', path, body: body, authenticated: false);

  Future<http.Response> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool authenticated = true,
    Future<void> Function()? before401,
  }) async {
    final headers =
        authenticated
            ? await _headers()
            : <String, String>{'Content-Type': 'application/json'};
    final request = http.Request(method, uri(path, query))
      ..headers.addAll(headers);
    if (body != null) {
      request.body = body is String ? body : jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeoutFor(method, path));
    } on TimeoutException catch (e) {
      throw ApiException(ApiFailure.timeout, e);
    } on SocketException catch (e) {
      throw ApiException(ApiFailure.network, e);
    } on http.ClientException catch (e) {
      throw ApiException(ApiFailure.network, e);
    } on HandshakeException catch (e) {
      throw ApiException(ApiFailure.network, e);
    }

    if (authenticated && response.statusCode == 401) {
      if (before401 != null) await before401();
      _onUnauthorized();
    }
    return response;
  }

  /// Server error text: backend sends both `msg` and `message`.
  static String? messageOf(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        final m = decoded['message'] ?? decoded['msg'];
        if (m != null && m.toString().trim().isNotEmpty) return m.toString();
      }
    } catch (_) {}
    return null;
  }
}

const kCantReachServer =
    "Can't reach the server. Check your connection and try again.";
