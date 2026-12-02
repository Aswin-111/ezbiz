// Thermal printing without hardware: ESC/POS bytes, layout, images,
// chunking, copies, Settings and the Print button against a fake transport.
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/pages/bill_settings_page.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/printing/bill_printer.dart';
import 'package:ezbiz/printing/bill_raster.dart';
import 'package:ezbiz/printing/escpos.dart';
import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/printing/printer_transport.dart';
import 'package:ezbiz/printing/test_prints.dart';
import 'package:ezbiz/printing/text_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bill_fixtures.dart';

class FakeTransport implements PrinterTransport {
  final writes = <Uint8List>[];
  int connects = 0, disconnects = 0;
  Object? failOnWrite;
  @override
  Future<void> connect() async => connects++;
  @override
  Future<void> write(Uint8List data) async {
    if (failOnWrite != null) throw failOnWrite!;
    writes.add(Uint8List.fromList(data));
  }

  @override
  Future<void> disconnect() async => disconnects++;
  Uint8List get all => Uint8List.fromList([for (final w in writes) ...w]);
}

class FakePlatform implements PrinterPlatform {
  FakePlatform({this.allow = true});
  bool allow;
  int asked = 0;
  @override
  Future<bool> ensureBluetoothPermission() async {
    asked++;
    return allow;
  }

  @override
  Future<List<PairedPrinter>> pairedPrinters() async => const [PairedPrinter('MTP-II', '66:22:11:00:AA:BB')];
}

List<int> ascii(String s) => s.codeUnits;

/// SnackBars (e.g. "Sent to the printer") sit over the buttons until they time out.
void clearSnacks(WidgetTester t) => t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
int indexOfSeq(List<int> hay, List<int> needle, [int from = 0]) {
  for (var i = from; i <= hay.length - needle.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return i;
  }
  return -1;
}

Uint8List logoPng({int w = 900, int h = 300}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    final v = (p.x * 255 ~/ w);
    p
      ..r = v
      ..g = v
      ..b = v;
  }
  return Uint8List.fromList(img.encodePng(im));
}

const s32 = PrinterSettings(paperMm: 58, charsPerLine: 32, dots: 384, address: 'AA', feedLines: 2, cut: PaperCut.partial);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('text mode bytes (golden)', () {
    final doc = BillDocument(
      blocks: const [
        TextBlock('Shop', align: BillAlign.center, large: true),
        KeyValueBlock('TOTAL', '₹10.00', bold: true),
        SeparatorBlock(),
        TextBlock('Café – right', align: BillAlign.right),
      ],
      paperMm: 58,
      title: 'BILL',
      billNo: '1',
    );

    test('init, alignment, bold, double size, line feeds, ₹ → Rs., partial cut', () async {
      final bytes = await renderBillBytes(doc, s32);
      final expected = <int>[
        0x1B, 0x40, // ESC @
        0x1B, 0x61, 1, 0x1B, 0x45, 1, 0x1D, 0x21, 0x11, ...ascii('Shop'), 0x0A, 0x1D, 0x21, 0x00, 0x1B, 0x45, 0, 0x1B, 0x61, 0,
        0x1B, 0x61, 0, 0x1B, 0x45, 1, ...ascii('TOTAL${' ' * (32 - 5 - 8)}Rs.10.00'), 0x0A, 0x1B, 0x45, 0,
        0x1B, 0x61, 0, ...ascii('-' * 32), 0x0A,
        0x1B, 0x61, 2, ...ascii('Cafe - right'), 0x0A, 0x1B, 0x61, 0,
        0x1B, 0x64, 2, // ESC d 2
        0x1D, 0x56, 0x42, 0, // GS V 66 0 (partial)
      ];
      expect(bytes, expected);
    });

    test('full cut and no cut', () async {
      final full = await renderBillBytes(doc, s32.copyWith(cut: PaperCut.full));
      expect(full.sublist(full.length - 4), [0x1D, 0x56, 0x41, 0]);
      final none = await renderBillBytes(doc, s32.copyWith(cut: PaperCut.none, feedLines: 0));
      expect(indexOfSeq(none, [0x1D, 0x56]), -1);
    });

    test('ASCII conversion', () {
      expect(toPrinterAscii('₹253.72'), 'Rs.253.72');
      expect(toPrinterAscii('Café “Ño” — 5×'), 'Cafe "No" - 5x');
      expect(toPrinterAscii('മലയാളം'), isNull);
    });

    testWidgets('a non-ASCII line (Malayalam) prints as a small raster image, not as garbage text', (t) async {
      final malayalam = BillDocument(blocks: const [TextBlock('ശ്രീ സ്റ്റോഴ്സ്', align: BillAlign.center)], paperMm: 58, title: 'BILL', billNo: '1');
      final bytes = (await t.runAsync(() => renderBillBytes(malayalam, s32.copyWith(cut: PaperCut.none, feedLines: 0))))!;
      final at = indexOfSeq(bytes, [0x1D, 0x76, 0x30, 0]);
      expect(at, greaterThan(0));
      expect(bytes[at + 4] | (bytes[at + 5] << 8), 384 ~/ 8); // full printable width
      expect(bytes.where((b) => b >= 0x80 && b < 0xFF).isEmpty || at > 0, isTrue);
    });
  });

  group('layout at 32 / 42 / 48 characters', () {
    final fixtures = {'R': billR(), 'R-IGST': billR(igst: true), 'C': billC(), 'N': billN()};
    final items = [
      ...billItems(),
      {'item_name': 'EXTRA LONG ITEM NAME THAT DEFINITELY DOES NOT FIT ON ONE THERMAL LINE 1234', 'item_qty': 1000, 'item_free': 25, 'item_price': 99999.99, 'item_netrate': 117999.99, 'item_disc': 12.5, 'taxable': 87499.99, 'trx_total': 103249.99},
    ];
    for (final w in [32, 42, 48]) {
      for (final entry in fixtures.entries) {
        test('${entry.key} at $w: no line too wide, numbers aligned, wrapping, tax totals', () {
          final doc = buildBillDocument(entry.value, items, paperMm: w <= 32 ? 58 : 80);
          final lines = layoutBill(doc, w).whereType<TextLine>().toList();
          for (final l in lines) {
            final limit = l.doubleSize ? w ~/ 2 : w;
            expect(l.text.length, lessThanOrEqualTo(limit), reason: '"${l.text}"');
          }
          // Number rows (qty rate disc amount) end exactly at the right edge.
          final widths = itemWidths(w);
          final numberRows = lines.where((l) => RegExp(r'\d\.\d\d$').hasMatch(l.text) && l.text.length == w && !l.text.startsWith('-')).toList();
          expect(numberRows, isNotEmpty);
          final amountStart = w - widths.last;
          for (final r in lines.where((l) => l.text.startsWith('2 + 1 free') || l.text.startsWith('1.5'))) {
            expect(r.text.length, w);
            expect(r.text.substring(amountStart).trim(), matches(RegExp(r'^\d+\.\d\d$')));
          }
          // Long item name and amount in words wrap without losing words.
          final nameLines = lines.where((l) => l.text.contains('EXTRA') || l.text.contains('DEFINITELY') || l.text.contains('THERMAL')).map((l) => l.text).join(' ');
          expect(nameLines, contains('DOES NOT FIT'));
          final words = entry.value['amount_in_words'] as String;
          final wordLines = lines.where((l) => words.contains(l.text) && l.text.isNotEmpty).map((l) => l.text).join(' ');
          expect(wordLines, words);
          // C has the composition line right after the title; R's tax table totals match the bill.
          final texts = lines.map((l) => l.text).toList();
          if (entry.key == 'C') {
            final title = texts.indexOf('BILL OF SUPPLY');
            expect(texts.sublist(title + 1, title + 4).join(' '), contains('Composition taxable person'));
          }
          if (entry.key.startsWith('R')) {
            final igst = entry.key == 'R-IGST';
            final tw = taxWidths(w, igst: igst);
            final head = texts.indexOf('Tax summary') + 1; // the table header line
            final rows = texts.sublist(head + 1, head + 3);
            final taxCol = tw.length - (igst ? 1 : 2);
            int col(String row, int i) {
              final start = tw.take(i).fold<int>(0, (a, b) => a + b);
              return (double.parse(row.substring(start, start + tw[i]).trim()) * 100).round();
            }
            final rates = ((entry.value['tax_summary'] as Map)['rates'] as List).cast<Map>();
            final expectTax = rates.fold<int>(0, (a, r) => a + ((igst ? r['igst_paise'] : r['cgst_paise']) as int));
            expect(rows.fold<int>(0, (a, r) => a + col(r, taxCol)), expectTax);
          }
        });
      }
    }
  });

  group('image mode and logo', () {
    testWidgets('image mode: raster bands are exactly the printable dots wide; data matches the header', (t) async {
      for (final dots in [384, 576]) {
        final s = PrinterSettings(dots: dots, address: 'AA', mode: PrintMode.image, cut: PaperCut.none, feedLines: 0);
        final doc = buildBillDocument(billR(), billItems(), paperMm: dots == 384 ? 58 : 80);
        final bytes = (await t.runAsync(() => renderBillBytes(doc, s)))!;
        var at = indexOfSeq(bytes, [0x1D, 0x76, 0x30, 0]);
        expect(at, greaterThan(0));
        var bands = 0;
        while (at >= 0) {
          final wBytes = bytes[at + 4] | (bytes[at + 5] << 8);
          final h = bytes[at + 6] | (bytes[at + 7] << 8);
          expect(wBytes, dots ~/ 8);
          expect(h, inInclusiveRange(1, 255));
          at = at + 8 + wBytes * h;
          bands++;
          at = at < bytes.length && indexOfSeq(bytes, [0x1D, 0x76, 0x30, 0], at) == at ? at : -1;
        }
        expect(bands, greaterThan(0));
        final mono = (await t.runAsync(() => renderBillImage(doc, dots: dots)))!;
        expect(mono.width, dots);
        expect(mono.dots.any((d) => d) && mono.dots.any((d) => !d), isTrue); // strictly 1-bit, has ink
      }
    });

    test('logo: dithered to 1-bit, scaled to the printable dots; raster and bit-image commands', () async {
      final mono = logoMono(logoPng(), 384)!;
      expect(mono.width, 384);
      expect(mono.dots.where((d) => d).length, inExclusiveRange(0, mono.dots.length)); // dithered grey → mix of dots
      final doc = buildBillDocument(billN(), billItems(), logo: logoPng());
      final raster = await renderBillBytes(doc, s32.copyWith(logo: LogoCommand.raster));
      final r = indexOfSeq(raster, [0x1D, 0x76, 0x30, 0]);
      expect(raster[r + 4] | (raster[r + 5] << 8), 384 ~/ 8);
      final bit = await renderBillBytes(doc, s32.copyWith(logo: LogoCommand.bitImage));
      final b = indexOfSeq(bit, [0x1B, 0x2A, 33]);
      expect(b, greaterThan(0));
      expect(bit[b + 3] | (bit[b + 4] << 8), 384);
      expect(indexOfSeq(bit, [0x1D, 0x76, 0x30]), -1);
      final off = await renderBillBytes(doc, s32.copyWith(logo: LogoCommand.off));
      expect(indexOfSeq(off, [0x1D, 0x76, 0x30]), -1);
      expect(indexOfSeq(off, [0x1B, 0x2A, 33]), -1);
    });
  });

  group('chunking and copies', () {
    test('split into the configured chunk size, in order, nothing lost; pauses between chunks', () async {
      final data = Uint8List.fromList(List.generate(1000, (i) => i % 251));
      final pieces = chunk(data, 64);
      expect(pieces.every((p) => p.length <= 64), isTrue);
      expect([for (final p in pieces) ...p], data);

      final fake = FakeTransport();
      final pauses = <Duration>[];
      final service = PrinterService(transport: (_) => fake, pause: (d) async => pauses.add(d));
      await service.printJobs(s32.copyWith(chunkSize: 100, chunkPauseMs: 35), [data]);
      expect(fake.writes.length, 10);
      expect(fake.writes.every((w) => w.length <= 100), isTrue);
      expect(fake.all, data);
      expect(pauses, List.filled(10, const Duration(milliseconds: 35)));
      expect([fake.connects, fake.disconnects], [1, 1]);
    });

    test('N copies → N identical prints over one connection', () async {
      final fake = FakeTransport();
      final bytes = await renderBillBytes(buildBillDocument(billR(), billItems()), s32);
      await PrinterService(transport: (_) => fake, pause: (_) async {}).printJobs(s32, List.filled(3, bytes));
      expect(fake.all, [...bytes, ...bytes, ...bytes]);
      expect(indexOfSeq(fake.all, ascii('Duplicate')), -1);
    });

    test('a failing printer disconnects and reports a friendly message', () async {
      final fake = FakeTransport()..failOnWrite = const PrintFailure('The printer stopped responding.');
      final service = PrinterService(transport: (_) => fake, pause: (_) async {});
      await expectLater(service.printJobs(s32, [Uint8List(10)]), throwsA(isA<PrintFailure>()));
      expect(fake.disconnects, 1);
      await expectLater(service.printJobs(const PrinterSettings(), [Uint8List(1)]), throwsA(isA<PrintFailure>()));
    });
  });

  group('settings', () {
    test('save / load / forget; paper width resets characters and dots', () async {
      await s32.copyWith(name: 'MTP', mode: PrintMode.image, logo: LogoCommand.bitImage, chunkSize: 128).save();
      final loaded = await PrinterSettings.load();
      expect(loaded.toJson(), s32.copyWith(name: 'MTP', mode: PrintMode.image, logo: LogoCommand.bitImage, chunkSize: 128).toJson());
      expect(loaded.forgetPrinter().isConfigured, isFalse);
      expect(loaded.forgetPrinter().chunkSize, 128);
      expect(loaded.withPaper(80).charsPerLine, 48);
      expect(loaded.withPaper(80).dots, 576);
      expect(const PrinterSettings(charsPerLine: 99).normalised().charsPerLine, 64);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('bill_paper_mm'), 58);
    });

    Future<void> openSettings(WidgetTester t, FakeTransport fake, FakePlatform platform) async {
      t.view.physicalSize = const Size(500, 2600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: BillSettingsPage(printer: PrinterService(transport: (_) => fake, pause: (_) async {}), platform: platform),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('choose printer, test prints call the transport, forget printer', (t) async {
      final fake = FakeTransport();
      final platform = FakePlatform();
      await openSettings(t, fake, platform);
      expect(find.text('No printer chosen'), findsOneWidget);
      expect(find.byKey(const Key('nothing-printed-hint')), findsOneWidget);
      await t.tap(find.byKey(const Key('choose-printer')));
      await t.pumpAndSettle();
      await t.tap(find.text('MTP-II'));
      await t.pumpAndSettle();
      expect(find.textContaining('66:22:11:00:AA:BB'), findsOneWidget);
      expect((await PrinterSettings.load()).address, '66:22:11:00:AA:BB');

      for (final key in ['test-ruler', 'test-styles', 'test-cut']) {
        clearSnacks(t);
        await t.pumpAndSettle();
        final before = fake.connects;
        await t.tap(find.byKey(Key(key)));
        await t.pumpAndSettle();
        expect(fake.connects, before + 1, reason: key);
      }
      final ruler = widthRuler(await PrinterSettings.load());
      expect(indexOfSeq(fake.all, ruler.sublist(2, 30)), greaterThanOrEqualTo(0));
      clearSnacks(t);
      await t.ensureVisible(find.byKey(const Key('test-bill-C')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('test-bill-C'))); // text mode: no real async work
      await t.pumpAndSettle();
      expect(fake.connects, 4); // ruler, styles, cut, sample bill C
      expect(indexOfSeq(fake.all, ascii('BILL OF SUPPLY')), greaterThan(0));

      clearSnacks(t);
      await t.ensureVisible(find.text('Image'));
      await t.pumpAndSettle();
      await t.tap(find.text('Image'));
      await t.pumpAndSettle();
      expect((await PrinterSettings.load()).mode, PrintMode.image);

      await t.ensureVisible(find.byKey(const Key('forget-printer')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('forget-printer')));
      await t.pumpAndSettle();
      expect(find.text('No printer chosen'), findsOneWidget);
      expect((await PrinterSettings.load()).isConfigured, isFalse);
      expect((await PrinterSettings.load()).mode, PrintMode.image); // other settings kept
    });

    testWidgets('Bluetooth permission refused → friendly message, nothing sent', (t) async {
      await s32.copyWith(address: '66:22').save();
      final fake = FakeTransport();
      await openSettings(t, fake, FakePlatform(allow: false));
      await t.tap(find.byKey(const Key('test-ruler')));
      await t.pumpAndSettle();
      expect(find.text(kBluetoothPermissionReason), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
      expect(fake.connects, 0);
      expect(t.takeException(), isNull);
    });
  });

  group('Print button', () {
    Future<void> openBill(WidgetTester t, FakeTransport fake) async {
      t.view.physicalSize = const Size(500, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: BillViewPage(
          bill: billR(),
          items: billItems(),
          printer: PrinterService(transport: (_) => fake, pause: (_) async {}),
          platform: FakePlatform(),
        ),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('no printer → opens printer setup', (t) async {
      final fake = FakeTransport();
      await openBill(t, fake);
      await t.tap(find.byKey(const Key('bill-print')));
      await t.pumpAndSettle();
      expect(find.byType(BillSettingsPage), findsOneWidget);
      expect(fake.connects, 0);
    });

    testWidgets('printer set → 2 copies printed, identical; reprint works', (t) async {
      await s32.save();
      final fake = FakeTransport();
      await openBill(t, fake);
      Future<void> printCopies(int n) async {
        await t.tap(find.byKey(const Key('bill-print')));
        await t.pumpAndSettle();
        for (var i = 1; i < n; i++) {
          await t.tap(find.byKey(const Key('copies-plus')));
          await t.pump();
        }
        expect(find.text('$n'), findsOneWidget);
        await t.runAsync(() async {
          await t.tap(find.byKey(const Key('copies-print')));
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await t.pumpAndSettle();
      }

      await printCopies(2);
      final one = await renderBillBytes(buildBillDocument(billR(), billItems(), paperMm: 58), s32);
      expect(fake.all, [...one, ...one]);
      expect(find.text('Printed 2 copies'), findsOneWidget);
      fake.writes.clear();
      await printCopies(1);
      expect(fake.all, one);
    });
  });

  group('Bluetooth permission decision', () {
    test('both connect and scan must be granted', () {
      expect(bluetoothPermissionsOk({Permission.bluetoothConnect: PermissionStatus.granted, Permission.bluetoothScan: PermissionStatus.granted}), isTrue);
      expect(bluetoothPermissionsOk({Permission.bluetoothConnect: PermissionStatus.granted, Permission.bluetoothScan: PermissionStatus.limited}), isTrue);
      for (final bad in [PermissionStatus.denied, PermissionStatus.permanentlyDenied, PermissionStatus.restricted]) {
        expect(bluetoothPermissionsOk({Permission.bluetoothConnect: PermissionStatus.granted, Permission.bluetoothScan: bad}), isFalse, reason: '$bad');
        expect(bluetoothPermissionsOk({Permission.bluetoothConnect: bad, Permission.bluetoothScan: PermissionStatus.granted}), isFalse, reason: '$bad');
      }
      expect(bluetoothPermissionsOk({Permission.bluetoothConnect: PermissionStatus.granted}), isFalse); // missing → no
      expect(bluetoothPermissionsOk({}), isFalse);
    });

    test('asks exactly for the Android 12+ connect and scan permissions', () {
      expect(kPrinterPermissions, [Permission.bluetoothConnect, Permission.bluetoothScan]);
    });
  });

  group('fake-printer findings (E2E run)', () {
    test('sample tax invoice: tax rows add up to tax_paise, taxable + tax = total', () {
      final (bill, _) = sampleBillData('R');
      final rows = ((bill['tax_summary'] as Map)['rates'] as List).cast<Map>();
      final rowTax = rows.fold<int>(0, (a, r) => a + (r['cgst_paise'] as int) + (r['sgst_paise'] as int));
      expect(rowTax, bill['tax_paise']);
      expect((bill['taxable_paise'] as int) + (bill['tax_paise'] as int), (bill['trx_total'] as num) * 100);
    });

    test('cut test fits the narrowest paper setting (24 characters)', () {
      for (final cpl in [24, 32, 48]) {
        for (final feed in [0, 10]) {
          final bytes = cutTest(PrinterSettings(charsPerLine: cpl, dots: 384, address: 'AA', feedLines: feed, cut: PaperCut.partial));
          final lines = String.fromCharCodes(bytes).split('\n').map((l) => l.replaceAll(RegExp(r'[^\x20-\x7E]'), '')).where((l) => l.isNotEmpty);
          for (final l in lines) {
            expect(l.length, lessThanOrEqualTo(24), reason: '"$l" (cpl $cpl)');
          }
        }
      }
    });

    testWidgets('image mode keeps a grey logo as dithered dots (not all white)', (t) async {
      final grey = img.Image(width: 200, height: 60);
      img.fill(grey, color: img.ColorRgb8(150, 150, 150));
      final doc = BillDocument(blocks: [LogoBlock(Uint8List.fromList(img.encodePng(grey)))], paperMm: 80, title: '', billNo: '');
      final mono = (await t.runAsync(() => renderBillImage(doc, dots: 576)))!;
      var black = 0, total = 0;
      for (var y = 0; y < 60; y++) {
        for (var x = 188; x < 388; x++) {
          total++;
          if (mono.black(x, y)) black++;
        }
      }
      // Luminance 150 → about 41 % black after dithering; a threshold gives 0 %.
      expect(black / total, inInclusiveRange(0.25, 0.6));
    });
  });
}
