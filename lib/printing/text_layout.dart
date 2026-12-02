// Lays a BillDocument out for a thermal printer's character grid: names and
// free text wrap, numbers are right-aligned in columns, the R tax summary is
// a compact table, and no line is wider than the configured width.
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/printing/escpos.dart';

sealed class PrintLine {
  const PrintLine();
}

class TextLine extends PrintLine {
  final String text; // may still contain non-ASCII (converted when encoding)
  final PosAlign align;
  final bool bold;
  final bool doubleSize; // double width + height: half the characters fit
  const TextLine(this.text, {this.align = PosAlign.left, this.bold = false, this.doubleSize = false});

  @override
  String toString() => text;
}

class ImageLine extends PrintLine {
  final Uint8List png;
  const ImageLine(this.png);
}

/// Greedy word wrap; words longer than [width] are split.
List<String> wrapText(String text, int width) {
  final out = <String>[];
  for (final para in text.split('\n')) {
    var line = '';
    for (var word in para.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
      while (word.length > width) {
        if (line.isNotEmpty) {
          out.add(line);
          line = '';
        }
        out.add(word.substring(0, width));
        word = word.substring(width);
      }
      if (line.isEmpty) {
        line = word;
      } else if (line.length + 1 + word.length <= width) {
        line = '$line $word';
      } else {
        out.add(line);
        line = word;
      }
    }
    if (line.isNotEmpty || para.isEmpty) out.add(line);
  }
  return out.isEmpty ? [''] : out;
}

/// Right-aligned columns; returns null when a cell does not fit its column.
String? columns(List<String> cells, List<int> widths, {bool firstLeft = true}) {
  final b = StringBuffer();
  for (var i = 0; i < cells.length; i++) {
    final c = cells[i];
    if (c.length > widths[i]) return null;
    b.write(i == 0 && firstLeft ? c.padRight(widths[i]) : c.padLeft(widths[i]));
  }
  return b.toString();
}

/// Item columns [qty, rate, disc, amount] for [w] characters.
List<int> itemWidths(int w) {
  final (rate, disc, amount) = w >= 40 ? (10, 6, 11) : (w >= 32 ? (9, 5, 10) : (8, 4, 9));
  return [w - rate - disc - amount, rate, disc, amount];
}

/// Tax table columns for [w] characters (CGST+SGST: 4 columns; IGST: 3).
List<int> taxWidths(int w, {required bool igst}) {
  if (igst) {
    final tax = w >= 40 ? 12 : 10;
    return [5, w - 5 - tax, tax];
  }
  final tax = w >= 40 ? 11 : (w >= 32 ? 9 : 7);
  return [4, w - 4 - 2 * tax, tax, tax];
}

String _toLine(String a, String b, int w) {
  final gap = w - a.length - b.length;
  return gap >= 1 ? '$a${' ' * gap}$b' : '';
}

/// One label/value pair: on one line when it fits, else the label then the
/// value right-aligned (both wrapped).
List<TextLine> _keyValue(String label, String value, int w, bool bold) {
  final one = _toLine(label, value, w);
  if (one.isNotEmpty) return [TextLine(one, bold: bold)];
  return [
    for (final l in wrapText(label, w)) TextLine(l, bold: bold),
    for (final v in wrapText(value, w)) TextLine(v, align: PosAlign.right, bold: bold),
  ];
}

/// Text as the printer will print it ("₹" → "Rs." etc.), so widths are
/// measured on what is actually sent. Lines that can't be ASCII stay as they
/// are and print as images.
String _p(String text) => toPrinterAscii(text) ?? text;

List<PrintLine> layoutBill(BillDocument doc, int w) {
  final out = <PrintLine>[];
  final big = (w / 2).floor();
  for (final b in doc.blocks.map(_printable)) {
    switch (b) {
      case LogoBlock(:final bytes):
        out.add(ImageLine(bytes));
      case TextBlock(:final text, :final align, :final bold, :final large):
        final a = switch (align) { BillAlign.center => PosAlign.center, BillAlign.right => PosAlign.right, _ => PosAlign.left };
        for (final l in wrapText(text, large ? big : w)) {
          out.add(TextLine(l, align: a, bold: bold || large, doubleSize: large));
        }
      case WrappedTextBlock(:final text, :final bold):
        for (final l in wrapText(text, w)) {
          out.add(TextLine(l, bold: bold));
        }
      case KeyValueBlock(:final label, :final value, :final bold):
        out.addAll(_keyValue(label, value, w, bold));
      case SeparatorBlock():
        out.add(TextLine('-' * w));
      case ItemHeaderBlock():
        out.add(TextLine(columns(['Qty', 'Rate', 'Disc', 'Amount'], itemWidths(w))!, bold: true));
      case ItemRowBlock(:final name, :final hsn, :final qty, :final rate, :final disc, :final amount):
        for (final l in wrapText(hsn.isEmpty ? name : '$name (HSN $hsn)', w)) {
          out.add(TextLine(l));
        }
        final row = columns([qty, rate, disc, amount], itemWidths(w));
        if (row != null) {
          out.add(TextLine(row));
        } else {
          // Very long numbers: one per line rather than overflowing.
          out.addAll(_keyValue('Qty', qty, w, false));
          out.addAll(_keyValue('Rate', rate, w, false));
          if (disc.isNotEmpty) out.addAll(_keyValue('Disc', disc, w, false));
          out.addAll(_keyValue('Amount', amount, w, false));
        }
      case TaxTableBlock(:final igst, :final rows):
        final widths = taxWidths(w, igst: igst);
        final header = columns(igst ? ['Rate', 'Taxable', 'IGST'] : ['Rate', 'Taxable', 'CGST', 'SGST'], widths) ??
            columns(igst ? ['%', 'Value', 'IGST'] : ['%', 'Value', 'CGST', 'SGST'], widths) ??
            'Tax';
        out.add(TextLine(header, bold: true));
        for (final r in rows) {
          final cells = igst ? [r.rate, r.taxable, r.igst] : [r.rate, r.taxable, r.cgst, r.sgst];
          final row = columns(cells, widths);
          if (row != null) {
            out.add(TextLine(row));
          } else {
            out.add(TextLine('${r.rate}:'));
            out.addAll(_keyValue('Taxable', r.taxable, w, false));
            if (igst) {
              out.addAll(_keyValue('IGST', r.igst, w, false));
            } else {
              out.addAll(_keyValue('CGST', r.cgst, w, false));
              out.addAll(_keyValue('SGST', r.sgst, w, false));
            }
          }
        }
    }
  }
  return out;
}

BillBlock _printable(BillBlock b) => switch (b) {
      TextBlock(:final text, :final align, :final bold, :final large) => TextBlock(_p(text), align: align, bold: bold, large: large),
      WrappedTextBlock(:final text, :final bold) => WrappedTextBlock(_p(text), bold: bold),
      KeyValueBlock(:final label, :final value, :final bold) => KeyValueBlock(_p(label), _p(value), bold: bold),
      ItemRowBlock(:final name, :final hsn, :final qty, :final rate, :final disc, :final amount) =>
        ItemRowBlock(name: _p(name), hsn: _p(hsn), qty: _p(qty), rate: _p(rate), disc: _p(disc), amount: _p(amount)),
      _ => b,
    };

