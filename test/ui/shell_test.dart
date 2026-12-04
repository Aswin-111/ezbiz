// §4 BottomNav, AppBottomSheet / showAppSheet, EmptyState, SkeletonList,
// AppSnackbar, ScreenHeader.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: child),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
    );

Finder _amberDot() => find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == AppColors.amber500 && (w.decoration! as BoxDecoration).shape == BoxShape.circle);

void main() {
  group('BottomNav', () {
    testWidgets('4 items, icons only, tooltips and semantic labels, tap → index', (t) async {
      final h = t.ensureSemantics();
      var index = 0;
      await t.pumpWidget(_wrap(StatefulBuilder(
        builder: (context, setState) => Align(
          alignment: Alignment.bottomCenter,
          child: Padding(padding: const EdgeInsets.all(16), child: BottomNav(items: BottomNav.defaultItems, index: index, onTap: (i) => setState(() => index = i))),
        ),
      )));
      const labels = ['Home', 'Customers', 'History', 'Insights'];
      expect(BottomNav.defaultItems, hasLength(4));
      for (final l in labels) {
        expect(find.text(l), findsNothing, reason: 'no visible label "$l"');
        expect(find.byTooltip(l), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(l)), findsWidgets);
      }
      expect(find.descendant(of: find.byType(BottomNav), matching: find.byType(Text)), findsNothing);
      // Equal widths.
      final widths = [for (final k in ['nav-home', 'nav-customers', 'nav-history', 'nav-insights']) t.getSize(find.byKey(Key(k))).width];
      expect(widths.toSet(), hasLength(1));

      expect(_amberDot(), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('nav-home')), matching: _amberDot()), findsOneWidget);

      await t.tap(find.byKey(const Key('nav-history')));
      await t.pumpAndSettle();
      expect(index, 2);
      expect(_amberDot(), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('nav-history')), matching: _amberDot()), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.receipt), findsOneWidget);
      expect(find.byIcon(PhosphorIconsRegular.house), findsOneWidget);
      h.dispose();
    });
  });

  group('AppBottomSheet', () {
    testWidgets('showAppSheet shows the grabber and content, scrim dismisses', (t) async {
      await t.pumpWidget(_wrap(Builder(
        builder: (context) => Center(
          child: TextButton(onPressed: () => showAppSheet<void>(context, builder: (_) => const Text('Sheet body')), child: const Text('open')),
        ),
      )));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byType(AppBottomSheet), findsOneWidget);
      expect(find.text('Sheet body'), findsOneWidget);
      final grabber = find.descendant(
        of: find.byType(AppBottomSheet),
        matching: find.byWidgetPredicate((w) => w is Container && w.constraints == const BoxConstraints.tightFor(width: 40, height: 5)),
      );
      expect(grabber, findsOneWidget);

      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      expect(find.text('Sheet body'), findsNothing);
    });
  });

  group('EmptyState', () {
    testWidgets('title, body and action', (t) async {
      var taps = 0;
      await t.pumpWidget(_wrap(Center(child: EmptyState(title: 'No bills yet', body: 'Bills you save show up here.', icon: PhosphorIconsRegular.receipt, actionLabel: 'New bill', onAction: () => taps++))));
      expect(find.text('No bills yet'), findsOneWidget);
      expect(find.text('Bills you save show up here.'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsRegular.receipt), findsOneWidget);
      await t.tap(find.text('New bill'));
      await t.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('a missing image asset falls back to the icon without throwing', (t) async {
      await t.pumpWidget(_wrap(const Center(child: EmptyState(title: 'Nothing found', image: 'assets/images/does_not_exist.png', icon: PhosphorIconsRegular.package))));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byIcon(PhosphorIconsRegular.package), findsOneWidget);
      expect(find.text('Nothing found'), findsOneWidget);
    });
  });

  group('SkeletonList', () {
    testWidgets('renders rows and keeps shimmering', (t) async {
      final h = t.ensureSemantics();
      await t.pumpWidget(_wrap(const SkeletonList(count: 4)));
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      final first = t.widget<Opacity>(find.byType(Opacity).first).opacity;
      await t.pump(const Duration(milliseconds: 300));
      final later = t.widget<Opacity>(find.byType(Opacity).first).opacity;
      expect(later, isNot(first));
      expect(t.binding.hasScheduledFrame, isTrue);
      h.dispose();
    });

    testWidgets('under reduce motion it does not animate (pumpAndSettle completes)', (t) async {
      await t.pumpWidget(_wrap(const SkeletonList(count: 4), reduceMotion: true));
      await t.pumpAndSettle();
      expect(t.widget<Opacity>(find.byType(Opacity).first).opacity, 0.8);
    });

    testWidgets('switching reduce motion on stops the animation', (t) async {
      await t.pumpWidget(_wrap(const SkeletonList()));
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(_wrap(const SkeletonList(), reduceMotion: true));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('showAppSnackbar shows a floating message with icon', (t) async {
    await t.pumpWidget(_wrap(Builder(
      builder: (context) => Center(child: TextButton(onPressed: () => showAppSnackbar(context, 'Bill saved', icon: PhosphorIconsRegular.checkCircle), child: const Text('go'))),
    )));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Bill saved'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.checkCircle), findsOneWidget);
    expect(t.widget<SnackBar>(find.byType(SnackBar)).duration, const Duration(seconds: 3));
    await t.pumpAndSettle(const Duration(seconds: 4));
    expect(find.text('Bill saved'), findsNothing);
  });

  testWidgets('ScreenHeader: back button tooltip "Back", overline, title, trailing', (t) async {
    var backs = 0;
    await t.pumpWidget(_wrap(ScreenHeader(overline: 'Bill', title: 'B-1024', onBack: () => backs++, trailing: const Text('trail'))));
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('BILL'), findsOneWidget);
    expect(find.text('B-1024'), findsOneWidget);
    expect(find.text('trail'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(backs, 1);

    await t.pumpWidget(_wrap(const ScreenHeader(title: 'Settings')));
    expect(find.byTooltip('Back'), findsNothing);
  });
}
