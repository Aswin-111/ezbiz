import 'dart:convert';

import 'package:ezbiz/Consts/consts.dart';
import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/helper/helper.dart';
import 'package:ezbiz/pages/edit_order_page.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/services/order_submitter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

ApiClient _api(MockClient client) => ApiClient(
  client: client,
  baseUrl: 'https://test.invalid',
  headers: () async => {'Content-Type': 'application/json'},
  onUnauthorized: () {},
);

String _draftJson({
  String cust = 'C1',
  String? comp = 'X',
  String? user = 'U1',
}) => jsonEncode(
  CartDraft(
    custCode: cust,
    compCode: comp,
    userId: user,
    customer: {'code': cust},
    lines: [
      {
        'item_code': 'I1',
        'item_name': 'Soap',
        'qty': 2,
        'rate': 10,
        'netrate': 10,
        'tax': 0,
        'discount': 0,
        'subtotal': 20,
      },
    ],
    clientOrderId: 'key-1',
  ).toJson(),
);

void main() {
  group('CartDraft is scoped to customer + comp_code + user_id', () {
    test('offered only when all three match', () async {
      SharedPreferences.setMockInitialValues({
        'comp_code': 'X',
        'user_id': 'U1',
        kCartDraftKey: _draftJson(),
      });
      final d = await CartDraft.loadFor('C1');
      expect(d!.compCode, 'X');
      expect(d.userId, 'U1');
      expect(d.clientOrderId, 'key-1');
    });

    test('draft from another comp_code is not offered', () async {
      SharedPreferences.setMockInitialValues({
        'comp_code': 'Y',
        'user_id': 'U1',
        kCartDraftKey: _draftJson(),
      });
      expect(await CartDraft.loadFor('C1'), isNull);
    });

    test('draft from another user is not offered', () async {
      SharedPreferences.setMockInitialValues({
        'comp_code': 'X',
        'user_id': 'U2',
        kCartDraftKey: _draftJson(),
      });
      expect(await CartDraft.loadFor('C1'), isNull);
    });

    test(
      'draft for another customer or without comp/user is not offered',
      () async {
        SharedPreferences.setMockInitialValues({
          'comp_code': 'X',
          'user_id': 'U1',
          kCartDraftKey: _draftJson(comp: null, user: null),
        });
        expect(await CartDraft.loadFor('C1'), isNull);
        SharedPreferences.setMockInitialValues({
          'comp_code': 'X',
          'user_id': 'U1',
          kCartDraftKey: _draftJson(),
        });
        expect(await CartDraft.loadFor('C2'), isNull);
      },
    );
  });

  group('draft lifetime', () {
    test('explicit logout clears the draft', () async {
      SharedPreferences.setMockInitialValues({
        'auth_token': 't',
        'comp_code': 'X',
        'user_id': 'U1',
        kCartDraftKey: _draftJson(),
      });
      await AuthStorage.logout();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kCartDraftKey), isNull);
      expect(prefs.getString('auth_token'), isNull);
    });

    test('401 path keeps the draft (only auth is cleared)', () async {
      SharedPreferences.setMockInitialValues({
        'auth_token': 't',
        'comp_code': 'X',
        'user_id': 'U1',
        kCartDraftKey: _draftJson(),
      });
      clearAuthAndNavigateToLogin();
      await clearAllAuthPrefs();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('auth_token'), isNull);
      expect(prefs.getString(kCartDraftKey), isNotNull);
    });
  });

  test('client_order_id is kept until markCompleted, so a retry after a '
      'local failure (PDF save) is idempotent', () async {
    final ids = <String>[];
    final s = OrderSubmitter(
      _api(
        MockClient((r) async {
          ids.add(jsonDecode(r.body)['client_order_id'] as String);
          return http.Response('{"pdf":""}', 201);
        }),
      ),
    );
    await s.submit({});
    // Page failed to save the PDF -> no markCompleted -> user retries.
    await s.submit({});
    expect(ids[1], ids[0]);
    s.markCompleted();
    await s.submit({});
    expect(ids[2], isNot(ids[0]));
  });

  group('edit order save errors', () {
    test('network/timeout shows the connectivity message', () {
      expect(
        editSaveErrorMessage(const ApiException(ApiFailure.timeout)),
        kEditSaveNetworkError,
      );
      expect(
        editSaveErrorMessage(const ApiException(ApiFailure.network)),
        kEditSaveNetworkError,
      );
    });

    test('other errors show a generic message', () {
      expect(editSaveErrorMessage(TypeError()), kEditSaveGenericError);
      expect(editSaveErrorMessage(Exception('x')), kEditSaveGenericError);
      expect(kEditSaveGenericError, isNot(contains("Can't reach")));
    });
  });

  testWidgets('Retry SnackBar is hidden when the cart page is popped', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'comp_code': 'X',
      'user_id': 'U1',
      kCartDraftKey: _draftJson(),
    });
    var orderCalls = 0;
    final api = _api(
      MockClient((r) async {
        if (r.url.path.endsWith('/orders')) {
          orderCalls++;
          throw http.ClientException('offline');
        }
        return http.Response('{"data":[]}', 200);
      }),
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        child: MaterialApp(
          // The previous page has a Scaffold too, like the customer list.
          home: Scaffold(
            body: Builder(
              builder:
                  (ctx) => ElevatedButton(
                    onPressed:
                        () => Navigator.push(
                          ctx,
                          MaterialPageRoute(
                            builder:
                                (_) => UserDetailsPage(
                                  userData: const {'cust_code': 'C1'},
                                  compCode: 'X',
                                  custType: 'R',
                                  api: api,
                                ),
                          ),
                        ),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    tester.widget<CheckoutBar>(find.byType(CheckoutBar)).onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(orderCalls, 1);
    expect(find.text('Retry'), findsOneWidget);

    Navigator.of(tester.element(find.byType(UserDetailsPage))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(tester.takeException(), isNull);
    expect(orderCalls, 1);
  });
}
