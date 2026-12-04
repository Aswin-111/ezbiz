// §4 AppButton (variants, sizes, disabled, loading, trailing pill) and
// SquareIconButton.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget _wrap(Widget child) => MaterialApp(theme: buildAppTheme(), home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: child)));

void main() {
  testWidgets('every variant and size renders its label and taps', (t) async {
    for (final v in AppButtonVariant.values) {
      for (final s in AppButtonSize.values) {
        var taps = 0;
        await t.pumpWidget(_wrap(Column(children: [AppButton(label: 'Save ${v.name}', variant: v, size: s, icon: PhosphorIconsRegular.check, onPressed: () => taps++)])));
        expect(find.text('Save ${v.name}'), findsOneWidget);
        expect(t.getSize(find.byType(AppButton)).height, s == AppButtonSize.lg ? 56 : 48);
        await t.tap(find.byType(AppButton));
        await t.pumpAndSettle();
        expect(taps, 1, reason: '${v.name}/${s.name}');
      }
    }
  });

  testWidgets('disabled (onPressed null) does not react and is marked disabled', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(_wrap(const Column(children: [AppButton(label: 'Save', onPressed: null)])));
    await t.tap(find.byType(AppButton), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(
      t.getSemantics(find.byType(AppButton)),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, label: 'Save'),
    );
    h.dispose();
  });

  testWidgets('loading shows a spinner, keeps the width and ignores taps', (t) async {
    var taps = 0;
    Widget build(bool loading) => _wrap(Row(children: [
          AppButton(label: 'Save bill now', expand: false, loading: loading, onPressed: () => taps++),
        ]));

    await t.pumpWidget(build(false));
    final normal = t.getSize(find.byType(AppButton));
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await t.pumpWidget(build(true));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.getSize(find.byType(AppButton)), normal);
    await t.tap(find.byType(AppButton), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 200));
    expect(taps, 0);
  });

  testWidgets('loading keeps the full width when expanded', (t) async {
    await t.pumpWidget(_wrap(Column(children: [AppButton(label: 'Save', onPressed: () {})])));
    final normal = t.getSize(find.byType(AppButton));
    await t.pumpWidget(_wrap(Column(children: [AppButton(label: 'Save', loading: true, onPressed: () {})])));
    expect(t.getSize(find.byType(AppButton)), normal);
  });

  testWidgets('expand: false hugs its content', (t) async {
    await t.pumpWidget(_wrap(Column(children: [AppButton(label: 'Retry', expand: false, onPressed: () {})])));
    expect(t.getSize(find.byType(AppButton)).width, lessThan(200));
  });

  testWidgets('trailing amount pill text is shown', (t) async {
    var taps = 0;
    await t.pumpWidget(_wrap(Column(children: [
      AppButton(label: 'Save bill', trailing: '₹200.01', trailingIcon: PhosphorIconsBold.arrowRight, onPressed: () => taps++),
    ])));
    expect(find.text('Save bill'), findsOneWidget);
    expect(find.text('₹200.01'), findsOneWidget);
    await t.tap(find.text('₹200.01'));
    await t.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('SquareIconButton: tooltip, semantics and tap', (t) async {
    final h = t.ensureSemantics();
    var taps = 0;
    await t.pumpWidget(_wrap(Center(child: SquareIconButton(icon: PhosphorIconsRegular.bell, tooltip: 'Notifications', badge: true, onPressed: () => taps++))));
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Notifications')), findsWidgets);
    await t.tap(find.byType(SquareIconButton));
    await t.pumpAndSettle();
    expect(taps, 1);
    expect(t.getSize(find.byType(SquareIconButton)), const Size(44, 44));
    h.dispose();
  });
}
