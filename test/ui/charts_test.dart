// §7 charts: SalesTrendChart, MonthlyColumnsChart, TopItemsBars, KpiTile.
import 'package:ezbiz/ui/ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget _wrap(Widget child, {bool reduceMotion = false, double textScale = 1}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: [child])),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion, textScaler: TextScaler.linear(textScale)),
        child: c!,
      ),
    );

final _dates = [for (var i = 0; i < 30; i++) DateTime(2026, 11, 6 + i)];
final _current = [for (var i = 0; i < 30; i++) (i * 731 % 9000 + 4000).toDouble()];
final _previous = [for (var i = 0; i < 30; i++) (i * 517 % 7000 + 3000).toDouble()];
const _months = [310000.0, 360000.0, 330000.0, 420000.0, 460000.0, 190000.0];
const _monthLabels = ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _items = [
  TopItemBar('3 PLY SURGICAL MASK 50', 48200),
  TopItemBar('20 20 BISCUIT 25/-', 31500),
  TopItemBar('ZORO ROLLON 6ML', 22000),
  TopItemBar('BJ FACIAL KIT 15GM×4', 18700),
];

Finder _fill(Color? color, {bool gradient = false}) => find.byWidgetPredicate((w) {
      if (w is! Container || w.decoration is! BoxDecoration) return false;
      final d = w.decoration! as BoxDecoration;
      return gradient ? d.gradient is LinearGradient && (d.gradient! as LinearGradient).colors.first == AppColors.teal700 : d.color == color;
    });

void main() {
  group('SalesTrendChart', () {
    testWidgets('draws both periods, legend, and is wrapped in a RepaintBoundary', (t) async {
      await t.pumpWidget(_wrap(SalesTrendChart(current: _current, previous: _previous, dates: _dates, header: const Text('Sales trend'))));
      await t.pumpAndSettle();
      expect(find.byType(LineChart), findsOneWidget);
      expect(find.ancestor(of: find.byType(LineChart), matching: find.byType(RepaintBoundary)), findsWidgets);
      expect(find.text('This'), findsOneWidget);
      expect(find.text('Previous'), findsOneWidget);
      expect(find.text('Sales trend'), findsOneWidget);

      final data = t.widget<LineChart>(find.byType(LineChart)).data;
      expect(data.lineBarsData, hasLength(2));
      final prev = data.lineBarsData.first, cur = data.lineBarsData.last;
      expect(cur.color, AppColors.teal700);
      expect(cur.barWidth, 2.6);
      expect(cur.belowBarData.show, isTrue);
      expect(prev.dashArray, [4, 4]);
      expect(prev.barWidth, 2);
      // Settled: the spots are the full values.
      expect(cur.spots.map((s) => s.y).toList(), _current);
      expect(prev.spots.map((s) => s.y).toList(), _previous);
      expect(data.gridData.getDrawingHorizontalLine(1).dashArray, [3, 4]);
      expect(t.takeException(), isNull);
    });

    testWidgets('draws in from zero over 650 ms', (t) async {
      await t.pumpWidget(_wrap(SalesTrendChart(current: _current, dates: _dates)));
      final first = t.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.last.spots.first.y;
      expect(first, 0);
      await t.pump(const Duration(milliseconds: 300));
      final mid = t.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.last.spots.first.y;
      expect(mid, greaterThan(0));
      expect(mid, lessThan(_current.first));
      await t.pumpAndSettle();
      expect(t.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.last.spots.first.y, _current.first);
      // No previous period → only one line and no "Previous" chip.
      expect(t.widget<LineChart>(find.byType(LineChart)).data.lineBarsData, hasLength(1));
      expect(find.text('Previous'), findsNothing);
    });

    testWidgets('touch shows the tooltip without errors', (t) async {
      await t.pumpWidget(_wrap(SalesTrendChart(current: _current, previous: _previous, dates: _dates)));
      await t.pumpAndSettle();
      final g = await t.startGesture(t.getCenter(find.byType(LineChart)));
      await t.pump(const Duration(milliseconds: 100));
      await g.up();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('nothing is drawn when every value is zero', (t) async {
      await t.pumpWidget(_wrap(SalesTrendChart(current: List.filled(30, 0.0), previous: _previous, dates: _dates, empty: const Text('no data'))));
      expect(find.byType(LineChart), findsNothing);
      expect(find.text('no data'), findsOneWidget);
      await t.pumpWidget(_wrap(SalesTrendChart(current: const [], dates: const [])));
      expect(find.byType(LineChart), findsNothing);
    });
  });

  group('MonthlyColumnsChart', () {
    testWidgets('best month amber with bubble, previous month teal gradient, MTD teal100', (t) async {
      await t.pumpWidget(_wrap(const MonthlyColumnsChart(values: _months, labels: _monthLabels, mtdIndex: 5)));
      await t.pumpAndSettle();
      expect(find.byType(BarChart), findsOneWidget);
      expect(find.ancestor(of: find.byType(BarChart), matching: find.byType(RepaintBoundary)), findsWidgets);
      final groups = t.widget<BarChart>(find.byType(BarChart)).data.barGroups;
      expect(groups, hasLength(6));
      final rods = [for (final g in groups) g.barRods.single];
      expect(rods.map((r) => r.toY).toList(), _months);
      for (final r in rods) {
        expect(r.width, lessThanOrEqualTo(34));
        expect(r.borderRadius!.topLeft.x, lessThanOrEqualTo(10));
        expect(r.borderRadius!.bottomLeft, Radius.zero);
      }
      // Nov (index 4) is the best complete month and also the previous one: amber wins.
      expect((rods[4].gradient! as LinearGradient).colors, [AppColors.amber400, AppColors.amber600]);
      expect(groups[4].showingTooltipIndicators, [0]);
      expect(rods[5].color, AppColors.teal100);
      expect(rods[5].label.show, isTrue);
      expect(rods[5].label.text, contains('MTD'));
      for (final i in [0, 1, 2, 3]) {
        expect(rods[i].color, AppColors.teal200, reason: 'month $i');
        expect(groups[i].showingTooltipIndicators, isEmpty);
      }
      expect(find.text('Nov'), findsOneWidget);
      expect(t.widget<Text>(find.text('Nov')).style!.color, AppColors.amber700);
      expect(t.widget<Text>(find.text('Jul')).style!.color, AppColors.ink400);
    });

    testWidgets('previous month gets the teal gradient when it is not the best', (t) async {
      await t.pumpWidget(_wrap(const MonthlyColumnsChart(values: [500000, 360000, 330000, 420000, 300000, 190000], labels: _monthLabels, mtdIndex: 5)));
      await t.pumpAndSettle();
      final rods = [for (final g in t.widget<BarChart>(find.byType(BarChart)).data.barGroups) g.barRods.single];
      expect((rods[0].gradient! as LinearGradient).colors.first, AppColors.amber400);
      expect((rods[4].gradient! as LinearGradient).colors, [AppColors.teal500, AppColors.teal700]);
    });

    testWidgets('keeps only the last 6 months and draws nothing for all zero', (t) async {
      await t.pumpWidget(_wrap(const MonthlyColumnsChart(values: [1, 2, 3, 4, 5, 6, 7, 8], labels: ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'], mtdIndex: 7)));
      await t.pumpAndSettle();
      expect(t.widget<BarChart>(find.byType(BarChart)).data.barGroups, hasLength(6));
      expect(find.text('a'), findsNothing);
      await t.pumpWidget(_wrap(const MonthlyColumnsChart(values: [0, 0, 0, 0, 0, 0], labels: _monthLabels, mtdIndex: 5)));
      expect(find.byType(BarChart), findsNothing);
    });
  });

  group('TopItemsBars', () {
    testWidgets('names, compact values, first bar teal gradient, widths grow from 0', (t) async {
      await t.pumpWidget(_wrap(const TopItemsBars(items: _items)));
      expect(find.text('3 PLY SURGICAL MASK 50'), findsOneWidget);
      expect(find.text('₹48.2k'), findsOneWidget);
      expect(find.text('₹31.5k'), findsOneWidget);
      double factor(int i) => t.widget<FractionallySizedBox>(find.byType(FractionallySizedBox).at(i)).widthFactor!;
      expect(factor(0), 0);
      await t.pump(const Duration(milliseconds: 300));
      expect(factor(0), inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(factor(0), 1);
      expect(factor(1), closeTo(31500 / 48200, 1e-9));
      expect(_fill(null, gradient: true), findsOneWidget);
      expect(_fill(AppColors.teal400), findsOneWidget);
      expect(_fill(AppColors.teal300), findsOneWidget);
      expect(_fill(AppColors.teal200), findsOneWidget);
      expect(find.ancestor(of: find.text('₹48.2k'), matching: find.byType(RepaintBoundary)), findsWidgets);
    });

    testWidgets('nothing is drawn when every value is zero', (t) async {
      await t.pumpWidget(_wrap(const TopItemsBars(items: [TopItemBar('A', 0), TopItemBar('B', 0)], empty: Text('none'))));
      expect(find.byType(FractionallySizedBox), findsNothing);
      expect(find.text('none'), findsOneWidget);
    });
  });

  group('KpiTile', () {
    testWidgets('highlight tile is teal with an amber arrow; down change is red', (t) async {
      await t.pumpWidget(_wrap(const SizedBox(
        width: 320,
        child: Row(children: [
          Expanded(child: KpiTile(label: 'Sales', value: '₹4.82L', change: '9.2%', up: true, highlight: true)),
          SizedBox(width: 10),
          Expanded(child: KpiTile(label: 'Orders', value: '214', change: '+14', up: true)),
          SizedBox(width: 10),
          Expanded(child: KpiTile(label: 'Avg bill', value: '₹1,840', change: '3.1%', up: false)),
        ]),
      ), textScale: 1.3));
      expect(find.text('₹4.82L'), findsOneWidget);
      expect(t.widget<Text>(find.text('₹4.82L')).style!.color, AppColors.surface);
      expect(t.widget<Icon>(find.byIcon(PhosphorIconsBold.trendUp).first).color, AppColors.amber400);
      expect(t.widget<Text>(find.text('+14')).style!.color, AppColors.teal700);
      expect(t.widget<Text>(find.text('3.1%')).style!.color, AppColors.dangerText);
      expect(find.byIcon(PhosphorIconsBold.trendDown), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('reduce motion: every chart is complete after one frame and settles', (t) async {
    await t.pumpWidget(_wrap(
      Column(children: [
        SalesTrendChart(current: _current, previous: _previous, dates: _dates),
        const MonthlyColumnsChart(values: _months, labels: _monthLabels, mtdIndex: 5),
        const TopItemsBars(items: _items),
      ]),
      reduceMotion: true,
    ));
    await t.pump();
    expect(t.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.last.spots.map((s) => s.y).toList(), _current);
    expect(t.widget<LineChart>(find.byType(LineChart)).duration, Duration.zero);
    expect(t.widget<BarChart>(find.byType(BarChart)).data.barGroups.map((g) => g.barRods.single.toY).toList(), _months);
    expect(t.widget<FractionallySizedBox>(find.byType(FractionallySizedBox).first).widthFactor, 1);
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
