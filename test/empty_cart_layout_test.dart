// The empty-cart message must fit whatever height is left for it (keyboard
// open, small phones, large text). Found on the emulator E2E run: the
// message overflowed by 3.3 px.
import 'package:ezbiz/pages/userdetail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/prod_data.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'comp_code': 'C001', 'user_id': 'U1'}));

  testWidgets('empty cart: no overflow at any height, keyboard open or not', (t) async {
    // The emulator's screen: 1080 x 2340 at 3x (360 x 780 logical); keyboard
    // heights in physical pixels.
    // 980: the space left is just below the message height (overflowed before
    // the fix). From ~985 the page header itself no longer fits (open issue).
    for (final keyboard in [0.0, 600.0, 900.0, 980.0]) {
      const height = 2340.0;
      t.view.physicalSize = const Size(1080, height);
      t.view.devicePixelRatio = 3.0;
      t.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await t.pumpWidget(ScreenUtilInit(
        designSize: const Size(375, 812),
        child: MaterialApp(
          key: UniqueKey(),
          home: UserDetailsPage(
            userData: const {'cust_code': '1001', 'cust_name': 'CASH', 'cust_type': 'R'},
            compCode: 'C001',
            custType: 'R',
            api: mockApi((r) async => shopDetailsPage(const [], const {})),
          ),
        ),
      ));
      await t.pumpAndSettle();
      // The page opens on the catalogue; closing it shows the (empty) cart.
      await t.tap(find.byKey(const Key('catalogue-close')).first);
      await t.pumpAndSettle();
      expect(find.text('Your cart is empty'), findsOneWidget, reason: 'keyboard $keyboard');
      final ex = t.takeException();
      expect(ex, isNull, reason: 'keyboard $keyboard');
    }
    t.view.reset();
  });
}
