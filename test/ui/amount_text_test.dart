// §3.3 AmountText: ₹ small, whole rupees full size, .paise small; Indian
// grouping; screen readers hear the plain formatted amount.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(theme: buildAppTheme(), home: Scaffold(body: Center(child: child)));

List<TextSpan> _spans(WidgetTester t) {
  final text = t.widget<Text>(find.byType(Text).first);
  return (text.textSpan! as TextSpan).children!.cast<TextSpan>();
}

void main() {
  testWidgets('renders ₹, grouped whole rupees and .paise as separate spans', (t) async {
    await t.pumpWidget(_wrap(const AmountText(214890.5, size: 40)));
    final spans = _spans(t);
    expect(spans.map((s) => s.text), ['₹', '2,14,890', '.50']);
    // ₹ and paise at ~55 % size, whole rupees full size.
    expect(spans[0].style!.fontSize, closeTo(22, 0.01));
    expect(spans[1].style!.fontSize, 40);
    expect(spans[2].style!.fontSize, closeTo(22, 0.01));
    // ₹ and paise in softer solid inks (opacity would fail WCAG 4.5:1).
    expect(spans[0].style!.color, AppColors.ink700);
    expect(spans[1].style!.color, AppColors.ink900);
    expect(spans[2].style!.color, AppColors.ink500);
    // Tabular figures on the number.
    expect(spans[1].style!.fontFeatures, contains(const FontFeature.tabularFigures()));
    expect(find.text('₹2,14,890.50'), findsOneWidget);
  });

  testWidgets('semantics label equals formatRupees', (t) async {
    final h = t.ensureSemantics();
    for (final v in [0, 200.01, 214890.5, -1500.5]) {
      await t.pumpWidget(_wrap(AmountText(v)));
      expect(find.bySemanticsLabel(formatRupees(v)), findsOneWidget, reason: '$v');
    }
    h.dispose();
  });

  testWidgets('negative amounts lead with −₹', (t) async {
    await t.pumpWidget(_wrap(const AmountText(-1500.5)));
    expect(_spans(t).map((s) => s.text), ['−₹', '1,500', '.50']);
  });

  testWidgets('custom symbol and paise colours are applied', (t) async {
    await t.pumpWidget(_wrap(const AmountText(10.25, color: Colors.white, symbolColor: AppColors.amber400, paiseColor: Color(0xB8FFFFFF))));
    final spans = _spans(t);
    expect(spans[0].style!.color, AppColors.amber400);
    expect(spans[2].style!.color, const Color(0xB8FFFFFF));
  });

  testWidgets('white amounts (on teal) default to 95 % / 90 % white', (t) async {
    await t.pumpWidget(_wrap(const AmountText(10.25, color: Colors.white)));
    final spans = _spans(t);
    expect(spans[0].style!.color, const Color(0xF2FFFFFF));
    expect(spans[2].style!.color, const Color(0xE6FFFFFF));
  });

  testWidgets('compact form for KPIs', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(_wrap(const AmountText(482000, compact: true)));
    expect(_spans(t).map((s) => s.text), ['₹', '4.82L']);
    expect(find.bySemanticsLabel('₹4.82L'), findsOneWidget);

    await t.pumpWidget(_wrap(const AmountText(-31400, compact: true)));
    expect(_spans(t).map((s) => s.text), ['−₹', '31.4k']);
    h.dispose();
  });

  testWidgets('paise hidden when showPaise is false', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(_wrap(const AmountText(214890.5, showPaise: false)));
    expect(_spans(t).map((s) => s.text), ['₹', '2,14,890']);
    // Screen readers still hear the exact amount.
    expect(find.bySemanticsLabel('₹2,14,890.50'), findsOneWidget);
    h.dispose();
  });
}
