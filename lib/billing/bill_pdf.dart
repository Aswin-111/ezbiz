// Renders a BillDocument to a receipt-width PDF (one long page).
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font? _regular;
pw.Font? _bold;

/// Roboto (Apache 2.0) is bundled because it has the rupee sign.
Future<(pw.Font, pw.Font)> _fonts() async {
  _regular ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
  _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
  return (_regular!, _bold!);
}

Future<Uint8List> renderBillPdf(BillDocument doc, {bool compress = true}) async {
  final (regular, bold) = await _fonts();
  final narrow = doc.paperMm == 58;
  final size = narrow ? 7.0 : 8.5;
  final base = pw.TextStyle(font: regular, fontBold: bold, fontSize: size);
  final boldStyle = base.copyWith(font: bold, fontWeight: pw.FontWeight.bold);
  final largeText = boldStyle.copyWith(fontSize: size + 3);

  pw.TextAlign align(BillAlign a) => switch (a) {
        BillAlign.center => pw.TextAlign.center,
        BillAlign.right => pw.TextAlign.right,
        BillAlign.left => pw.TextAlign.left,
      };

  pw.Widget row(List<String> cells, List<int> flex, {pw.TextStyle? style, bool firstLeft = true}) => pw.Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            pw.Expanded(
              flex: flex[i],
              child: pw.Text(cells[i], style: style ?? base, textAlign: i == 0 && firstLeft ? pw.TextAlign.left : pw.TextAlign.right),
            ),
        ],
      );

  pw.Widget block(BillBlock b) => switch (b) {
        LogoBlock(:final bytes) => pw.Center(child: pw.Image(pw.MemoryImage(bytes), height: narrow ? 40 : 55, fit: pw.BoxFit.contain)),
        TextBlock(:final text, align: final a, bold: final isBold, large: final isLarge) => pw.SizedBox(
            width: double.infinity,
            child: pw.Text(text, textAlign: align(a), style: isLarge ? largeText : (isBold ? boldStyle : base)),
          ),
        WrappedTextBlock(:final text, bold: final isBold) => pw.Text(text, style: isBold ? boldStyle : base),
        KeyValueBlock(:final label, :final value, bold: final isBold) =>
          row([label, value], [3, 2], style: isBold ? boldStyle : base),
        SeparatorBlock() => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Divider(height: 1, thickness: 0.5)),
        ItemHeaderBlock() => row(['Qty', 'Rate', 'Disc', 'Amount'], [3, 3, 2, 3], style: boldStyle),
        ItemRowBlock(:final name, :final hsn, :final qty, :final rate, :final disc, :final amount) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(hsn.isEmpty ? name : '$name  (HSN $hsn)', style: base),
              row([qty, rate, disc, amount], [3, 3, 2, 3]),
            ],
          ),
        TaxTableBlock(:final igst, :final rows) => pw.Column(children: [
            row(igst ? ['Rate', 'Taxable', 'IGST'] : ['Rate', 'Taxable', 'CGST', 'SGST'], igst ? [2, 3, 3] : [2, 3, 3, 3], style: boldStyle),
            for (final r in rows) row(igst ? [r.rate, r.taxable, r.igst] : [r.rate, r.taxable, r.cgst, r.sgst], igst ? [2, 3, 3] : [2, 3, 3, 3]),
          ]),
      };

  final pdf = pw.Document(compress: compress, title: '${doc.title} ${doc.billNo}', subject: doc.billNo, creator: 'ezbiz');
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(doc.paperMm * PdfPageFormat.mm, double.infinity, marginAll: 3 * PdfPageFormat.mm),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [for (final b in doc.blocks) block(b)]),
    ),
  );
  return pdf.save();
}

