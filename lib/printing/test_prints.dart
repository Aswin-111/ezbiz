// Test prints for finding working printer settings (Settings screen).
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/printing/bill_printer.dart';
import 'package:ezbiz/printing/bill_raster.dart';
import 'package:ezbiz/printing/escpos.dart';
import 'package:ezbiz/printing/printer_settings.dart';

EscPos _end(EscPos p, PrinterSettings s) {
  p.feed(s.feedLines);
  if (s.cut != PaperCut.none) p.cut(partial: s.cut == PaperCut.partial);
  return p;
}

/// A numbered ruler and a box exactly [charsPerLine] wide: if the box's right
/// edge wraps or is cut off, lower the characters per line.
Uint8List widthRuler(PrinterSettings s) {
  final w = s.charsPerLine;
  final p = EscPos()..init();
  p.line('Width test: $w characters');
  p.line(List.generate(w, (i) => ((i + 1) % 10).toString()).join());
  p.line(List.generate(w, (i) => (i + 1) % 10 == 0 ? ((i + 1) ~/ 10 % 10).toString() : ' ').join());
  p.line('+${'-' * (w - 2)}+');
  p.line('|${'Fits $w'.padLeft((w - 2 + 'Fits $w'.length) ~/ 2).padRight(w - 2)}|');
  p.line('+${'-' * (w - 2)}+');
  return _end(p, s).bytes;
}

Uint8List textStyles(PrinterSettings s) {
  final p = EscPos()..init();
  p.line('Normal text');
  p.bold(true).line('Bold text').bold(false);
  p.doubleSize(true).line('Double size').doubleSize(false);
  p.align(PosAlign.left).line('Left');
  p.align(PosAlign.center).line('Centre');
  p.align(PosAlign.right).line('Right');
  p.align(PosAlign.left);
  p.line(toPrinterAscii('Rupee: ₹ 1,234.50')!);
  return _end(p, s).bytes;
}

/// The rep's logo with the chosen command (raster or bit image).
Uint8List? logoTest(PrinterSettings s, Uint8List? logoPng) {
  if (logoPng == null) return null;
  final mono = logoMono(logoPng, s.dots);
  if (mono == null) return null;
  final p = EscPos()..init()..align(PosAlign.center);
  emitImage(p, mono, s.logo == LogoCommand.off ? LogoCommand.raster : s.logo);
  p.align(PosAlign.left).line('Logo: ${s.logo == LogoCommand.bitImage ? 'ESC * (bit image)' : 'GS v 0 (raster)'}');
  return _end(p, s).bytes;
}

Future<Uint8List> imageSample(PrinterSettings s) async {
  final doc = BillDocument(
    blocks: const [
      TextBlock('Image mode', align: BillAlign.center, bold: true, large: true),
      TextBlock('₹ 1,234.50 · മലയാളം · हिन्दी', align: BillAlign.center),
      SeparatorBlock(),
      KeyValueBlock('TOTAL', '₹253.72', bold: true),
    ],
    paperMm: s.paperMm,
    title: 'Image mode',
    billNo: '',
  );
  final p = EscPos()..init()..align(PosAlign.center);
  emitImage(p, await renderBillImage(doc, dots: s.dots), s.logo == LogoCommand.bitImage ? LogoCommand.bitImage : LogoCommand.raster);
  p.align(PosAlign.left);
  return _end(p, s).bytes;
}

Uint8List cutTest(PrinterSettings s) {
  // Short lines: they must fit the narrowest setting (24 characters).
  final p = EscPos()..init();
  p.line('Cut test: ${s.cut.name}');
  p.line('${s.feedLines} blank lines, then cut');
  p.line('Paper should cut below.');
  return _end(p, s).bytes;
}

/// Sample R, C and N bills with the current settings.
Future<Uint8List> sampleBill(PrinterSettings s, String gstType, {Uint8List? logo}) async {
  final (bill, items) = sampleBillData(gstType);
  return renderBillBytes(buildBillDocument(bill, items, logo: logo, paperMm: s.paperMm), s);
}

(Map<String, dynamic>, List<Map<String, dynamic>>) sampleBillData(String gstType) {
  const company = {
    'name': 'Sample Shop', 'address_one': '12 Market Road', 'address_two': 'Pune', 'phone': '9800000000',
    'gstin': '27AAPFU0939F1ZV', 'state_code': '27', 'state_name': 'Maharashtra', 'bank_name': 'SBI',
    'bank_acc_no': '1234567890', 'bank_ifsc': 'SBIN0000001', 'upi_id': 'shop@upi', 'terms': 'Goods once sold will not be taken back.',
  };
  final items = <Map<String, dynamic>>[
    {'item_name': 'Hair Serum 25ML (Green) 6x90', 'item_qty': 2, 'item_free': 1, 'item_price': 100, 'item_netrate': 118, 'item_tax': 18, 'item_disc': 0, 'hsn_code': '3305', 'taxable': 200, 'trx_total': 236},
    {'item_name': '1 1/2 MTR TUBE WATER TECH', 'item_qty': 1.5, 'item_free': 0, 'item_price': 12.5, 'item_netrate': 13.13, 'item_tax': 5, 'item_disc': 10, 'hsn_code': '3917', 'taxable': 16.88, 'trx_total': 17.72},
  ];
  final r = gstType == 'R';
  final bill = <String, dynamic>{
    'bill_no': r ? 'S-001/26-27' : (gstType == 'C' ? 'C-007/26-27' : '7/26-27'),
    'bill_date': '2026-12-02', 'bill_time': '11:05:42', 'gst_type': gstType,
    'company': gstType == 'N' ? {...company, 'gstin': ''} : company,
    'customer': {'name': 'Apollo Stores', 'address': 'Main Street, Pune', 'gstin': ''},
    'place_of_supply': {'code': '27', 'name': 'Maharashtra'},
    'tax_summary': r
        ? {
            'kind': 'CGST_SGST',
            'rates': [
              {'rate': 5, 'taxable': 16.88, 'cgst': 0.42, 'sgst': 0.42, 'cgst_paise': 42, 'sgst_paise': 42},
              {'rate': 18, 'taxable': 200, 'cgst': 18, 'sgst': 18, 'cgst_paise': 1800, 'sgst_paise': 1800},
            ],
          }
        : {'kind': 'NONE', 'rates': []},
    'trx_total': 253.72, 'taxable_paise': r ? 21688 : 25372, 'tax_paise': r ? 3684 : 0,
    'amount_in_words': 'Rupees Two Hundred Fifty Three and Seventy Two Paise Only',
    'pay_mode': 'UPI', 'amount_received': 100, 'balance_before': 500, 'balance_after': 653.72,
  };
  return (bill, items);
}
