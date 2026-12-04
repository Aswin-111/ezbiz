// Smoke test: the debug design gallery builds every component and scrolls to
// the end without exceptions, with and without reduce motion.
import 'package:ezbiz/ui/design_gallery.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpGallery(WidgetTester t) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildAppTheme(), home: const DesignGalleryPage()));
  await t.pump(const Duration(seconds: 1));
}

Future<void> _scrollToEnd(WidgetTester t) async {
  final list = find.byKey(const Key('gallery-list'));
  for (var i = 0; i < 80; i++) {
    final pos = t.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first).position;
    if (pos.pixels >= pos.maxScrollExtent) break;
    await t.drag(list, const Offset(0, -500));
    await t.pump(const Duration(milliseconds: 700));
    expect(t.takeException(), isNull);
  }
}

void main() {
  test('route name', () => expect(DesignGalleryPage.routeName, '/design-gallery'));

  testWidgets('gallery scrolls to the end without exceptions', (t) async {
    await _pumpGallery(t);
    expect(find.text('Design gallery'), findsOneWidget);
    expect(find.text('Reduce motion'), findsOneWidget);
    await _scrollToEnd(t);
    expect(find.text('BRANDLOGO'), findsOneWidget);
    expect(find.byType(BrandLogo), findsNWidgets(3));
    expect(t.takeException(), isNull);
  });

  testWidgets('reduce motion switch: the gallery settles and still scrolls', (t) async {
    await _pumpGallery(t);
    await t.tap(find.byKey(const Key('gallery-reduce-motion')));
    // The shimmer stops, so everything settles.
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byKey(const Key('gallery-reduce-motion'))).value, isTrue);
    await _scrollToEnd(t);
    await t.pumpAndSettle();
    expect(find.text('BRANDLOGO'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('interactive add button and sheet work', (t) async {
    await _pumpGallery(t);
    await t.tap(find.byKey(const Key('gallery-reduce-motion')));
    await t.pumpAndSettle();
    final add = find.byTooltip('Add DOLO 650');
    await t.scrollUntilVisible(add, 300, scrollable: find.descendant(of: find.byKey(const Key('gallery-list')), matching: find.byType(Scrollable)).first);
    await t.tap(add);
    await t.pumpAndSettle();
    expect(find.byTooltip('Add DOLO 650'), findsNothing);

    final sheet = find.text('Sheet');
    await t.scrollUntilVisible(sheet, 300, scrollable: find.descendant(of: find.byKey(const Key('gallery-list')), matching: find.byType(Scrollable)).first);
    await t.tap(sheet);
    await t.pumpAndSettle();
    expect(find.text('Bottom sheet'), findsOneWidget);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(find.text('Bottom sheet'), findsNothing);
  });
}
