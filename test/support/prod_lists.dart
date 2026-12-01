// Production-shaped /allcust and /order-reports fixtures plus a fake server
// for screens that call the top-level `http.get` (home.dart,
// order_history.dart) and so cannot take an injected ApiClient.
//
// Shapes follow backend/controllers/cust.controller.js:
//  * /allcust (getAllCust): cust_name is passed through raw — the customer
//    sync's zod schema makes it optional, so it can be "" or missing (key
//    omitted by JSON.stringify). cust_phone/address/area/type/gst are `|| "N/A"`
//    / `|| "R"`, so a numeric phone stays a number. old_bal is `Old_bal ?? 0`
//    (int or double).
//  * /order-reports (getOrderReports): pagination {page,limit,total,totalPages},
//    subtotal {trx_total, trx_netamount, count} over non-cancelled orders,
//    rows newest first; totals mix int and double.
//
// Every response goes through jsonEncode so the app sees the real int/double mix.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _shopWords = [
  'SRI', 'GANESH', 'LAKSHMI', 'NEW', 'ROYAL', 'BALAJI', 'MURUGAN', 'ANNAI',
  'KRISHNA', 'SAI', 'VINAYAGA', 'JOTHI', 'zeenath', 'apollo', 'Om', 'Star',
];
const prodAreas = ['TOWN', 'MARKET', 'BUS STAND', 'KOVIL STREET', 'RAILWAY ROAD'];

/// Index of customers whose name is "" / missing / whose phone is a number.
bool custHasEmptyName(int i) => i % 40 == 7;
bool custHasNoName(int i) => i % 90 == 13;
bool custHasNumericPhone(int i) => i % 5 == 0;

/// One row of `/allcust` `users` exactly as the backend serialises it.
Map<String, dynamic> prodCustomer(int i) {
  final r = Random(i * 7919 + 3);
  final m = <String, dynamic>{'cust_code': '${10000 + i}'};
  if (custHasEmptyName(i)) {
    m['cust_name'] = '';
  } else if (!custHasNoName(i)) {
    m['cust_name'] =
        '${_shopWords[r.nextInt(_shopWords.length)]} ${_shopWords[r.nextInt(_shopWords.length)]} STORES $i';
  } // else: key omitted (customer synced without cust_name)
  m['cust_phone'] = custHasNumericPhone(i)
      ? 9000000000 + i // stored as a number by an older sync
      : (i % 5 == 1 ? 'N/A' : '98${(i * 7331).toString().padLeft(8, '0')}');
  m['cust_address'] = i % 7 == 0 ? 'N/A' : 'NO $i, MAIN ROAD';
  m['cust_area'] = i % 11 == 0 ? 'N/A' : prodAreas[i % prodAreas.length];
  m['cust_type'] = i % 3 == 0 ? 'W' : 'R';
  m['cust_gst'] = 'N/A';
  m['old_bal'] = switch (i % 4) { 0 => 0, 1 => 1250, 2 => 1250.75, _ => -300.5 };
  return m;
}

String _sortKey(Map c) => (c['cust_name'] ?? '').toString().toLowerCase();

/// Customers in the backend's order (case-insensitive by name; missing and
/// empty names first). Ties broken by code so the fake itself is stable.
List<Map<String, dynamic>> prodCustomers(int n) {
  final all = [for (var i = 0; i < n; i++) prodCustomer(i)];
  all.sort((a, b) {
    final c = _sortKey(a).compareTo(_sortKey(b));
    return c != 0 ? c : (a['cust_code'] as String).compareTo(b['cust_code'] as String);
  });
  return all;
}

/// GET /allcust?page&limit&name&area like getAllCust.
http.Response allcustResponse(List<Map<String, dynamic>> all, Uri u) {
  final page = max(int.tryParse(u.queryParameters['page'] ?? '') ?? 1, 1);
  final limit = max(int.tryParse(u.queryParameters['limit'] ?? '') ?? 10, 1);
  final name = (u.queryParameters['name'] ?? '').toLowerCase();
  final area = u.queryParameters['area'] ?? '';
  final rows = all.where((c) {
    if (area.isNotEmpty && c['cust_area'] != area) return false;
    if (name.isNotEmpty) {
      final n = c['cust_name'];
      if (n is! String || !n.toLowerCase().contains(name)) return false;
    }
    return true;
  }).toList();
  final start = (page - 1) * limit;
  final data = start >= rows.length ? <Map>[] : rows.sublist(start, min(start + limit, rows.length));
  final areas = {for (final c in rows) c['cust_area']}.where((a) => a != 'N/A').toList()..sort();
  return http.Response(
    jsonEncode({
      'users': data,
      'areas': areas,
      'total': rows.length,
      'page': page,
      'limit': limit,
      'totalPages': (rows.length / limit).ceil(),
    }),
    200,
  );
}

/// One row of `/order-reports` `data` (newest first by index).
Map<String, dynamic> prodOrder(int i) {
  final r = Random(i * 104729 + 11);
  final whole = r.nextInt(3) != 0;
  final num total = whole ? 50 + r.nextInt(20000) : (5000 + r.nextInt(2000000)) / 100;
  // Net = total less a small scheme discount; int for whole amounts.
  final num net = whole ? total - (i % 4) : (((total as double) - 0.5) * 100).round() / 100;
  final status = i % 13 == 0 ? 'C' : (i % 3 == 0 ? 'Y' : 'N');
  return {
    'comp_code': '110111',
    'user_code': 'U1',
    'ord_no': 90000 - i,
    'ord_date': '2026-${(11 - (i ~/ 400)).toString().padLeft(2, '0')}-${(1 + i % 28).toString().padLeft(2, '0')}',
    'ord_time': '10:${(i % 60).toString().padLeft(2, '0')}:00',
    'act_code': '${10000 + i % 1600}',
    'status_flag': status,
    'trx_total': total,
    'trx_netamount': net,
    'cust_name': i % 17 == 0 ? '-' : 'SRI GANESH STORES ${i % 1600}',
    'cust_phone': i % 5 == 0 ? 9000000000 + i : '',
    'cust_address': '',
    'cust_area': prodAreas[i % prodAreas.length],
    'cust_type': i % 3 == 0 ? 'W' : 'R',
  };
}

int _paise(num v) => (v * 100).round();

/// GET /order-reports?page&limit&status like getOrderReports.
http.Response orderReportsResponse(List<Map<String, dynamic>> all, Uri u) {
  final page = max(int.tryParse(u.queryParameters['page'] ?? '') ?? 1, 1);
  final limit = max(int.tryParse(u.queryParameters['limit'] ?? '') ?? 10, 1);
  final status = u.queryParameters['status'];
  final rows = status == null ? all : all.where((o) => o['status_flag'] == status).toList();
  final start = (page - 1) * limit;
  final data = start >= rows.length ? <Map>[] : rows.sublist(start, min(start + limit, rows.length));
  final billable = rows.where((o) => o['status_flag'] != 'C');
  final t = billable.fold<int>(0, (s, o) => s + _paise((o['trx_total'] as num?) ?? 0));
  final n = billable.fold<int>(0, (s, o) => s + _paise((o['trx_netamount'] as num?) ?? 0));
  num fromPaise(int p) => p % 100 == 0 ? p ~/ 100 : p / 100; // JS number → int or double
  return http.Response(
    jsonEncode({
      'filters': {'from': null, 'to': null, 'statuses': status == null ? 'ALL' : [status]},
      'pagination': {
        'page': page,
        'limit': limit,
        'total': rows.length,
        'totalPages': (rows.length / limit).ceil(),
      },
      'subtotal': {'trx_total': fromPaise(t), 'trx_netamount': fromPaise(n), 'count': billable.length},
      'data': data,
    }),
    200,
  );
}

/// Fake backend for screens that use top-level `http.get`. Run the test body
/// inside [run] so `http.Client()` (and `ApiClient.shared`'s lazy client)
/// resolve to this server through `http.runWithClient`.
class FakeHttp {
  FakeHttp(this.handler);

  /// Replaceable per test step.
  Future<http.Response> Function(http.Request r) handler;
  final List<http.Request> requests = [];

  late final http.Client client = MockClient((r) {
    requests.add(r);
    return handler(r);
  });

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(body, () => client);

  List<Uri> get urls => [for (final r in requests) r.url];
  List<Uri> path(String suffix) => [for (final u in urls) if (u.path.endsWith(suffix)) u];
}

/// A response that never arrives (stalled connection).
Future<http.Response> neverResponds(http.Request r) => Completer<http.Response>().future;
