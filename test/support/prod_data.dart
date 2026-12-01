// Production-shaped fixtures (see backend/docs/critical_audit.md):
// prices mix whole numbers (jsonDecode → int) and decimals (→ double) in the
// same field, item_price2 is 0 for most items, negative stock, empty hsn_code,
// item_uom 'Nos'. Responses are built with jsonEncode → jsonDecode so the app
// sees exactly the int/double mix a real server sends.
import 'dart:convert';
import 'dart:math';

import 'package:ezbiz/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const taxes = [0, 5, 12, 18, 28];

Map<String, dynamic> prodItem(int i, {Random? rng, String comp = '110111'}) {
  final r = rng ?? Random(i);
  final whole = r.nextInt(3) != 0; // most prices are whole numbers
  num price(num base) => whole ? base.round() : (base * 100).round() / 100;
  final p1 = price(5 + r.nextDouble() * 900);
  final hasWholesale = r.nextInt(5) == 0; // item_price2 is 0 for most items
  return {
    'comp_code': comp,
    'item_code': '${2000 + i}',
    'item_name': 'ITEM $i STRX HAIR SERUM 25ML(GREE)-6X90/-',
    'item_mrp': whole ? p1.round() + 10 : p1 + 10.5,
    'item_price1': p1,
    'item_price2': hasWholesale ? price(p1 * 0.9) : 0,
    'item_price3': 0,
    'item_price4': 0,
    'item_price5': 0,
    'item_tax': taxes[r.nextInt(taxes.length)],
    'item_disc': 0,
    'item_cess': 0,
    'item_cost': 0,
    'item_netcost': 0,
    // Mostly whole stock; some negative, some fractional (items sold by MTR).
    'item_qty': r.nextInt(4) == 0
        ? -r.nextInt(10)
        : (r.nextInt(6) == 0 ? r.nextInt(50) + 0.5 : r.nextInt(500)),
    'item_uom': 'Nos',
    'hsn_code': '',
  };
}

/// JSON round trip: ints stay int, decimals become double (like the server).
dynamic wire(Object? o) => jsonDecode(jsonEncode(o));

/// A paginated /shopdetails like the backend's (total, page, limit, totalPages, data).
http.Response shopDetailsPage(List<Map<String, dynamic>> all, Map body) {
  final page = (body['page'] as num? ?? 1).toInt();
  final limit = (body['limit'] as num? ?? 20).toInt();
  final search = (body['search'] ?? '').toString().toLowerCase();
  final rows = search.isEmpty
      ? all
      : all
          .where((i) =>
              i['item_name'].toString().toLowerCase().contains(search) ||
              i['item_code'].toString().toLowerCase().contains(search))
          .toList();
  final start = (page - 1) * limit;
  final data = start >= rows.length ? <Map>[] : rows.sublist(start, min(start + limit, rows.length));
  return http.Response(
    jsonEncode({
      'total': rows.length,
      'page': page,
      'limit': limit,
      'totalPages': (rows.length / limit).ceil(),
      'data': data,
    }),
    200,
  );
}

ApiClient mockApi(Future<http.Response> Function(http.Request r) handler) => ApiClient(
      client: MockClient(handler),
      baseUrl: 'https://test.invalid',
      headers: () async => {'Content-Type': 'application/json'},
      onUnauthorized: () {},
    );
