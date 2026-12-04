// §8 date filter: presets, DateRangePill, showDateRangeSheet.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 4 Dec 2026, 11:30 IST.
final _now = DateTime.utc(2026, 12, 4, 6);

DateRange _r(DateTime from, DateTime to, [String? preset]) => DateRange(from: from, to: to, preset: preset);

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: child),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
    );

class _Harness {
  DateRange? result;
  bool closed = false;
}

Future<_Harness> _open(WidgetTester t, {DateRange? initial, Size size = const Size(400, 900), bool reduceMotion = false, String Function(DateRange)? applyLabel}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final h = _Harness();
  await t.pumpWidget(_wrap(
    Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () async {
            h.result = await showDateRangeSheet(context, initial: initial ?? presetRange(DatePreset.thisMonth, _now), now: _now, applyLabel: applyLabel);
            h.closed = true;
          },
          child: const Text('open'),
        ),
      ),
    ),
    reduceMotion: reduceMotion,
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  expect(find.byKey(const Key('date-sheet')), findsOneWidget);
  return h;
}

Finder _day(String ymd) => find.byKey(Key('date-day-$ymd'));

Future<void> _tap(WidgetTester t, Finder f) async {
  // Day cells live in the horizontal PageView: scroll the page into view, not
  // the cell (ensureVisible on a cell would shift the PageView sideways).
  final isDay = f.evaluate().any((e) => e.widget.key is ValueKey<String> && (e.widget.key! as ValueKey<String>).value.startsWith('date-day-'));
  await t.ensureVisible(isDay ? find.byType(PageView) : f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _apply(WidgetTester t) => _tap(t, find.byKey(const Key('date-apply')));

AppButton _applyButton(WidgetTester t) => t.widget<AppButton>(find.byKey(const Key('date-apply')));

InkWell _navInk(WidgetTester t, String key) => t.widget<InkWell>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(InkWell)));

void main() {
  group('presetRange', () {
    test('IST calendar ranges for 4 Dec 2026', () {
      expect(presetRange(DatePreset.today, _now), _r(DateTime(2026, 12, 4), DateTime(2026, 12, 4), 'today'));
      expect(presetRange(DatePreset.yesterday, _now), _r(DateTime(2026, 12, 3), DateTime(2026, 12, 3), 'yesterday'));
      expect(presetRange(DatePreset.last7, _now), _r(DateTime(2026, 11, 28), DateTime(2026, 12, 4), 'last7'));
      expect(presetRange(DatePreset.thisMonth, _now), _r(DateTime(2026, 12, 1), DateTime(2026, 12, 4), 'thisMonth'));
      expect(presetRange(DatePreset.lastMonth, _now), _r(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'lastMonth'));
      expect(presetRange(DatePreset.finYear, _now), _r(DateTime(2026, 4, 1), DateTime(2026, 12, 4), 'finYear'));
      expect(presetRange(DatePreset.last7, _now).days, 7);
      expect(presetRange(DatePreset.last30, _now).days, 30);
      expect(presetRange(DatePreset.last30, _now).to, presetRange(DatePreset.today, _now).to);
    });

    test('a UTC instant that is already the next day in IST', () {
      // 30 Nov 19:00 UTC = 1 Dec 00:30 IST.
      final now = DateTime.utc(2026, 11, 30, 19);
      expect(presetRange(DatePreset.today, now), _r(DateTime(2026, 12, 1), DateTime(2026, 12, 1), 'today'));
      expect(presetRange(DatePreset.yesterday, now).from, DateTime(2026, 11, 30));
      expect(presetRange(DatePreset.thisMonth, now), _r(DateTime(2026, 12, 1), DateTime(2026, 12, 1), 'thisMonth'));
      expect(presetRange(DatePreset.lastMonth, now), _r(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'lastMonth'));
    });

    test('January: last month is December of the previous year; FY across years', () {
      final now = DateTime.utc(2027, 1, 10, 6);
      expect(presetRange(DatePreset.lastMonth, now), _r(DateTime(2026, 12, 1), DateTime(2026, 12, 31), 'lastMonth'));
      expect(presetRange(DatePreset.finYear, now), _r(DateTime(2026, 4, 1), DateTime(2027, 1, 10), 'finYear'));
      // 31 Mar 18:30Z is 1 Apr IST: a new FY of one day.
      final fyStart = DateTime.utc(2027, 3, 31, 18, 30);
      expect(presetRange(DatePreset.finYear, fyStart), _r(DateTime(2027, 4, 1), DateTime(2027, 4, 1), 'finYear'));
      expect(DatePreset.finYear.label(fyStart), 'FY 27-28');
    });

    test('labels', () {
      expect([for (final p in DatePreset.values) p.label(_now)], ['Today', 'Yesterday', 'Last 7 days', 'Last 30 days', 'This month', 'Last month', 'FY 26-27']);
      expect(presetRange(DatePreset.finYear, _now).presetLabel, 'FY 26-27');
      expect(_r(DateTime(2026, 12, 1), DateTime(2026, 12, 2)).presetLabel, 'Custom');
    });

    test('DateRange keeps dates only, orders its ends and counts days inclusively', () {
      final r = DateRange(from: DateTime(2026, 12, 4, 15, 30), to: DateTime(2026, 12, 1, 9));
      expect(r.from, DateTime(2026, 12, 1));
      expect(r.to, DateTime(2026, 12, 4));
      expect(r.days, 4);
      expect(_r(DateTime(2026, 3, 1), DateTime(2026, 3, 31)).days, 31);
      expect(_r(DateTime(2027, 4, 1), DateTime(2028, 3, 31)).days, 366);
    });
  });

  group('formatDateRange / DateRangePill', () {
    test('year shown once when shared', () {
      expect(formatDateRange(_r(DateTime(2026, 12, 1), DateTime(2026, 12, 4))), '1 Dec – 4 Dec 2026');
      expect(formatDateRange(_r(DateTime(2026, 12, 4), DateTime(2026, 12, 4))), '4 Dec 2026');
      expect(formatDateRange(_r(DateTime(2026, 12, 28), DateTime(2027, 1, 3))), '28 Dec 2026 – 3 Jan 2027');
    });

    testWidgets('48 dp pill: range, preset name, Change; compact is 40 dp', (t) async {
      var taps = 0;
      await t.pumpWidget(_wrap(Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          DateRangePill(key: const Key('pill'), range: presetRange(DatePreset.thisMonth, _now), onTap: () => taps++),
          const SizedBox(height: 12),
          DateRangePill(key: const Key('pill-compact'), range: _r(DateTime(2026, 11, 2), DateTime(2026, 11, 9)), onTap: () => taps++, compact: true),
        ]),
      )));
      expect(find.text('1 Dec – 4 Dec 2026'), findsOneWidget);
      expect(find.text('This month'), findsOneWidget);
      expect(find.text('2 Nov – 9 Nov 2026'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Change'), findsNWidgets(2));
      expect(t.getSize(find.byKey(const Key('pill'))).height, 48);
      expect(t.getSize(find.byKey(const Key('pill-compact'))).height, 40);
      await t.tap(find.byKey(const Key('pill')));
      await t.tap(find.descendant(of: find.byKey(const Key('pill-compact')), matching: find.text('Change')));
      await t.pump(const Duration(milliseconds: 200));
      expect(taps, 2);
      expect(t.takeException(), isNull);
    });

    testWidgets('pill does not overflow at 320 dp with a long range', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(_wrap(Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          DateRangePill(range: _r(DateTime(2025, 12, 28), DateTime(2026, 12, 3)), onTap: () {}),
          DateRangePill(range: _r(DateTime(2025, 12, 28), DateTime(2026, 12, 3)), onTap: () {}, compact: true),
        ]),
      )));
      expect(t.takeException(), isNull);
    });
  });

  group('showDateRangeSheet', () {
    testWidgets('initial preset selected; tapping a preset then Apply returns that range', (t) async {
      final h = await _open(t);
      expect(find.text('Choose dates'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(t.widget<AppChip>(find.byKey(const Key('date-preset-thisMonth'))).selected, isTrue);
      expect(find.text('FY 26-27'), findsOneWidget);
      expect(find.text('Tue, 1 Dec'), findsOneWidget);
      expect(find.text('Fri, 4 Dec'), findsOneWidget);
      expect(find.text('Apply · 4 days'), findsOneWidget);

      await _tap(t, find.byKey(const Key('date-preset-last7')));
      expect(t.widget<AppChip>(find.byKey(const Key('date-preset-last7'))).selected, isTrue);
      expect(t.widget<AppChip>(find.byKey(const Key('date-preset-thisMonth'))).selected, isFalse);
      expect(find.text('Sat, 28 Nov'), findsOneWidget);
      expect(find.text('Apply · 7 days'), findsOneWidget);
      await _apply(t);
      expect(h.closed, isTrue);
      expect(h.result, presetRange(DatePreset.last7, _now));
      expect(h.result!.preset, 'last7');
    });

    testWidgets('Last month moves the calendar to that month; FY ends today', (t) async {
      final h = await _open(t);
      await _tap(t, find.byKey(const Key('date-preset-lastMonth')));
      expect(find.text('November 2026'), findsOneWidget);
      expect(_navInk(t, 'date-next-month').onTap, isNotNull);
      await _tap(t, find.byKey(const Key('date-preset-finYear')));
      expect(find.text('December 2026'), findsOneWidget);
      await _apply(t);
      expect(h.result, _r(DateTime(2026, 4, 1), DateTime(2026, 12, 4), 'finYear'));
    });

    testWidgets('two day taps in reverse order give a swapped custom range', (t) async {
      final h = await _open(t);
      await _tap(t, _day('2026-12-03'));
      expect(t.widget<AppChip>(find.byKey(const Key('date-preset-thisMonth'))).selected, isFalse);
      expect(find.text('Apply · 1 day'), findsOneWidget);
      await _tap(t, _day('2026-12-01'));
      expect(find.text('Tue, 1 Dec'), findsOneWidget);
      expect(find.text('Thu, 3 Dec'), findsOneWidget);
      expect(find.text('Apply · 3 days'), findsOneWidget);
      await _apply(t);
      expect(h.result, _r(DateTime(2026, 12, 1), DateTime(2026, 12, 3)));
      expect(h.result!.preset, isNull);
    });

    testWidgets('a third tap starts a new range', (t) async {
      final h = await _open(t);
      await _tap(t, _day('2026-12-01'));
      await _tap(t, _day('2026-12-03'));
      expect(find.text('Apply · 3 days'), findsOneWidget);
      await _tap(t, _day('2026-12-02'));
      expect(find.text('Apply · 1 day'), findsOneWidget);
      await _apply(t);
      expect(h.result, _r(DateTime(2026, 12, 2), DateTime(2026, 12, 2)));
    });

    testWidgets('future days are disabled', (t) async {
      await _open(t);
      await _tap(t, _day('2026-12-05'));
      expect(find.text('Apply · 4 days'), findsOneWidget);
      expect(t.widget<AppChip>(find.byKey(const Key('date-preset-thisMonth'))).selected, isTrue);
      final gd = t.widget<GestureDetector>(find.descendant(of: _day('2026-12-05'), matching: find.byType(GestureDetector)).first);
      expect(gd.onTap, isNull);
      final todayGd = t.widget<GestureDetector>(find.descendant(of: _day('2026-12-04'), matching: find.byType(GestureDetector)).first);
      expect(todayGd.onTap, isNotNull);
    });

    testWidgets('next month disabled on the current month; prev and swipe move back', (t) async {
      await _open(t);
      expect(_navInk(t, 'date-next-month').onTap, isNull);
      expect(_navInk(t, 'date-prev-month').onTap, isNotNull);
      await _tap(t, find.byKey(const Key('date-prev-month')));
      expect(find.text('November 2026'), findsOneWidget);
      expect(_navInk(t, 'date-next-month').onTap, isNotNull);
      await t.fling(find.byType(PageView), const Offset(300, 0), 1000);
      await t.pumpAndSettle();
      expect(find.text('October 2026'), findsOneWidget);
      await t.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await t.pumpAndSettle();
      await t.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await t.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      // Cannot swipe past the current month.
      await t.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await t.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
    });

    testWidgets('more than 1 year shows a message and disables Apply', (t) async {
      await _open(t);
      await _tap(t, _day('2026-12-04'));
      for (var i = 0; i < 13; i++) {
        await _tap(t, find.byKey(const Key('date-prev-month')));
      }
      expect(find.text('November 2025'), findsOneWidget);
      await _tap(t, _day('2025-11-01'));
      expect(find.byKey(const Key('date-too-long')), findsOneWidget);
      expect(find.textContaining('at most 1 year'), findsOneWidget);
      expect(_applyButton(t).onPressed, isNull);

      // A range of exactly 366 days is allowed.
      await _tap(t, find.byKey(const Key('date-next-month')));
      await _tap(t, _day('2025-12-04'));
      for (var i = 0; i < 12; i++) {
        await _tap(t, find.byKey(const Key('date-next-month')));
      }
      await _tap(t, _day('2026-12-04'));
      expect(find.text('Apply · 366 days'), findsOneWidget);
      expect(find.byKey(const Key('date-too-long')), findsNothing);
      expect(_applyButton(t).onPressed, isNotNull);
    });

    testWidgets('Reset goes back to the initial range and preset', (t) async {
      final h = await _open(t);
      await _tap(t, _day('2026-12-02'));
      await _tap(t, find.byKey(const Key('date-preset-lastMonth')));
      await _tap(t, find.byKey(const Key('date-reset')));
      expect(t.widget<AppChip>(find.byKey(const Key('date-preset-thisMonth'))).selected, isTrue);
      expect(find.text('December 2026'), findsOneWidget);
      await _apply(t);
      expect(h.result, presetRange(DatePreset.thisMonth, _now));
    });

    testWidgets('applyLabel replaces the button text', (t) async {
      await _open(t, applyLabel: (r) => 'Show 42 bills · ${r.days} days');
      expect(find.text('Show 42 bills · 4 days'), findsOneWidget);
    });

    testWidgets('reduce motion: month change is immediate', (t) async {
      await _open(t, reduceMotion: true);
      await t.tap(find.byKey(const Key('date-prev-month')));
      await t.pump();
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.byKey(const Key('date-day-2026-11-20')), findsOneWidget);
    });

    testWidgets('no overflow at 360×640; Apply reachable', (t) async {
      final h = await _open(t, size: const Size(360, 640));
      expect(t.takeException(), isNull);
      final apply = t.getRect(find.byKey(const Key('date-apply')));
      expect(apply.bottom, lessThanOrEqualTo(640));
      await _tap(t, find.byKey(const Key('date-preset-yesterday')));
      await _tap(t, _day('2026-12-02'));
      await _tap(t, find.byKey(const Key('date-prev-month')));
      await _tap(t, _day('2026-11-20'));
      expect(t.takeException(), isNull);
      await _apply(t);
      expect(h.result, _r(DateTime(2026, 11, 20), DateTime(2026, 12, 2)));
    });

    testWidgets('dismissing returns null', (t) async {
      final h = await _open(t);
      await t.tapAt(const Offset(200, 10));
      await t.pumpAndSettle();
      expect(h.closed, isTrue);
      expect(h.result, isNull);
    });
  });
}
