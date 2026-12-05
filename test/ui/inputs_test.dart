// §4 AppSearchField, AppTextField, AppChip, StatusBadge, StockPill,
// SegmentedTabs.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: child)),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
    );

BoxDecoration _fieldDecoration(WidgetTester t) => t.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration! as BoxDecoration;

void main() {
  group('AppSearchField', () {
    testWidgets('clear button only with text; clears and reports empty text', (t) async {
      final changes = <String>[];
      var cleared = 0;
      await t.pumpWidget(_wrap(AppSearchField(hint: 'Search 2,181 items', onChanged: changes.add, onClear: () => cleared++)));
      expect(find.text('Search 2,181 items'), findsOneWidget);
      expect(find.byTooltip('Clear search'), findsNothing);

      await t.enterText(find.byType(TextField), 'dolo');
      await t.pump();
      expect(changes.last, 'dolo');
      expect(find.byTooltip('Clear search'), findsOneWidget);

      await t.tap(find.byTooltip('Clear search'));
      await t.pump();
      expect(changes.last, '');
      expect(cleared, 1);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '');
      expect(find.byTooltip('Clear search'), findsNothing);
    });

    testWidgets('works with an external controller', (t) async {
      final c = TextEditingController(text: 'rice');
      addTearDown(c.dispose);
      await t.pumpWidget(_wrap(AppSearchField(controller: c)));
      expect(find.byTooltip('Clear search'), findsOneWidget);
      c.clear();
      await t.pump();
      expect(find.byTooltip('Clear search'), findsNothing);
    });
  });

  group('AppTextField', () {
    testWidgets('label, hint, optional marker, prefix and suffix text', (t) async {
      await t.pumpWidget(_wrap(const Column(children: [
        AppTextField(label: 'Rate', hint: '0.00', prefixText: '₹', optional: true),
        AppTextField(label: 'Discount', suffixText: '%'),
      ])));
      expect(find.text('Rate (optional)'), findsOneWidget);
      expect(find.text('0.00'), findsOneWidget);
      expect(find.text('₹'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
    });

    testWidgets('focus switches to the 2 px focused border', (t) async {
      final changes = <String>[];
      await t.pumpWidget(_wrap(AppTextField(label: 'Name', onChanged: changes.add)));
      final before = _fieldDecoration(t);
      expect(before.color, AppColors.surfaceAlt);
      expect((before.border! as Border).top.width, 1);

      await t.tap(find.byType(TextField));
      await t.pumpAndSettle();
      final after = _fieldDecoration(t);
      expect(after.color, AppColors.surface);
      expect((after.border! as Border).top.width, 2);
      expect((after.border! as Border).top.color, AppColors.teal600);
      expect(after.boxShadow, isNotEmpty);

      await t.enterText(find.byType(TextField), 'Anil');
      expect(changes.last, 'Anil');
      expect(t.takeException(), isNull);
    });

    testWidgets('error text appears below with a danger border', (t) async {
      await t.pumpWidget(_wrap(const AppTextField(label: 'Phone', error: 'Enter 10 digits')));
      expect(find.text('Enter 10 digits'), findsOneWidget);
      final d = _fieldDecoration(t);
      expect((d.border! as Border).top.color, AppColors.dangerBorder);
      expect((d.border! as Border).top.width, 2);

      await t.pumpWidget(_wrap(const AppTextField(label: 'Phone', error: '')));
      expect(find.text('Enter 10 digits'), findsNothing);
    });
  });

  group('AppChip', () {
    testWidgets('selected / unselected, count badge, check only when selected', (t) async {
      var taps = 0;
      await t.pumpWidget(_wrap(Wrap(children: [
        AppChip(label: 'All', selected: true, count: 12, check: true, onTap: () => taps++),
        const AppChip(label: 'Credit', check: true),
      ])));
      expect(find.text('12'), findsOneWidget);
      // Only the selected chip shows the check.
      expect(find.byIcon(PhosphorIconsBold.check), findsOneWidget);
      expect(find.descendant(of: find.widgetWithText(AppChip, 'All'), matching: find.byIcon(PhosphorIconsBold.check)), findsOneWidget);
      final selText = t.widget<Text>(find.text('All'));
      final unselText = t.widget<Text>(find.text('Credit'));
      expect(selText.style!.color, AppColors.surface);
      expect(unselText.style!.color, AppColors.ink700);
      await t.tap(find.text('All'));
      expect(taps, 1);
    });

    testWidgets('selected flag reaches semantics', (t) async {
      final h = t.ensureSemantics();
      await t.pumpWidget(_wrap(const AppChip(label: 'Today', selected: true)));
      expect(t.getSemantics(find.byType(AppChip)), isSemantics(isButton: true, hasSelectedState: true, isSelected: true, label: 'Today'));
      h.dispose();
    });
  });

  group('StatusBadge.forStatus', () {
    testWidgets('tones and capitalised labels', (t) async {
      final cases = {
        'Pending': BadgeTone.teal,
        'cash': BadgeTone.teal,
        'CREDIT': BadgeTone.amber,
        'Retail': BadgeTone.amber,
        'UPI': BadgeTone.info,
        'cancelled': BadgeTone.danger,
        'Draft': BadgeTone.neutral,
      };
      for (final e in cases.entries) {
        final b = StatusBadge.forStatus(e.key);
        expect(b.tone, e.value, reason: e.key);
      }
      expect(StatusBadge.forStatus('CREDIT').label, 'Credit');
      expect(StatusBadge.forStatus('upi').label, 'Upi');
      expect(StatusBadge.forStatus('').label, '');

      await t.pumpWidget(_wrap(Column(children: [StatusBadge.forStatus('Cancelled'), const StatusBadge('Retail', square: true, tone: BadgeTone.amber)])));
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('RETAIL'), findsOneWidget);
    });
  });

  group('StockPill', () {
    testWidgets('text and tone by stock', (t) async {
      expect(StockPill.textFor(-35), 'Stock −35');
      expect(StockPill.textFor(0), 'Out of stock');
      expect(StockPill.textFor(120), '120 in stock');
      expect(StockPill.textFor(2.5), '2.5 in stock');

      await t.pumpWidget(_wrap(const Column(children: [StockPill(-35), StockPill(0), StockPill(120)])));
      BadgeTone tone(String s) => t.widget<StatusBadge>(find.widgetWithText(StatusBadge, s)).tone;
      expect(tone('Stock −35'), BadgeTone.danger);
      expect(tone('Out of stock'), BadgeTone.danger);
      expect(tone('120 in stock'), BadgeTone.teal);
    });
  });

  group('SegmentedTabs', () {
    testWidgets('tapping a label calls onChanged with its index', (t) async {
      final got = <int>[];
      for (final dark in [false, true]) {
        got.clear();
        await t.pumpWidget(_wrap(SegmentedTabs(labels: const ['Day', 'Week', 'Month'], index: 0, dark: dark, onChanged: got.add)));
        await t.tap(find.text('Month'));
        await t.tap(find.text('Week'));
        await t.tap(find.text('Day'));
        expect(got, [2, 1, 0], reason: 'dark=$dark');
      }
    });

    testWidgets('thumb slides to the selected index; instant under reduce motion', (t) async {
      Widget tabs(int i, bool reduce) => _wrap(SegmentedTabs(labels: const ['A', 'B'], index: i, onChanged: (_) {}), reduceMotion: reduce);
      await t.pumpWidget(tabs(0, true));
      await t.pumpWidget(tabs(1, true));
      expect(t.widget<AnimatedPositioned>(find.byType(AnimatedPositioned)).duration, Duration.zero);

      await t.pumpWidget(tabs(0, false));
      await t.pumpWidget(tabs(1, false));
      expect(t.widget<AnimatedPositioned>(find.byType(AnimatedPositioned)).duration, AppMotion.standard);
      await t.pumpAndSettle();
      final thumb = t.getRect(find.descendant(of: find.byType(AnimatedPositioned), matching: find.byType(Container)));
      final b = t.getRect(find.text('B'));
      expect(thumb.contains(b.center), isTrue);
    });
  });
}
