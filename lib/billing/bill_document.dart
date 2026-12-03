// Renderer-neutral bill layout (billing_mode_spec.md, "What a printed bill
// shows"). Built from the server's bill JSON; the PDF renderer (bill_pdf.dart)
// and the Stage 3 ESC/POS printer draw the same blocks in the same order.
import 'dart:typed_data';

import 'package:ezbiz/helper/num_parse.dart';

enum BillAlign { left, center, right }

sealed class BillBlock {
  const BillBlock();
}

class LogoBlock extends BillBlock {
  final Uint8List bytes; // black-and-white PNG, already scaled to paper width
  const LogoBlock(this.bytes);
}

class TextBlock extends BillBlock {
  final String text;
  final BillAlign align;
  final bool bold;
  final bool large;
  const TextBlock(this.text, {this.align = BillAlign.left, this.bold = false, this.large = false});
}

/// Free text that wraps (terms, amount in words).
class WrappedTextBlock extends BillBlock {
  final String text;
  final bool bold;
  const WrappedTextBlock(this.text, {this.bold = false});
}

class KeyValueBlock extends BillBlock {
  final String label;
  final String value;
  final bool bold;
  const KeyValueBlock(this.label, this.value, {this.bold = false});
}

class SeparatorBlock extends BillBlock {
  const SeparatorBlock();
}

class ItemHeaderBlock extends BillBlock {
  final bool showHsn;
  const ItemHeaderBlock({required this.showHsn});
}

class ItemRowBlock extends BillBlock {
  final String name;
  final String hsn; // "" when not shown
  final String qty; // "2" or "2 + 1 free"
  final String rate;
  final String disc; // "15%" or ""
  final String amount;
  const ItemRowBlock({required this.name, required this.hsn, required this.qty, required this.rate, required this.disc, required this.amount});
}

class TaxRow {
  final String rate; // "18%"
  final String taxable;
  final String cgst; // "" for IGST
  final String sgst;
  final String igst; // "" for CGST/SGST
  const TaxRow({required this.rate, required this.taxable, this.cgst = '', this.sgst = '', this.igst = ''});
}

class TaxTableBlock extends BillBlock {
  final bool igst;
  final List<TaxRow> rows;
  const TaxTableBlock({required this.igst, required this.rows});
}

class BillDocument {
  final List<BillBlock> blocks;
  final int paperMm; // 58 or 80
  final String title;
  final String billNo;
  const BillDocument({required this.blocks, required this.paperMm, required this.title, required this.billNo});

  /// Characters per line on a thermal printer (Font A).
  int get charsPerLine => paperMm == 58 ? 32 : 48;

  /// Every piece of text in order (tests, plain-text share).
  List<String> get texts => [
        for (final b in blocks)
          ...switch (b) {
            TextBlock(:final text) => [text],
            WrappedTextBlock(:final text) => [text],
            KeyValueBlock(:final label, :final value) => ['$label $value'],
            ItemRowBlock(:final name, :final hsn, :final qty, :final rate, :final disc, :final amount) =>
              [name, if (hsn.isNotEmpty) 'HSN $hsn', qty, rate, disc, amount],
            TaxTableBlock(:final rows) => [for (final r in rows) '${r.rate} ${r.taxable} ${r.cgst} ${r.sgst} ${r.igst}'],
            _ => const <String>[],
          },
      ];
}

const kCompositionLine = 'Composition taxable person, not eligible to collect tax on supplies';

String money(Object? v) => asDouble(v).toStringAsFixed(2);
String _paise(Object? p) => (asInt(p) / 100).toStringAsFixed(2);

String billTitle(String gstType) => switch (gstType) {
      'R' => 'TAX INVOICE',
      'C' => 'BILL OF SUPPLY',
      _ => 'BILL',
    };

String _payLabel(String mode) => switch (mode.toUpperCase()) {
      'CASH' => 'Cash',
      'UPI' => 'UPI',
      'CREDIT' => 'Credit',
      _ => mode,
    };

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// Builds the document from GET /bills/:id or POST /bills JSON ({bill, items}).
/// GSTIN shape (2-digit state, PAN, entity, Z, check). The server already
/// checks the check character and sends "" for an invalid customer GSTIN;
/// this keeps placeholders and typos off the bill if one ever arrives.
bool looksLikeGstin(String v) => RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$').hasMatch(v);

BillDocument buildBillDocument(Map<String, dynamic> bill, List<dynamic> items, {Uint8List? logo, int paperMm = 80}) {
  final gst = asText(bill['gst_type']).toUpperCase();
  final isR = gst == 'R';
  final company = _map(bill['company']);
  final customer = _map(bill['customer']);
  final title = billTitle(gst);
  final billNo = asText(bill['bill_no']);
  final b = <BillBlock>[];

  // Header
  if (logo != null && logo.isNotEmpty) b.add(LogoBlock(logo));
  b.add(TextBlock(asText(company['name']), align: BillAlign.center, bold: true, large: true));
  for (final line in [asText(company['address_one']), asText(company['address_two'])]) {
    if (line.isNotEmpty) b.add(TextBlock(line, align: BillAlign.center));
  }
  if (asText(company['phone']).isNotEmpty) b.add(TextBlock('Ph: ${asText(company['phone'])}', align: BillAlign.center));
  if ((isR || gst == 'C') && asText(company['gstin']).isNotEmpty) {
    b.add(TextBlock('GSTIN: ${asText(company['gstin'])}', align: BillAlign.center));
  }
  b.add(const SeparatorBlock());
  b.add(TextBlock(title, align: BillAlign.center, bold: true, large: true));
  if (gst == 'C') b.add(const TextBlock(kCompositionLine, align: BillAlign.center));
  b.add(const SeparatorBlock());

  // Bill and customer
  b.add(KeyValueBlock('Bill No:', billNo, bold: true));
  b.add(KeyValueBlock('Date:', '${asText(bill['bill_date'])} ${asText(bill['bill_time'])}'.trim()));
  final custName = asText(customer['name']);
  if (custName.isNotEmpty) b.add(KeyValueBlock('Customer:', custName));
  if (asText(customer['address']).isNotEmpty) b.add(WrappedTextBlock(asText(customer['address'])));
  final custGstin = asText(customer['gstin']).toUpperCase();
  if (looksLikeGstin(custGstin) && gst != 'N') b.add(KeyValueBlock('GSTIN:', custGstin));
  if (isR) {
    final pos = _map(bill['place_of_supply']);
    if (asText(pos['name']).isNotEmpty) {
      b.add(KeyValueBlock('Place of supply:', '${asText(pos['name'])} (${asText(pos['code'])})'));
    }
  }
  b.add(const SeparatorBlock());

  // Lines. R: rate without tax and the taxable amount (tax follows in the
  // totals and the summary). C / N: tax-inclusive rate and line total.
  b.add(ItemHeaderBlock(showHsn: isR));
  for (final raw in items) {
    final it = _map(raw);
    final qty = asDouble(it['item_qty']);
    final free = asDouble(it['item_free']);
    final disc = asDouble(it['item_disc']);
    b.add(ItemRowBlock(
      name: asText(it['item_name']),
      hsn: isR ? asText(it['hsn_code']) : '',
      qty: free > 0 ? '${qtyText(qty)} + ${qtyText(free)} free' : qtyText(qty),
      rate: money(isR ? it['item_price'] : it['item_netrate']),
      disc: disc > 0 ? '${qtyText(disc)}%' : '',
      amount: money(isR ? it['taxable'] : it['trx_total']),
    ));
  }
  b.add(const SeparatorBlock());

  // Totals
  final summary = _map(bill['tax_summary']);
  final rates = (summary['rates'] is List ? summary['rates'] as List : const []).map(_map).toList();
  final igst = asText(summary['kind']) == 'IGST';
  if (isR) {
    b.add(KeyValueBlock('Taxable value', _paise(bill['taxable_paise'])));
    if (igst) {
      b.add(KeyValueBlock('IGST', _paise(bill['tax_paise'])));
    } else {
      final cgst = rates.fold<int>(0, (a, r) => a + asInt(r['cgst_paise']));
      final sgst = rates.fold<int>(0, (a, r) => a + asInt(r['sgst_paise']));
      b.add(KeyValueBlock('CGST', _paise(cgst)));
      b.add(KeyValueBlock('SGST', _paise(sgst)));
    }
  }
  b.add(KeyValueBlock('TOTAL', '₹${money(bill['trx_total'])}', bold: true));

  // R: tax summary by rate
  if (isR && rates.isNotEmpty) {
    b.add(const SeparatorBlock());
    b.add(const TextBlock('Tax summary', bold: true));
    b.add(TaxTableBlock(
      igst: igst,
      rows: [
        for (final r in rates)
          TaxRow(
            rate: '${qtyText(r['rate'])}%',
            taxable: money(r['taxable']),
            cgst: igst ? '' : money(r['cgst']),
            sgst: igst ? '' : money(r['sgst']),
            igst: igst ? money(r['igst']) : '',
          ),
      ],
    ));
  }
  b.add(WrappedTextBlock(asText(bill['amount_in_words'])));
  b.add(const SeparatorBlock());

  // Payment and balance
  b.add(KeyValueBlock('Paid by', _payLabel(asText(bill['pay_mode']))));
  b.add(KeyValueBlock('Received', money(bill['amount_received'])));
  b.add(KeyValueBlock('Old balance', money(bill['balance_before'])));
  b.add(KeyValueBlock('This bill', money(bill['trx_total'])));
  b.add(KeyValueBlock('Received', money(bill['amount_received'])));
  b.add(KeyValueBlock('New balance', money(bill['balance_after']), bold: true));

  // Bank / UPI, terms, signatory
  final bank = [
    if (asText(company['bank_name']).isNotEmpty) asText(company['bank_name']),
    if (asText(company['bank_acc_no']).isNotEmpty) 'A/c ${asText(company['bank_acc_no'])}',
    if (asText(company['bank_ifsc']).isNotEmpty) 'IFSC ${asText(company['bank_ifsc'])}',
  ];
  if (bank.isNotEmpty || asText(company['upi_id']).isNotEmpty) b.add(const SeparatorBlock());
  if (bank.isNotEmpty) b.add(WrappedTextBlock('Bank: ${bank.join(', ')}'));
  if (asText(company['upi_id']).isNotEmpty) b.add(TextBlock('UPI: ${asText(company['upi_id'])}'));
  if (asText(company['terms']).isNotEmpty) {
    b.add(const SeparatorBlock());
    b.add(WrappedTextBlock(asText(company['terms'])));
  }
  b.add(const TextBlock(''));
  b.add(const TextBlock('Authorised Signatory', align: BillAlign.right));

  return BillDocument(blocks: b, paperMm: paperMm == 58 ? 58 : 80, title: title, billNo: billNo);
}
