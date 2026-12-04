// §4 MonogramTile, BrandLogo, AppCard, SectionHeader, Pressable.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: Center(child: child)),
      builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
    );

void main() {
  group('monogramOf', () {
    test('first letters of the first two words', () {
      expect(monogramOf('DOLO 650'), 'DO');
      expect(monogramOf('Paracetamol tablets'), 'PT');
      expect(monogramOf('rice'), 'RI');
      expect(monogramOf('  sugar   loose '), 'SL');
      expect(monogramOf('X'), 'X');
    });

    test('leading digits are skipped when the name has letters', () {
      expect(monogramOf('3 PLY SURGICAL MASK'), 'PS');
      expect(monogramOf('500ML WATER'), 'MW');
    });

    test('digits are used only when there are no letters', () {
      expect(monogramOf('2020'), '20');
      expect(monogramOf('7'), '7');
      expect(monogramOf('12 34'), '12');
      expect(monogramOf('---'), '?');
    });

    test('always at most two characters', () {
      for (final n in ['A', 'AB', 'ABC DEF GHI', '3 PLY SURGICAL MASK', '2020', 'ഉപ്പ് പൊടി']) {
        expect(monogramOf(n).length, inInclusiveRange(1, 2), reason: n);
      }
    });
  });

  group('monogramTint', () {
    test('same name gives the same tint', () {
      for (final n in ['DOLO 650', 'CASH', 'SUGAR', '3 PLY SURGICAL MASK']) {
        expect(monogramTint(n), monogramTint(n));
        expect(monogramTint(n), monogramTint(' ${n.toLowerCase()} '), reason: 'case and padding do not matter');
      }
    });

    test('stable across runs (custom hash, not String.hashCode)', () {
      expect(monogramTint('3 PLY SURGICAL MASK'), MonoTint.teal);
      expect(monogramTint('RICE'), MonoTint.amber);
      expect(monogramTint('SUGAR'), MonoTint.sand);
      expect(monogramTint('DOLO 650'), MonoTint.mint);
    });
  });

  testWidgets('MonogramTile shows the two letters and is excluded from semantics', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(_wrap(const MonogramTile('3 PLY SURGICAL MASK')));
    expect(find.text('PS'), findsOneWidget);
    expect(find.bySemanticsLabel('PS'), findsNothing);
    expect(t.getSize(find.byType(MonogramTile)), const Size(48, 48));
    h.dispose();
  });

  testWidgets('BrandLogo renders an Image labelled EzBiz', (t) async {
    await t.pumpWidget(_wrap(const BrandLogo(size: 64)));
    final img = t.widget<Image>(find.byType(Image));
    expect(img.semanticLabel, 'EzBiz');
    expect(img.width, 64);
    expect(t.getSize(find.byType(BrandLogo)), const Size(64, 64));
  });

  testWidgets('AppCard: tap callback and raised shadow', (t) async {
    var taps = 0;
    await t.pumpWidget(_wrap(AppCard(raised: true, onTap: () => taps++, child: const Text('card'))));
    await t.tap(find.text('card'));
    await t.pumpAndSettle();
    expect(taps, 1);
    final box = t.widget<Container>(find.ancestor(of: find.text('card'), matching: find.byType(Container)).first);
    expect((box.decoration! as BoxDecoration).boxShadow, AppShadows.raised);
  });

  testWidgets('SectionHeader: title and trailing link tap', (t) async {
    var taps = 0;
    await t.pumpWidget(_wrap(SectionHeader('Recent bills', action: 'See all', onAction: () => taps++)));
    expect(find.text('Recent bills'), findsOneWidget);
    await t.tap(find.text('See all'));
    expect(taps, 1);
  });

  testWidgets('Pressable scales on press, but not under reduce motion', (t) async {
    for (final reduce in [false, true]) {
      await t.pumpWidget(_wrap(Pressable(onTap: () {}, child: const SizedBox(width: 80, height: 40, child: Text('press'))), reduceMotion: reduce));
      final g = await t.startGesture(t.getCenter(find.text('press')));
      await t.pumpAndSettle();
      expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, reduce ? 1.0 : AppMotion.pressScale, reason: 'reduce=$reduce');
      await g.up();
      await t.pumpAndSettle();
      expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
    }
  });
}
