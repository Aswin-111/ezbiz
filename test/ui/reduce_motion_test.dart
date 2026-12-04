// §3.5 reduce motion: with MediaQueryData.disableAnimations every animated
// component settles at once (no looping shimmer, no count-up, no roll).
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

void main() {
  testWidgets('animated components settle with disableAnimations', (t) async {
    Widget page(int qty, int tab) => MediaQuery(
          data: const MediaQueryData(disableAnimations: true, size: Size(400, 1400)),
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: ListView(padding: const EdgeInsets.all(20), children: [
                const SkeletonList(count: 2),
                AddButton(qty: qty, onAdd: () {}, onMinus: () {}, onPlus: () {}),
                QtyStepper(qty: qty, big: true, onMinus: () {}, onPlus: () {}),
                SegmentedTabs(labels: const ['Day', 'Week'], index: tab, onChanged: (_) {}),
                const WeekColumns(values: [1, 2, 3, 4, 5, 6, 7], labels: ['M', 'T', 'W', 'T', 'F', 'S', 'S'], highlight: 6),
                CartBar(lines: qty, units: qty, total: qty * 10.0, onAction: () {}),
                AppButton(label: 'Go', icon: PhosphorIconsRegular.check, onPressed: () {}),
              ]),
            ),
          ),
        );

    await t.pumpWidget(page(0, 0));
    await t.pumpAndSettle();
    await t.pumpWidget(page(2, 1));
    // One frame is enough: nothing is mid-animation.
    await t.pump();
    expect(find.byType(QtyStepper), findsNWidgets(2), reason: 'add button swapped at once');
    expect(find.byTooltip('Add item'), findsNothing);
    expect(find.text('0'), findsNothing, reason: 'no rolling number left over');
    final thumb = t.getRect(find.descendant(of: find.byType(AnimatedPositioned), matching: find.byType(Container)));
    expect(thumb.contains(t.getCenter(find.text('Week'))), isTrue, reason: 'tab thumb jumped');
    final bar = find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).gradient is LinearGradient && ((w.decoration! as BoxDecoration).gradient! as LinearGradient).colors.first == AppColors.amber400 && w.constraints?.maxHeight == 92);
    expect(bar, findsOneWidget, reason: 'week columns at full height');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    // Pressing does not scale.
    final g = await t.startGesture(t.getCenter(find.text('Go')));
    await t.pump(const Duration(milliseconds: 150));
    final scale = t.widget<AnimatedScale>(find.ancestor(of: find.text('Go'), matching: find.byType(AnimatedScale)).first).scale;
    expect(scale, 1.0);
    await g.up();
    await t.pumpAndSettle();
  });
}
