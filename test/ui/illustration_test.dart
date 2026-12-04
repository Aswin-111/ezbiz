import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget host(Widget child, {bool reduce = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: MediaQuery(data: MediaQueryData(disableAnimations: reduce), child: Scaffold(body: Center(child: child))),
    );

Iterable<String> assetNames(WidgetTester t) =>
    t.widgetList<Image>(find.byType(Image)).map((i) => i.image).whereType<AssetImage>().map((a) => a.assetName);

void main() {
  test('poster name of a clip', () {
    expect(AppArt.posterOf('assets/anim/empty_cart.webp'), 'assets/anim/empty_cart_poster.png');
  });

  testWidgets('missing clip and image fall back to the icon without errors', (t) async {
    await t.pumpWidget(host(const Illustration(anim: 'assets/anim/missing.webp', image: 'assets/images/missing.webp', icon: PhosphorIconsRegular.cloudSlash)));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byIcon(PhosphorIconsRegular.cloudSlash), findsOneWidget);
  });

  testWidgets('motion allowed: the clip is asked for first', (t) async {
    await t.pumpWidget(host(const Illustration(anim: 'assets/anim/x.webp', image: 'assets/images/x.webp')));
    expect(assetNames(t).first, 'assets/anim/x.webp');
  });

  testWidgets('reduce motion: only the poster, never the clip', (t) async {
    await t.pumpWidget(host(const Illustration(anim: 'assets/anim/x.webp', image: 'assets/images/x.webp'), reduce: true));
    expect(assetNames(t).first, 'assets/anim/x_poster.png');
    expect(assetNames(t), isNot(contains('assets/anim/x.webp')));
  });

  testWidgets('EmptyState and InfoBanner render with missing art', (t) async {
    await t.pumpWidget(host(const Column(mainAxisSize: MainAxisSize.min, children: [
      EmptyState(title: 'Nothing here', anim: 'assets/anim/missing.webp', image: 'assets/images/missing.webp'),
      InfoBanner(text: 'Loading the catalogue…', anim: 'assets/anim/missing.webp'),
    ])));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Loading the catalogue…'), findsOneWidget);
  });
}
