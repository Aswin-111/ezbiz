// Per-device bill settings: the rep's logo and the receipt paper width.
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kBillLogoPathKey = 'bill_logo_path';
const kBillPaperMmKey = 'bill_paper_mm';

/// Printable width in dots (203 dpi thermal heads): 58 mm → 384, 80 mm → 576.
int paperDots(int paperMm) => paperMm == 58 ? 384 : 576;

/// Scales an image to the receipt width (never wider than the paper, at most
/// a third of it high), converts it to black and white and returns PNG bytes.
/// Returns null when the bytes are not an image.
Uint8List? processLogo(Uint8List raw, int paperMm) {
  final decoded = img.decodeImage(raw);
  if (decoded == null) return null;
  final maxW = paperDots(paperMm);
  final maxH = maxW ~/ 3;
  var image = decoded;
  final scale = [maxW / image.width, maxH / image.height, 1.0].reduce((a, b) => a < b ? a : b);
  if (scale < 1) {
    image = img.copyResize(image, width: (image.width * scale).round(), height: (image.height * scale).round());
  }
  // Transparent pixels become white, then grayscale and a hard threshold.
  final flat = img.Image(width: image.width, height: image.height);
  img.fill(flat, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(flat, image);
  final gray = img.grayscale(flat);
  for (final p in gray) {
    final v = p.luminance < 128 ? 0 : 255;
    p
      ..r = v
      ..g = v
      ..b = v;
  }
  return Uint8List.fromList(img.encodePng(gray));
}

class DeviceBillSettings {
  DeviceBillSettings({Future<Directory> Function()? documentsDir}) : _dir = documentsDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _dir;

  Future<int> paperMm() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(kBillPaperMmKey) == 58 ? 58 : 80;
  }

  Future<void> setPaperMm(int mm) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kBillPaperMmKey, mm == 58 ? 58 : 80);
  }

  /// Processes and stores a picked image. Returns the stored PNG, or null if
  /// the file was not an image.
  Future<Uint8List?> saveLogo(Uint8List raw) async {
    final png = processLogo(raw, await paperMm());
    if (png == null) return null;
    final file = File('${(await _dir()).path}${Platform.pathSeparator}bill_logo.png');
    await file.writeAsBytes(png, flush: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kBillLogoPathKey, file.path);
    return png;
  }

  Future<Uint8List?> logo() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(kBillLogoPathKey);
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<void> removeLogo() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(kBillLogoPathKey);
    await prefs.remove(kBillLogoPathKey);
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }
}
