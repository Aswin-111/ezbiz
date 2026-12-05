// §6.8 cart summary. Every figure comes straight from money.dart's
// computeOrder over the cart lines (the same lines the cart total uses);
// nothing is calculated here. There is no "gross" value in the money module,
// so the card shows the taxable value instead of inventing one.
import 'package:ezbiz/helper/money.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';

class CartSummaryCard extends StatelessWidget {
  const CartSummaryCard({super.key, required this.lines});

  final List<Map<String, dynamic>> lines;

  @override
  Widget build(BuildContext context) {
    final o = computeOrder(lines.map(lineFromItemMap).toList());
    final row = AppType.num(AppType.body.copyWith(fontWeight: FontWeight.w600, color: AppColors.ink700));
    Widget line(String label, String value, {Color? color, Key? key}) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            Expanded(child: Text(label, style: row)),
            Text(value, key: key, style: row.copyWith(color: color)),
          ]),
        );
    return Container(
      key: const Key('cart-summary'),
      margin: const EdgeInsets.only(top: 6, bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: AppColors.lineSoft)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('SUMMARY', style: AppType.overline),
        line('Taxable value', formatRupees(fromPaise(o.taxablePaise)), key: const Key('summary-taxable')),
        if (o.discPaise > 0) line('Discount', '−${formatRupees(fromPaise(o.discPaise))}', color: AppColors.teal700, key: const Key('summary-discount')),
        line('GST included', formatRupees(fromPaise(o.taxPaise)), key: const Key('summary-gst')),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: CustomPaint(size: const Size(double.infinity, 1), painter: _Dashes()),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text('Net amount', style: AppType.title)),
          AmountText(fromPaise(o.totalPaise), size: 28, key: const Key('summary-net')),
        ]),
      ]),
    );
  }
}

class _Dashes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, 0), Offset((x + 6).clamp(0, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => false;
}
