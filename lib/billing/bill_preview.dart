// On-screen preview of a BillDocument (same blocks as the PDF / printer).
import 'package:ezbiz/billing/bill_document.dart';
import 'package:flutter/material.dart';

class BillPreview extends StatelessWidget {
  const BillPreview({super.key, required this.doc});
  final BillDocument doc;

  @override
  Widget build(BuildContext context) {
    const base = TextStyle(fontSize: 12, color: Colors.black87, height: 1.3);
    final bold = base.copyWith(fontWeight: FontWeight.bold);
    TextAlign align(BillAlign a) => switch (a) {
          BillAlign.center => TextAlign.center,
          BillAlign.right => TextAlign.right,
          BillAlign.left => TextAlign.left,
        };
    Widget row(List<String> cells, List<int> flex, {TextStyle? style}) => Row(children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(flex: flex[i], child: Text(cells[i], style: style ?? base, textAlign: i == 0 ? TextAlign.left : TextAlign.right)),
        ]);
    return Container(
      width: doc.paperMm == 58 ? 300 : 380,
      padding: const EdgeInsets.all(12),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final b in doc.blocks)
            switch (b) {
              LogoBlock(:final bytes) => Center(child: Image.memory(bytes, height: 60, key: const Key('bill-logo'))),
              TextBlock(:final text, align: final a, bold: final isBold, large: final isLarge) =>
                Text(text, textAlign: align(a), style: isLarge ? bold.copyWith(fontSize: 15) : (isBold ? bold : base)),
              WrappedTextBlock(:final text, bold: final isBold) => Text(text, style: isBold ? bold : base),
              KeyValueBlock(:final label, :final value, bold: final isBold) => row([label, value], [3, 2], style: isBold ? bold : base),
              SeparatorBlock() => const Divider(height: 10, thickness: 0.8, color: Colors.black54),
              ItemHeaderBlock() => row(['Qty', 'Rate', 'Disc', 'Amount'], [3, 3, 2, 3], style: bold),
              ItemRowBlock(:final name, :final hsn, :final qty, :final rate, :final disc, :final amount) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(hsn.isEmpty ? name : '$name  (HSN $hsn)', style: base), row([qty, rate, disc, amount], [3, 3, 2, 3])],
                ),
              TaxTableBlock(:final igst, :final rows) => Column(children: [
                  row(igst ? ['Rate', 'Taxable', 'IGST'] : ['Rate', 'Taxable', 'CGST', 'SGST'], igst ? [2, 3, 3] : [2, 3, 3, 3], style: bold),
                  for (final r in rows) row(igst ? [r.rate, r.taxable, r.igst] : [r.rate, r.taxable, r.cgst, r.sgst], igst ? [2, 3, 3] : [2, 3, 3, 3]),
                ]),
            },
        ],
      ),
    );
  }
}
