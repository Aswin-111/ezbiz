// ESC/POS byte builder (text, styles, images, cut). Pure Dart: tests compare
// bytes exactly.
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const esc = 0x1B;
const gs = 0x1D;
const lf = 0x0A;

enum PosAlign { left, center, right }

/// Printer text is plain ASCII: "₹" → "Rs.", common accented Latin letters
/// lose their accents, typographic punctuation becomes ASCII. Returns null
/// when other non-ASCII text remains (e.g. Malayalam): that line is printed
/// as a small image instead (see bill_raster.dart).
String? toPrinterAscii(String text) {
  final buf = StringBuffer();
  for (final rune in text.runes) {
    if (rune < 0x80) {
      buf.writeCharCode(rune);
      continue;
    }
    final mapped = _asciiMap[rune];
    if (mapped == null) return null;
    buf.write(mapped);
  }
  return buf.toString();
}

const Map<int, String> _asciiMap = {
  0x20B9: 'Rs.', // ₹
  0x00A0: ' ', 0x2013: '-', 0x2014: '-', 0x2018: "'", 0x2019: "'", 0x201C: '"', 0x201D: '"', 0x2022: '*', 0x00B7: '.',
  0x2026: '...', 0x00D7: 'x', 0x00B0: 'o',
  0x00E0: 'a', 0x00E1: 'a', 0x00E2: 'a', 0x00E4: 'a', 0x00E7: 'c', 0x00E8: 'e', 0x00E9: 'e', 0x00EA: 'e', 0x00EB: 'e',
  0x00EC: 'i', 0x00ED: 'i', 0x00EE: 'i', 0x00EF: 'i', 0x00F1: 'n', 0x00F2: 'o', 0x00F3: 'o', 0x00F4: 'o', 0x00F6: 'o',
  0x00F9: 'u', 0x00FA: 'u', 0x00FB: 'u', 0x00FC: 'u', 0x00C0: 'A', 0x00C1: 'A', 0x00C9: 'E', 0x00D1: 'N', 0x00D3: 'O', 0x00DC: 'U',
};

class EscPos {
  final BytesBuilder _b = BytesBuilder(copy: false);

  Uint8List get bytes => _b.toBytes();
  int get length => _b.length;

  EscPos raw(List<int> data) {
    _b.add(data);
    return this;
  }

  EscPos init() => raw([esc, 0x40]); // ESC @
  EscPos align(PosAlign a) => raw([esc, 0x61, a.index]); // ESC a n
  EscPos bold(bool on) => raw([esc, 0x45, on ? 1 : 0]); // ESC E n
  /// GS ! n — 0x11 = double width + double height, 0x00 = normal.
  EscPos doubleSize(bool on) => raw([gs, 0x21, on ? 0x11 : 0x00]);
  EscPos lineSpacing(int dots) => raw([esc, 0x33, dots.clamp(0, 255)]); // ESC 3 n
  EscPos defaultLineSpacing() => raw([esc, 0x32]); // ESC 2

  /// ASCII text + LF. Callers convert with [toPrinterAscii] first.
  EscPos line(String ascii) {
    _b.add(ascii.codeUnits.map((c) => c < 0x80 ? c : 0x3F).toList());
    _b.addByte(lf);
    return this;
  }

  EscPos feed(int lines) => lines <= 0 ? this : raw([esc, 0x64, lines.clamp(1, 255)]); // ESC d n

  /// GS V 65 0 (full) / GS V 66 0 (partial): feed to the cutter and cut.
  EscPos cut({required bool partial}) => raw([gs, 0x56, partial ? 0x42 : 0x41, 0]);

  /// GS v 0: raster bit image, sent in bands of at most 255 rows (many
  /// printers cap the height of one command).
  EscPos raster(Mono image) {
    final widthBytes = (image.width + 7) >> 3;
    for (var top = 0; top < image.height; top += 255) {
      final h = (image.height - top).clamp(0, 255);
      raw([gs, 0x76, 0x30, 0, widthBytes & 0xFF, widthBytes >> 8, h & 0xFF, h >> 8]);
      final band = Uint8List(widthBytes * h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < image.width; x++) {
          if (image.black(x, top + y)) band[y * widthBytes + (x >> 3)] |= 0x80 >> (x & 7);
        }
      }
      raw(band);
    }
    return this;
  }

  /// ESC * 33: 24-dot double-density bit image, one stripe per line.
  EscPos bitImage(Mono image) {
    lineSpacing(24);
    for (var top = 0; top < image.height; top += 24) {
      raw([esc, 0x2A, 33, image.width & 0xFF, image.width >> 8]);
      final stripe = Uint8List(image.width * 3);
      for (var x = 0; x < image.width; x++) {
        for (var k = 0; k < 3; k++) {
          var byte = 0;
          for (var bit = 0; bit < 8; bit++) {
            final y = top + k * 8 + bit;
            if (y < image.height && image.black(x, y)) byte |= 0x80 >> bit;
          }
          stripe[x * 3 + k] = byte;
        }
      }
      raw(stripe);
      _b.addByte(lf);
    }
    return defaultLineSpacing();
  }
}

/// A strictly 1-bit image (true = black dot).
class Mono {
  final int width;
  final int height;
  final List<bool> dots;
  Mono(this.width, this.height, this.dots) : assert(dots.length == width * height);

  bool black(int x, int y) => dots[y * width + x];

  /// From any image: scaled down to at most [maxWidth] dots, transparent →
  /// white, then 1-bit by Floyd–Steinberg dithering (photos/logos) or a hard
  /// threshold (text).
  factory Mono.from(img.Image source, {required int maxWidth, bool dither = true}) {
    var im = source;
    if (im.width > maxWidth) im = img.copyResize(im, width: maxWidth);
    final w = im.width, h = im.height;
    final lum = List<double>.filled(w * h, 255);
    for (final p in im) {
      final a = p.aNormalized;
      lum[p.y * w + p.x] = (p.luminance * a + 255 * (1 - a)).toDouble();
    }
    final dots = List<bool>.filled(w * h, false);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        final old = lum[i];
        final black = old < 128;
        dots[i] = black;
        if (!dither) continue;
        final err = old - (black ? 0 : 255);
        if (x + 1 < w) lum[i + 1] += err * 7 / 16;
        if (y + 1 < h) {
          if (x > 0) lum[i + w - 1] += err * 3 / 16;
          lum[i + w] += err * 5 / 16;
          if (x + 1 < w) lum[i + w + 1] += err * 1 / 16;
        }
      }
    }
    return Mono(w, h, dots);
  }

  /// Exactly [width] wide (centred on white), for full-width images.
  Mono padTo(int width) {
    if (width <= this.width) return this;
    final left = (width - this.width) ~/ 2;
    final out = List<bool>.filled(width * height, false);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < this.width; x++) {
        out[y * width + left + x] = black(x, y);
      }
    }
    return Mono(width, height, out);
  }
}
