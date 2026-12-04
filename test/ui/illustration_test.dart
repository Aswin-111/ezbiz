// Stills with light code motion (no videos anywhere, owner decision).
import 'dart:io';

import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget host(Widget child, {bool reduce = false}) => MaterialApp(
      theme: buildAppTheme(),
      home: MediaQuery(data: MediaQueryData(disableAnimations: reduce), child: Scaffold(body: Center(child: child))),
    );

void main() {
  test('no clips in the bundle: no assets/anim folder or entry, no video package', () {
    expect(Directory('assets/anim').existsSync(), isFalse);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('assets/anim/'), isFalse);
    for (final pkg in ['video_player', 'chewie', 'better_player', 'media_kit', 'lottie_player']) {
      expect(RegExp(r'^\s+' + pkg + ':', multiLine: true).hasMatch(pubspec), isFalse, reason: pkg);
    }
  });

  testWidgets('missing still falls back to the icon without errors', (t) async {
    await t.pumpWidget(host(const Illustration(image: 'assets/images/missing.webp', icon: PhosphorIconsRegular.cloudSlash)));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byIcon(PhosphorIconsRegular.cloudSlash), findsOneWidget);
  });

  testWidgets('appears with a fade and slight scale-in, then settles fully visible', (t) async {
    await t.pumpWidget(host(const Illustration(icon: PhosphorIconsRegular.receipt)));
    final early = t.widget<Opacity>(find.descendant(of: find.byType(AppearIn), matching: find.byType(Opacity)).first).opacity;
    expect(early, lessThan(1));
    await t.pumpAndSettle();
    final late = t.widget<Opacity>(find.descendant(of: find.byType(AppearIn), matching: find.byType(Opacity)).first).opacity;
    expect(late, 1);
  });

  testWidgets('reduce motion: no movement, the still is shown at once', (t) async {
    await t.pumpWidget(host(const Column(mainAxisSize: MainAxisSize.min, children: [
      Illustration(icon: PhosphorIconsRegular.receipt),
      Pulse(child: Icon(PhosphorIconsRegular.printer)),
      InfoBanner(text: 'Loading the catalogue…', spinner: true),
    ]), reduce: true));
    expect(find.descendant(of: find.byType(AppearIn), matching: find.byType(Opacity)), findsNothing);
    expect(find.descendant(of: find.byType(Pulse), matching: find.byType(Transform)), findsNothing);
    final spinner = t.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator));
    expect(spinner.value, isNotNull, reason: 'a still ring, not spinning');
    await t.pumpAndSettle(); // settles: nothing repeats
  });

  testWidgets('EmptyState and InfoBanner render with missing art', (t) async {
    await t.pumpWidget(host(const Column(mainAxisSize: MainAxisSize.min, children: [
      EmptyState(title: 'Nothing here', image: 'assets/images/missing.webp'),
      InfoBanner(text: 'You are offline', icon: PhosphorIconsRegular.cloudSlash, warning: true),
    ])));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('You are offline'), findsOneWidget);
  });
}
