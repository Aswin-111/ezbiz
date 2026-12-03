import 'dart:convert';
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/billing/bill_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/bill_fixtures.dart';

int indexOfText(BillDocument d, String text) => d.texts.indexWhere((t) => t.contains(text));

Uint8List tinyPng() => Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 4)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BillDocument content and order', () {
    test('R (same state): TAX INVOICE, GSTIN, place of supply, HSN, CGST + SGST summary, words, balances — in spec order', () {
      final d = buildBillDocument(billR(), billItems());
      expect(d.title, 'TAX INVOICE');
      final order = [
        'Shop One', 'GSTIN: 27AAPFU0939F1ZV', 'TAX INVOICE', 'Bill No: S-001/26-27', 'Customer: Apollo Stores',
        'Place of supply: Maharashtra (27)', 'Hair Serum 25ML', 'TOTAL ₹253.72', '18%', 'Rupees Two Hundred Fifty Three',
        'Paid by UPI', 'Old balance 500.00', 'New balance 653.72', 'Bank: SBI', 'UPI: shop@upi', 'Goods once sold', 'Authorised Signatory',
      ];
      final idx = [for (final t in order) indexOfText(d, t)];
      expect(idx.every((i) => i >= 0), isTrue, reason: '${{for (var i = 0; i < order.length; i++) order[i]: idx[i]}}');
      expect([...idx]..sort(), idx, reason: 'blocks out of order: $idx');
      expect(d.texts, contains('HSN 3305'));
      final table = d.blocks.whereType<TaxTableBlock>().single;
      expect(table.igst, isFalse);
      expect(table.rows.map((r) => [r.rate, r.cgst, r.sgst]), [
        ['5%', '0.42', '0.42'],
        ['18%', '18.01', '18.00'], // CGST takes the odd paisa
      ]);
      expect(d.texts, containsAll(['CGST 18.43', 'SGST 18.42', 'Taxable value 216.88']));
      expect(d.texts, isNot(contains(kCompositionLine)));
      final item = d.blocks.whereType<ItemRowBlock>().first;
      expect([item.qty, item.rate, item.amount], ['2 + 1 free', '100.00', '200.00']); // R: rate w/o tax, taxable amount
    });

    test('R inter-state: IGST summary', () {
      final d = buildBillDocument(billR(igst: true), billItems());
      final table = d.blocks.whereType<TaxTableBlock>().single;
      expect(table.igst, isTrue);
      expect(table.rows.map((r) => r.igst), ['0.84', '36.00']);
      expect(d.texts, contains('IGST 36.84'));
      expect(d.texts, contains('GSTIN: 29AAGCB7383J1Z4'));
      expect(d.texts, contains('Place of supply: Karnataka (29)'));
    });

    test('C: BILL OF SUPPLY with the composition line at the top, GSTIN, no tax', () {
      final d = buildBillDocument(billC(), billItems());
      expect(d.title, 'BILL OF SUPPLY');
      expect(indexOfText(d, kCompositionLine), indexOfText(d, 'BILL OF SUPPLY') + 1);
      expect(d.texts, contains('GSTIN: 27AAPFU0939F1ZV'));
      expect(d.blocks.whereType<TaxTableBlock>(), isEmpty);
      expect(d.texts.where((t) => t.contains('CGST') || t.contains('IGST') || t.contains('HSN') || t.contains('Place of supply')), isEmpty);
      final item = d.blocks.whereType<ItemRowBlock>().first;
      expect([item.rate, item.amount], ['118.00', '236.00']); // tax-inclusive rate and line total
      expect(d.texts, contains('TOTAL ₹253.72')); // same total as R
    });

    test('N: BILL, no GSTIN anywhere, no tax; credit balance', () {
      final d = buildBillDocument(billN(), billItems());
      expect(d.title, 'BILL');
      expect(d.texts.where((t) => t.contains('GSTIN')), isEmpty);
      expect(d.blocks.whereType<TaxTableBlock>(), isEmpty);
      expect(d.texts, containsAll(['Paid by Credit', 'Received 0.00', 'New balance 753.72', 'TOTAL ₹253.72']));
    });

    test('logo goes first; paper width sets characters per line', () {
      final d = buildBillDocument(billR(), billItems(), logo: tinyPng(), paperMm: 58);
      expect(d.blocks.first, isA<LogoBlock>());
      expect(d.charsPerLine, 32);
      expect(buildBillDocument(billR(), billItems()).charsPerLine, 48);
    });

    test('production-shaped gaps (missing fields, strings for numbers) never break the document', () {
      final messy = jsonDecode(jsonEncode({
        'bill_no': 'X-1/26-27', 'gst_type': 'R', 'trx_total': '99.5', 'tax_summary': {'rates': [{'rate': '18', 'taxable': null}]},
      })) as Map<String, dynamic>;
      final d = buildBillDocument(messy, [
        {'item_name': null, 'item_qty': '2', 'item_free': '', 'trx_total': 'abc'},
        'not a map',
      ]);
      expect(d.texts, contains('TOTAL ₹99.50'));
      expect(buildBillDocument(const {}, const []).title, 'BILL');
    });
  });

  group('customer GSTIN', () {
    List<String> gstinLines(Map<String, dynamic> bill) => buildBillDocument(bill, billItems())
        .blocks
        .whereType<KeyValueBlock>()
        .where((k) => k.label == 'GSTIN:')
        .map((k) => k.value)
        .toList();
    Map<String, dynamic> withCustGstin(String g) {
      final b = billR();
      return {...b, 'customer': {...(b['customer'] as Map), 'gstin': g}};
    }

    test('a valid GSTIN is printed; placeholders and typos are not', () {
      expect(gstinLines(withCustGstin('29aagcb7383j1z4')), ['29AAGCB7383J1Z4']);
      for (final bad in ['', 'NA', 'XXX', '29AAGCB7383J', '29AAGCB7383J1Z', 'APDPK7703E1ZC1']) {
        expect(gstinLines(withCustGstin(bad)), isEmpty, reason: bad);
      }
    });
  });

  group('PDF', () {
    for (final mm in [58, 80]) {
      test('$mm mm: non-empty PDF whose metadata carries the title and bill number', () async {
        final doc = buildBillDocument(billR(), billItems(), logo: tinyPng(), paperMm: mm);
        final bytes = await renderBillPdf(doc, compress: false);
        expect(bytes.length, greaterThan(1000));
        final text = latin1.decode(bytes, allowInvalid: true);
        expect(text.startsWith('%PDF'), isTrue);
        expect(text, contains('TAX INVOICE S-001/26-27'));
        // Page width = paper width (one long receipt page).
        final box = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)').firstMatch(text);
        expect(box, isNotNull);
        expect(double.parse(box!.group(1)!), closeTo(mm * 72 / 25.4, 0.01));
        expect(double.parse(box.group(2)!), greaterThan(double.parse(box.group(1)!))); // one long page
      });
    }

    test('C and N render too', () async {
      for (final b in [billC(), billN()]) {
        final bytes = await renderBillPdf(buildBillDocument(b, billItems()), compress: false);
        expect(latin1.decode(bytes, allowInvalid: true), contains(asTitle(b)));
      }
    });
  });
}

String asTitle(Map<String, dynamic> b) => '${billTitle(b['gst_type'] as String)} ${b['bill_no']}';
