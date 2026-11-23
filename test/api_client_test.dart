import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/services/order_submitter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

ApiClient _api(MockClient client, {void Function()? on401}) => ApiClient(
  client: client,
  baseUrl: 'https://test.invalid',
  headers:
      () async => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer tok',
        'x-mac-address': 'dev-1',
      },
  onUnauthorized: on401 ?? () {},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ApiClient', () {
    test('sends auth headers and JSON body to base URL', () async {
      late http.Request seen;
      final api = _api(
        MockClient((r) async {
          seen = r;
          return http.Response('{}', 200);
        }),
      );
      await api.post('/orders', body: {'a': 1});
      expect(seen.url.toString(), 'https://test.invalid/orders');
      expect(seen.headers['Authorization'], 'Bearer tok');
      expect(seen.headers['x-mac-address'], 'dev-1');
      expect(jsonDecode(seen.body), {'a': 1});
    });

    test('postPublic sends no auth headers and ignores 401', () async {
      late http.Request seen;
      var called = 0;
      final api = _api(
        MockClient((r) async {
          seen = r;
          return http.Response('{}', 401);
        }),
        on401: () => called++,
      );
      final r = await api.postPublic('/login', body: {});
      expect(r.statusCode, 401);
      expect(seen.headers.containsKey('Authorization'), isFalse);
      expect(seen.headers.containsKey('x-mac-address'), isFalse);
      expect(called, 0);
    });

    test('401 runs before401 then the central handler', () async {
      final log = <String>[];
      final api = _api(
        MockClient((_) async => http.Response('{}', 401)),
        on401: () => log.add('logout'),
      );
      await api.get('/orders/1', before401: () async => log.add('draft'));
      expect(log, ['draft', 'logout']);
    });

    test('timeouts: 60 s for POST /orders, 20 s otherwise', () {
      final api = _api(MockClient((_) async => http.Response('', 200)));
      expect(api.timeoutFor('POST', '/orders'), const Duration(seconds: 60));
      expect(api.timeoutFor('GET', '/orders/5'), const Duration(seconds: 20));
      expect(api.timeoutFor('POST', '/login'), const Duration(seconds: 20));
    });

    testWidgets('a hung request throws ApiException(timeout) after 20 s', (
      tester,
    ) async {
      {
        final api = _api(MockClient((_) => Completer<http.Response>().future));
        Object? error;
        api.get('/allcust').catchError((Object e) {
          error = e;
          return http.Response('', 599);
        });
        await tester.pump(const Duration(seconds: 19));
        expect(error, isNull);
        await tester.pump(const Duration(seconds: 2));
        expect(error, isA<ApiException>());
        expect((error as ApiException).failure, ApiFailure.timeout);
      }
    });

    test('socket error becomes ApiException(network)', () async {
      final api = _api(
        MockClient((_) async => throw const SocketException('down')),
      );
      await expectLater(
        api.get('/x'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.failure,
            'failure',
            ApiFailure.network,
          ),
        ),
      );
    });

    test('messageOf reads message or msg', () {
      expect(ApiClient.messageOf(http.Response('{"msg":"a"}', 400)), 'a');
      expect(
        ApiClient.messageOf(http.Response('{"msg":"a","message":"b"}', 400)),
        'b',
      );
      expect(ApiClient.messageOf(http.Response('oops', 500)), isNull);
    });

    test('real HttpClient creation is blocked in tests', () {
      // A non-injected client (ApiClient.shared) would hit production.
      expect(() => HttpClient(), throwsStateError);
    });
  });

  group('OrderSubmitter', () {
    test('double submit sends exactly one request', () async {
      final gate = Completer<http.Response>();
      var calls = 0;
      final s = OrderSubmitter(
        _api(
          MockClient((_) {
            calls++;
            return gate.future;
          }),
        ),
      );
      final first = s.submit({'x': 1});
      final second = await s.submit({'x': 1});
      expect(second.status, OrderSubmitStatus.busy);
      gate.complete(http.Response('[]', 200));
      expect((await first).status, OrderSubmitStatus.success);
      expect(calls, 1);
    });

    testWidgets('timeout is retryable and retry reuses client_order_id', (
      tester,
    ) async {
      {
        final ids = <String>[];
        var n = 0;
        final s = OrderSubmitter(
          _api(
            MockClient((r) {
              ids.add(jsonDecode(r.body)['client_order_id'] as String);
              n++;
              return n == 1
                  ? Completer<http.Response>().future
                  : Future.value(http.Response('[]', 200));
            }),
          ),
        );
        OrderSubmitResult? r1;
        s.submit({'x': 1}).then((r) => r1 = r);
        await tester.pump(const Duration(seconds: 59));
        expect(r1, isNull); // still waiting under the 60 s order timeout
        await tester.pump(const Duration(seconds: 2));
        expect(r1!.status, OrderSubmitStatus.retryable);
        expect(r1!.message, kCantReachServer);
        OrderSubmitResult? r2;
        s.submit({'x': 1}).then((r) => r2 = r);
        await tester.pump();
        expect(r2!.status, OrderSubmitStatus.success);
        expect(ids, hasLength(2));
        expect(ids[0], ids[1]);
        expect(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ).hasMatch(ids[0]),
          isTrue,
        );
        expect(s.clientOrderId, ids[0]); // kept until markCompleted()
        s.markCompleted();
        expect(s.clientOrderId, isNull);
      }
    });

    test('5xx is retryable with same key; cart change resets key', () async {
      final ids = <String>[];
      final s = OrderSubmitter(
        _api(
          MockClient((r) async {
            ids.add(jsonDecode(r.body)['client_order_id'] as String);
            return http.Response('{"message":"db down"}', 503);
          }),
        ),
      );
      final r = await s.submit({});
      expect(r.status, OrderSubmitStatus.retryable);
      expect(r.message, 'db down');
      await s.submit({});
      s.cartChanged();
      await s.submit({});
      expect(ids[0], ids[1]);
      expect(ids[2], isNot(ids[0]));
    });

    test('400 is rejected with the server message', () async {
      final s = OrderSubmitter(
        _api(
          MockClient(
            (_) async => http.Response(
              '{"msg":"Line 2: qty must be > 0","message":"Line 2: qty must be > 0"}',
              400,
            ),
          ),
        ),
      );
      final r = await s.submit({});
      expect(r.status, OrderSubmitStatus.rejected);
      expect(r.message, 'Line 2: qty must be > 0');
    });

    test('401 saves the cart draft before logging out', () async {
      final log = <String>[];
      final s = OrderSubmitter(
        _api(
          MockClient((_) async => http.Response('{}', 401)),
          on401: () => log.add('logout'),
        ),
      );
      final r = await s.submit(
        {},
        before401: (id) async {
          await CartDraft(
            custCode: 'C1',
            customer: {'code': 'C1'},
            lines: [
              {'item_code': 'I1', 'qty': 2},
            ],
            clientOrderId: id,
          ).save();
          log.add('draft');
        },
      );
      expect(r.status, OrderSubmitStatus.unauthorized);
      expect(log, ['draft', 'logout']);
      final draft = await CartDraft.load();
      expect(draft!.custCode, 'C1');
      expect(draft.lines.single['item_code'], 'I1');
      expect(draft.clientOrderId, s.clientOrderId);
      await CartDraft.clear();
      expect(await CartDraft.load(), isNull);
    });
  });
}
