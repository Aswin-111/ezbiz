// BillDocument → ESC/POS bytes for the configured printer.
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/printing/bill_raster.dart';
import 'package:ezbiz/printing/escpos.dart';
import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/printing/text_layout.dart';
import 'package:flutter/painting.dart' show TextAlign;
import 'package:image/image.dart' as img;

/// Sends a 1-bit image with the chosen command (off → raster for full-bill
/// images, nothing for logos).
void emitImage(EscPos p, Mono mono, LogoCommand command) {
  if (command == LogoCommand.bitImage) {
    p.bitImage(mono);
  } else {
    p.raster(mono);
  }
}

/// Logo: decoded, scaled to the printable dots and dithered to 1-bit.
Mono? logoMono(Uint8List png, int dots) {
  final decoded = img.decodeImage(png);
  if (decoded == null) return null;
  return Mono.from(decoded, maxWidth: dots, dither: true);
}

EscPos _finish(EscPos p, PrinterSettings s) {
  p.feed(s.feedLines);
  if (s.cut != PaperCut.none) p.cut(partial: s.cut == PaperCut.partial);
  return p;
}

/// The bytes for one copy of a bill.
Future<Uint8List> renderBillBytes(BillDocument doc, PrinterSettings s) async {
  final p = EscPos()..init();
  if (s.mode == PrintMode.image) {
    final mono = await renderBillImage(doc, dots: s.dots);
    p.align(PosAlign.center);
    emitImage(p, mono, s.logo == LogoCommand.bitImage ? LogoCommand.bitImage : LogoCommand.raster);
    p.align(PosAlign.left);
    return _finish(p, s).bytes;
  }
  await writeTextLines(p, layoutBill(doc, s.charsPerLine), s);
  return _finish(p, s).bytes;
}

/// Text mode: printer fonts. A line that still has non-ASCII text after
/// "₹" → "Rs." and accent folding (e.g. Malayalam) is printed as a small
/// image of that line.
Future<void> writeTextLines(EscPos p, List<PrintLine> lines, PrinterSettings s) async {
  for (final line in lines) {
    switch (line) {
      case ImageLine(:final png):
        if (s.logo == LogoCommand.off) continue;
        final mono = logoMono(png, s.dots);
        if (mono == null) continue;
        p.align(PosAlign.center);
        emitImage(p, mono, s.logo);
        p.align(PosAlign.left);
      case TextLine(:final text, :final align, :final bold, :final doubleSize):
        final ascii = toPrinterAscii(text);
        p.align(align);
        if (ascii == null) {
          final mono = await renderTextLine(
            text,
            dots: s.dots,
            chars: s.charsPerLine,
            bold: bold,
            doubleSize: doubleSize,
            align: switch (align) { PosAlign.center => TextAlign.center, PosAlign.right => TextAlign.right, _ => TextAlign.left },
          );
          emitImage(p, mono, s.logo == LogoCommand.bitImage ? LogoCommand.bitImage : LogoCommand.raster);
        } else {
          if (bold) p.bold(true);
          if (doubleSize) p.doubleSize(true);
          p.line(ascii);
          if (doubleSize) p.doubleSize(false);
          if (bold) p.bold(false);
        }
        if (align != PosAlign.left) p.align(PosAlign.left);
    }
  }
}
