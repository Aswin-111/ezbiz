// Order history loads the next page by itself when a page doesn't fill the
// screen (rows got shorter in the redesign). It must stop when the server
// says there are no more pages, and must never loop after an error.
import 'dart:convert';

import 'package:ezbiz/pages/order_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/prod_lists.dart';

/// Two orders per page whatever limit is asked, so pages never fill a tall
/// screen and every page after the first is fetched by the auto-load.
http.Response twoPerPage(List<Map<String, dynamic>> all, Uri u) {
  const per = 2;
  final page = int.tryParse(u.queryParameters['page'] ?? '1') ?? 1;
  final start = (page - 1) * per;
  final data = start >= all.length ? <Map>[] : all.sublist(start, (start + per).clamp(0, all.length));
  return http.Response(
    jsonEncode({
      'pagination': {'page': page, 'limit': per, 'total': all.length, 'totalPages': (all.length / per).ceil()},
      'subtotal': {'trx_total': 0, 'trx_netamount': 0, 'count': all.length},
      'data': data,
    }),
    200,
  );
}

Future<void> pumpHistory(WidgetTester t, FakeHttp server) async {
  t.view.physicalSize = const Size(1080, 3000);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await server.run(() async {
    await t.pumpWidget(ScreenUtilInit(designSize: const Size(375, 812), child: MaterialApp(key: UniqueKey(), home: const OrderHistoryPage())));
    // Let every automatic page request run (each one schedules the next check).
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpAndSettle();
  });
}

int pageOf(Uri u) => int.parse(u.queryParameters['page'] ?? '1');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'comp_code': '110111', 'user_id': 'U1', 'auth_token': 'tok', 'device_id_v1': 'dev-1'}));

  testWidgets('auto-load fetches every page once, then stops when the server says there are no more', (t) async {
    final all = [for (var i = 0; i < 6; i++) prodOrder(i)];
    final server = FakeHttp((r) async => r.url.path.endsWith('/order-reports') ? twoPerPage(all, r.url) : http.Response('{}', 404));
    await pumpHistory(t, server);
    final pages = server.path('/order-reports').map(pageOf).toList();
    expect(pages, [1, 2, 3], reason: 'pages 1–3 once each (totalPages 3), never a page 4');
    expect(find.textContaining('No more orders'), findsOneWidget);
  });

  testWidgets('auto-load never loops after an error', (t) async {
    final all = [for (var i = 0; i < 10; i++) prodOrder(i)];
    final server = FakeHttp((r) async {
      if (!r.url.path.endsWith('/order-reports')) return http.Response('{}', 404);
      if (pageOf(r.url) >= 2) return http.Response('{"message":"Internal server error"}', 500);
      return twoPerPage(all, r.url);
    });
    await pumpHistory(t, server);
    final pages = server.path('/order-reports').map(pageOf).toList();
    expect(pages, [1, 2], reason: 'page 2 failed once; no retry loop and no page 3');
  });
}
