// §4 QtyStepper, AddButton (morphs into the stepper), CartBar.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: Center(child: child)),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
    );

void main() {
  group('QtyStepper', () {
    testWidgets('small: shows qty, minus and plus callbacks', (t) async {
      var minus = 0, plus = 0;
      await t.pumpWidget(_wrap(QtyStepper(qty: 2.5, onMinus: () => minus++, onPlus: () => plus++, minusKey: const Key('m'), plusKey: const Key('p'))));
      expect(find.text('2.5'), findsOneWidget);
      await t.tap(find.byKey(const Key('m')));
      await t.tap(find.byKey(const Key('p')));
      await t.tap(find.byKey(const Key('p')));
      expect((minus, plus), (1, 2));
      expect(t.getSize(find.byType(QtyStepper)).height, 36);
    });

    testWidgets('big: 48 dp buttons with tooltips, number rolls on change', (t) async {
      var minus = 0, plus = 0;
      Widget build(num q) => _wrap(QtyStepper(qty: q, big: true, onMinus: () => minus++, onPlus: () => plus++));
      await t.pumpWidget(build(3));
      expect(find.text('3'), findsOneWidget);
      await t.tap(find.byTooltip('Decrease quantity'));
      await t.tap(find.byTooltip('Increase quantity'));
      await t.pumpAndSettle();
      expect((minus, plus), (1, 1));

      await t.pumpWidget(build(4));
      await t.pump(const Duration(milliseconds: 50));
      // Mid-roll both numbers are on screen; afterwards only the new one.
      expect(find.text('3'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text('3'), findsNothing);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('null callbacks do nothing', (t) async {
      await t.pumpWidget(_wrap(const QtyStepper(qty: 1, onMinus: null, onPlus: null, plusKey: Key('p'))));
      await t.tap(find.byKey(const Key('p')));
      expect(t.takeException(), isNull);
    });
  });

  group('AddButton', () {
    testWidgets('qty 0 shows the add button; tap calls onAdd', (t) async {
      var adds = 0;
      await t.pumpWidget(_wrap(AddButton(qty: 0, itemName: 'DOLO 650', onAdd: () => adds++, addKey: const Key('add-btn'))));
      expect(find.byTooltip('Add DOLO 650'), findsOneWidget);
      expect(find.byType(QtyStepper), findsNothing);
      await t.tap(find.byKey(const Key('add-btn')));
      await t.pumpAndSettle();
      expect(adds, 1);
    });

    testWidgets('qty > 0 morphs into a QtyStepper', (t) async {
      var minus = 0, plus = 0;
      Widget build(num q) => _wrap(AddButton(qty: q, onAdd: () {}, onMinus: () => minus++, onPlus: () => plus++));
      await t.pumpWidget(build(0));
      await t.pumpWidget(build(2));
      await t.pumpAndSettle();
      expect(find.byType(QtyStepper), findsOneWidget);
      expect(find.byTooltip('Add item'), findsNothing);
      expect(find.text('2'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Increase'));
      await t.tap(find.bySemanticsLabel('Decrease'));
      expect((minus, plus), (1, 1));
    });

    testWidgets('under reduce motion the swap is immediate', (t) async {
      await t.pumpWidget(_wrap(AddButton(qty: 0, onAdd: () {}), reduceMotion: true));
      await t.pumpWidget(_wrap(AddButton(qty: 1, onAdd: () {}), reduceMotion: true));
      expect(find.byType(AnimatedSwitcher), findsNothing);
      expect(find.byType(QtyStepper), findsOneWidget);
      expect(find.byTooltip('Add item'), findsNothing);
    });
  });

  group('CartBar', () {
    testWidgets('units text, total, line badge and action tap', (t) async {
      var taps = 0;
      await t.pumpWidget(_wrap(Padding(
        padding: const EdgeInsets.all(20),
        child: CartBar(lines: 3, units: 7.5, total: 1234.5, onAction: () => taps++, actionKey: const Key('review')),
      )));
      expect(find.text('7.5 units'), findsOneWidget);
      expect(find.text('₹1,234.50'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Review'), findsOneWidget);
      await t.tap(find.byKey(const Key('review')));
      await t.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('singular unit', (t) async {
      await t.pumpWidget(_wrap(Padding(padding: const EdgeInsets.all(20), child: CartBar(lines: 1, units: 1, total: 10, onAction: () {}))));
      expect(find.text('1 unit'), findsOneWidget);
    });

    testWidgets('action is disabled when enabled is false', (t) async {
      var taps = 0;
      await t.pumpWidget(_wrap(Padding(
        padding: const EdgeInsets.all(20),
        child: CartBar(lines: 1, units: 1, total: 10, enabled: false, actionLabel: 'Save', onAction: () => taps++, actionKey: const Key('save')),
      )));
      await t.tap(find.byKey(const Key('save')));
      await t.pumpAndSettle();
      expect(taps, 0);
    });

    testWidgets('badge bumps when the line count changes and settles', (t) async {
      Widget build(int lines) => _wrap(Padding(padding: const EdgeInsets.all(20), child: CartBar(lines: lines, units: lines, total: 10.0 * lines, onAction: () {})));
      await t.pumpWidget(build(1));
      await t.pumpWidget(build(2));
      await t.pump(const Duration(milliseconds: 130));
      final mid = t.widget<Transform>(find.ancestor(of: find.text('2'), matching: find.byType(Transform)).first);
      expect(mid.transform.getMaxScaleOnAxis(), greaterThan(1.1));
      await t.pumpAndSettle();
      final end = t.widget<Transform>(find.ancestor(of: find.text('2'), matching: find.byType(Transform)).first);
      expect(end.transform.getMaxScaleOnAxis(), closeTo(1.0, 0.001));
    });
  });
}
