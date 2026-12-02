import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/billing/device_settings.dart';
import 'package:ezbiz/pages/bill_history_page.dart';
import 'package:ezbiz/pages/bill_settings_page.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bill_fixtures.dart';
import 'support/prod_data.dart';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(420, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

/// A colourful 1200×400 image (wider than any receipt).
Uint8List bigColourImage() {
  final im = img.Image(width: 1200, height: 400);
  for (final p in im) {
    p
      ..r = (p.x * 255 ~/ 1200)
      ..g = 120
      ..b = (p.y * 255 ~/ 400);
  }
  return Uint8List.fromList(img.encodePng(im));
}

/// Lets real async work (file I/O, image processing) finish, polling until
/// [done] holds instead of guessing a fixed delay.
Future<void> settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump();
  }
  await t.pumpAndSettle();
  expect(done(), isTrue, reason: 'timed out waiting');
}

void main() {
  late Directory tmp;
  setUp(() async {
    SharedPreferences.setMockInitialValues({'comp_code': 'C001', 'user_id': 'U1'});
    tmp = await Directory.systemTemp.createTemp('ezbiz_logo');
  });
  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('bill history and reprint', () {
    final rows = wire([
      {...billR(), '_id': 'a1', 'status': 'N'},
      {...billC(), '_id': 'b2', 'status': 'Y', 'trx_total': 100},
      {...billN(), '_id': 'c3', 'status': 'C', 'trx_total': '17.5'},
    ]) as List;

    Future<http.Response> server(http.Request r) async {
      if (r.url.path.endsWith('/bill-reports')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode({'pagination': {'page': 1, 'totalPages': 1, 'total': 3}, 'data': rows})),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (r.url.path.endsWith('/bills/a1')) {
        return http.Response.bytes(utf8.encode(jsonEncode({'bill': billR(), 'items': billItems()})), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response('{}', 404);
    }

    testWidgets('status labels, no edit/delete; detail shares any number of times', (t) async {
      tall(t);
      final shared = <String>[];
      await t.pumpWidget(MaterialApp(
        home: BillHistoryPage(api: mockApi(server), sharer: (pdf, name) async => shared.add('$name:${pdf.length}')),
      ));
      await t.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('In billing software'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('₹17.50'), findsOneWidget);
      for (final icon in [Icons.edit, Icons.edit_outlined, Icons.delete, Icons.delete_outline]) {
        expect(find.byIcon(icon), findsNothing);
      }
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Delete'), findsNothing);

      await t.tap(find.text('S-001/26-27'));
      await t.pumpAndSettle();
      expect(find.byType(BillViewPage), findsOneWidget);
      expect(find.text('TAX INVOICE'), findsOneWidget);
      expect(find.textContaining('Duplicate'), findsNothing);
      for (var i = 0; i < 3; i++) {
        await t.runAsync(() async {
          await t.tap(find.byKey(const Key('bill-share')));
          await Future<void>.delayed(const Duration(milliseconds: 500));
        });
        await t.pumpAndSettle();
      }
      expect(shared, hasLength(3));
      expect(shared.every((s) => s.startsWith('Bill_S-001_26-27.pdf:')), isTrue);
      expect(find.byIcon(Icons.edit), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);
    });

    test('labels', () {
      expect([billStatusLabel('N'), billStatusLabel('y'), billStatusLabel('C')], ['Saved', 'In billing software', 'Cancelled']);
    });
  });

  group('logo and paper width', () {
    testWidgets('pick → scaled black-and-white PNG stored → in BillDocument; remove works; paper width saved', (t) async {
      tall(t);
      final settings = DeviceBillSettings(documentsDir: () async => tmp);
      await t.pumpWidget(MaterialApp(home: BillSettingsPage(settings: settings, pickImage: () async => bigColourImage())));
      await settle(t, () => find.byKey(const Key('no-logo')).evaluate().isNotEmpty);

      await t.tap(find.byKey(const Key('pick-logo')));
      await settle(t, () => find.byKey(const Key('logo-preview')).evaluate().isNotEmpty);

      final stored = (await t.runAsync(() => settings.logo()))!;
      final decoded = img.decodePng(stored)!;
      expect(decoded.width, lessThanOrEqualTo(paperDots(80)));
      expect(decoded.height, lessThanOrEqualTo(paperDots(80) ~/ 3));
      final colours = {for (final p in decoded) '${p.r},${p.g},${p.b}'};
      expect(colours.difference({'0,0,0', '255,255,255'}), isEmpty, reason: 'black and white only');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kBillLogoPathKey), startsWith(tmp.path));

      final doc = buildBillDocument(billR(), billItems(), logo: stored);
      expect(doc.blocks.first, isA<LogoBlock>());

      await t.tap(find.text('58 mm'));
      await settle(t, () => prefs.getInt(kBillPaperMmKey) == 58);
      expect(await t.runAsync(() => settings.paperMm()), 58);

      await t.tap(find.byKey(const Key('remove-logo')));
      await settle(t, () => find.byKey(const Key('no-logo')).evaluate().isNotEmpty);
      expect(await t.runAsync(() => settings.logo()), isNull);
      expect(prefs.getString(kBillLogoPathKey), isNull);
    });

    test('a file that is not an image is refused', () async {
      final settings = DeviceBillSettings(documentsDir: () async => tmp);
      expect(await settings.saveLogo(Uint8List.fromList(utf8.encode('not an image'))), isNull);
      expect(await settings.logo(), isNull);
    });
  });
}
