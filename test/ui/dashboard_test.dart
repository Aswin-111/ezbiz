// §4 TodayCard, QuickTile, WeekColumns, SwipeToConfirm.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: child)),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
    );

const _days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _values = [1200.0, 800.0, 0.0, 4500.0, 3000.0, 2500.0, 6100.0];

void main() {
  group('TodayCard', () {
    testWidgets('amount, date label, trend text and 3 stats', (t) async {
      await t.pumpWidget(_wrap(const TodayCard(
        amount: 214890.5,
        dateLabel: 'Wed, 4 Dec',
        trendPercent: 12.46,
        stats: [
          TodayStat(label: 'Bills', value: '38'),
          TodayStat(label: 'Collected', value: '₹1.9L', dot: true),
          TodayStat(label: 'Due', value: '₹24.9k'),
        ],
      )));
      expect(find.text("TODAY'S SALES"), findsOneWidget);
      expect(find.text('₹2,14,890.50'), findsOneWidget);
      expect(find.text('Wed, 4 Dec'), findsOneWidget);
      expect(find.text('12.5% vs yesterday'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsBold.trendUp), findsOneWidget);
      for (final s in ['Bills', '38', 'Collected', '₹1.9L', 'Due', '₹24.9k']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      // ₹ in amber200 on the card (amber400 fails WCAG on teal).
      final amount = t.widget<Text>(find.text('₹2,14,890.50'));
      expect(((amount.textSpan! as TextSpan).children!.first as TextSpan).style!.color, AppColors.amber200);
    });

    testWidgets('negative trend says "down" and no stats/trend is fine', (t) async {
      await t.pumpWidget(_wrap(const TodayCard(amount: 0, dateLabel: 'Today', trendPercent: -3)));
      expect(find.text('3.0% down vs yesterday'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsBold.trendDown), findsOneWidget);

      await t.pumpWidget(_wrap(const TodayCard(amount: 0, dateLabel: 'Today')));
      expect(find.textContaining('vs yesterday'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('QuickTile: title, hint and tap (teal and amber)', (t) async {
    var taps = 0;
    await t.pumpWidget(_wrap(Row(children: [
      Expanded(child: QuickTile(title: 'New bill', hint: 'Start a sale', icon: PhosphorIconsRegular.plus, tone: QuickTileTone.amber, onTap: () => taps++)),
      const SizedBox(width: 10),
      Expanded(child: QuickTile(title: 'Customers', hint: '214 saved', icon: PhosphorIconsRegular.users, onTap: () => taps += 10)),
    ])));
    expect(find.text('Start a sale'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsBold.arrowUpRight), findsNWidgets(2));
    await t.tap(find.text('New bill'));
    await t.tap(find.text('Customers'));
    await t.pumpAndSettle();
    expect(taps, 11);
  });

  group('WeekColumns', () {
    testWidgets('renders 7 labels and a semantics label listing the days', (t) async {
      final h = t.ensureSemantics();
      await t.pumpWidget(_wrap(const WeekColumns(values: _values, labels: _days, highlight: 6)));
      await t.pumpAndSettle();
      for (final d in ['M', 'W', 'F']) {
        expect(find.text(d), findsOneWidget);
      }
      expect(find.text('T'), findsNWidgets(2));
      expect(find.text('S'), findsNWidgets(2));
      // Highlighted day value pill.
      expect(find.text('₹6.1k'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Sales per day: M ₹1,200.00, T ₹800.00, W ₹0.00, T ₹4,500.00, F ₹3,000.00, S ₹2,500.00, S ₹6,100.00. Total ₹18,100.00'),
        findsOneWidget,
      );
      h.dispose();
    });

    testWidgets('columns grow in, or appear at full height under reduce motion', (t) async {
      Finder tallest() => find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).gradient != null);

      await t.pumpWidget(_wrap(const WeekColumns(values: _values, labels: _days, highlight: 6)));
      await t.pump(const Duration(milliseconds: 100));
      final mid = t.getSize(tallest()).height;
      await t.pumpAndSettle();
      final full = t.getSize(tallest()).height;
      expect(mid, lessThan(full));
      expect(full, 92);

      await t.pumpWidget(_wrap(const WeekColumns(key: ValueKey('r'), values: _values, labels: _days, highlight: 6), reduceMotion: true));
      await t.pump();
      expect(t.getSize(tallest()).height, 92);
    });
  });

  group('SwipeToConfirm', () {
    Widget swipe(VoidCallback onConfirmed) => _wrap(Center(
          child: SwipeToConfirm(label: 'Swipe to save', semanticAction: 'Save bill', confirmTitle: 'Save this bill?', onConfirmed: onConfirmed, thumbKey: const Key('thumb')),
        ));

    testWidgets('dragging the thumb past 85 % confirms once', (t) async {
      var confirmed = 0;
      await t.pumpWidget(swipe(() => confirmed++));
      expect(find.text('Swipe to save'), findsOneWidget);
      final trackWidth = t.getSize(find.byType(SwipeToConfirm)).width;
      await t.drag(find.byKey(const Key('thumb')), Offset(trackWidth, 0));
      await t.pumpAndSettle();
      expect(confirmed, 1);
      expect(find.byIcon(PhosphorIconsBold.check), findsOneWidget);
      // Further drags do nothing.
      await t.drag(find.byKey(const Key('thumb')), Offset(-trackWidth, 0), warnIfMissed: false);
      await t.drag(find.byKey(const Key('thumb')), Offset(trackWidth, 0), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(confirmed, 1);
    });

    testWidgets('a short drag springs back and does not confirm', (t) async {
      var confirmed = 0;
      await t.pumpWidget(swipe(() => confirmed++));
      final start = t.getTopLeft(find.byKey(const Key('thumb')));
      final trackWidth = t.getSize(find.byType(SwipeToConfirm)).width;
      await t.drag(find.byKey(const Key('thumb')), Offset(trackWidth * 0.5, 0));
      await t.pumpAndSettle();
      expect(confirmed, 0);
      expect(t.getTopLeft(find.byKey(const Key('thumb'))).dx, closeTo(start.dx, 0.5));
      expect(find.byIcon(PhosphorIconsBold.arrowRight), findsOneWidget);
    });

    testWidgets('semantic tap opens a confirm dialog; confirming calls it', (t) async {
      final h = t.ensureSemantics();
      var confirmed = 0;
      await t.pumpWidget(swipe(() => confirmed++));
      final node = t.getSemantics(find.byType(SwipeToConfirm));
      expect(node.label, 'Save bill');

      // Cancel first: nothing happens.
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await t.pumpAndSettle();
      expect(find.text('Save this bill?'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(confirmed, 0);

      final again = t.getSemantics(find.byType(SwipeToConfirm));
      again.owner!.performAction(again.id, SemanticsAction.tap);
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Save bill')));
      await t.pumpAndSettle();
      expect(confirmed, 1);
      h.dispose();
    });

    testWidgets('disabled does not drag', (t) async {
      var confirmed = 0;
      await t.pumpWidget(_wrap(Center(child: SwipeToConfirm(label: 'Swipe', enabled: false, onConfirmed: () => confirmed++, thumbKey: const Key('thumb')))));
      await t.drag(find.byKey(const Key('thumb')), const Offset(800, 0));
      await t.pumpAndSettle();
      expect(confirmed, 0);
    });
  });
}
