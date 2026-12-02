// Image-mode printing: paints a BillDocument (or one text line) with the
// bundled Roboto font, so "₹" and any script print exactly as on screen,
// then converts it to a strictly 1-bit image for the printer.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/printing/escpos.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

const _family = 'BillRoboto';
Future<void>? _fontLoad;

Future<void> _ensureFont() => _fontLoad ??= () async {
      final loader = FontLoader(_family)
        ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
      await loader.load();
    }();

class _Op {
  final double height;
  final void Function(Canvas c, double y) paint;
  _Op(this.height, this.paint);
}

TextPainter _tp(String text, double size, {bool bold = false, TextAlign align = TextAlign.left, double? width}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: _family, fontSize: size, color: const Color(0xFF000000), fontWeight: bold ? FontWeight.bold : FontWeight.normal),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  );
  tp.layout(minWidth: width ?? 0, maxWidth: width ?? double.infinity);
  return tp;
}

Future<ui.Image> _monoToImage(Mono m) {
  final rgba = Uint8List(m.width * m.height * 4);
  for (var i = 0; i < m.dots.length; i++) {
    final v = m.dots[i] ? 0 : 255;
    rgba[i * 4] = v;
    rgba[i * 4 + 1] = v;
    rgba[i * 4 + 2] = v;
    rgba[i * 4 + 3] = 255;
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, m.width, m.height, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}

Future<img.Image> _toImage(List<_Op> ops, int width) async {
  final height = ops.fold<double>(0, (a, o) => a + o.height).ceil().clamp(1, 60000);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..color = const Color(0xFFFFFFFF));
  var y = 0.0;
  for (final o in ops) {
    o.paint(canvas, y);
    y += o.height;
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  return img.Image.fromBytes(width: width, height: height, bytes: data!.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
}

/// One text line (e.g. a company name in Malayalam) as a 1-bit image
/// [dots] wide, at the printer's normal (or double) text size.
Future<Mono> renderTextLine(String text, {required int dots, required int chars, bool bold = false, bool doubleSize = false, TextAlign align = TextAlign.left}) async {
  await _ensureFont();
  final size = dots / chars * 1.7 * (doubleSize ? 2 : 1);
  final tp = _tp(text, size, bold: bold, align: align, width: dots.toDouble());
  final image = await _toImage([_Op(tp.height + 2, (c, y) => tp.paint(c, Offset(0, y + 1)))], dots);
  return Mono.from(image, maxWidth: dots, dither: false);
}

/// The whole bill as a 1-bit image exactly [dots] wide.
Future<Mono> renderBillImage(BillDocument doc, {required int dots}) async {
  await _ensureFont();
  final w = dots.toDouble();
  final base = dots / 24; // 576 dots → 24 px, 384 → 16 px
  final ops = <_Op>[];

  _Op cells(List<String> texts, List<double> fractions, {bool bold = false}) {
    final painters = <(TextPainter, double)>[];
    var x = 0.0;
    for (var i = 0; i < texts.length; i++) {
      final cw = w * fractions[i];
      painters.add((_tp(texts[i], base, bold: bold, align: i == 0 ? TextAlign.left : TextAlign.right, width: cw), x));
      x += cw;
    }
    final h = painters.fold<double>(0, (a, p) => a > p.$1.height ? a : p.$1.height);
    return _Op(h, (c, y) {
      for (final (tp, px) in painters) {
        tp.paint(c, Offset(px, y));
      }
    });
  }

  for (final b in doc.blocks) {
    switch (b) {
      case LogoBlock(:final bytes):
        // Dithered at its printed size first (like text mode's logo): the
        // whole bill is thresholded below, which would drop every mid-grey.
        final decoded = img.decodeImage(bytes);
        if (decoded == null) break;
        final im = await _monoToImage(Mono.from(decoded, maxWidth: dots, dither: true));
        final dw = im.width.toDouble(), dh = im.height.toDouble();
        ops.add(_Op(dh + base / 2, (c, y) {
          c.drawImage(im, Offset(((w - dw) / 2).floorToDouble(), y.floorToDouble()), Paint()..filterQuality = FilterQuality.none);
        }));
      case TextBlock(:final text, :final align, :final bold, :final large):
        final tp = _tp(text, large ? base * 1.4 : base,
            bold: bold || large, width: w, align: switch (align) { BillAlign.center => TextAlign.center, BillAlign.right => TextAlign.right, _ => TextAlign.left });
        ops.add(_Op(tp.height, (c, y) => tp.paint(c, Offset(0, y))));
      case WrappedTextBlock(:final text, :final bold):
        final tp = _tp(text, base, bold: bold, width: w);
        ops.add(_Op(tp.height, (c, y) => tp.paint(c, Offset(0, y))));
      case KeyValueBlock(:final label, :final value, :final bold):
        ops.add(cells([label, value], [0.6, 0.4], bold: bold));
      case SeparatorBlock():
        ops.add(_Op(base * 0.8, (c, y) {
          c.drawLine(Offset(0, y + base * 0.4), Offset(w, y + base * 0.4), Paint()
            ..color = const Color(0xFF000000)
            ..strokeWidth = 2);
        }));
      case ItemHeaderBlock():
        ops.add(cells(['Qty', 'Rate', 'Disc', 'Amount'], [0.3, 0.25, 0.15, 0.3], bold: true));
      case ItemRowBlock(:final name, :final hsn, :final qty, :final rate, :final disc, :final amount):
        final tp = _tp(hsn.isEmpty ? name : '$name (HSN $hsn)', base, width: w);
        ops.add(_Op(tp.height, (c, y) => tp.paint(c, Offset(0, y))));
        ops.add(cells([qty, rate, disc, amount], [0.3, 0.25, 0.15, 0.3]));
      case TaxTableBlock(:final igst, :final rows):
        final f = igst ? [0.2, 0.4, 0.4] : [0.16, 0.32, 0.26, 0.26];
        ops.add(cells(igst ? ['Rate', 'Taxable', 'IGST'] : ['Rate', 'Taxable', 'CGST', 'SGST'], f, bold: true));
        for (final r in rows) {
          ops.add(cells(igst ? [r.rate, r.taxable, r.igst] : [r.rate, r.taxable, r.cgst, r.sgst], f));
        }
    }
  }
  final image = await _toImage(ops, dots);
  return Mono.from(image, maxWidth: dots, dither: false).padTo(dots);
}
