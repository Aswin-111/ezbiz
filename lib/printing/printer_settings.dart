// Per-device receipt printer settings (Stage 3). Every printer differs, so
// everything is a setting with defaults that work on most 58/80 mm ESC/POS
// printers.
import 'dart:convert';

import 'package:ezbiz/helper/num_parse.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kPrinterSettingsKey = 'printer_settings';

enum PrinterConnection { bluetooth, network }

enum PrintMode { text, image }

enum LogoCommand { raster, bitImage, off }

enum PaperCut { none, partial, full }

class PrinterSettings {
  final PrinterConnection connection;
  final String name; // Bluetooth device name or a label for a network printer
  final String address; // Bluetooth MAC
  final String host; // network printer IP / host name
  final int port; // raw TCP, usually 9100
  final int paperMm; // 58 or 80
  final int charsPerLine; // 24–64
  final int dots; // printable dots per line
  final PrintMode mode;
  final LogoCommand logo;
  final PaperCut cut;
  final int feedLines; // blank lines before the cut
  final int chunkSize; // bytes per write
  final int chunkPauseMs; // pause between writes

  const PrinterSettings({
    this.connection = PrinterConnection.bluetooth,
    this.name = '',
    this.address = '',
    this.host = '',
    this.port = 9100,
    this.paperMm = 80,
    this.charsPerLine = 48,
    this.dots = 576,
    this.mode = PrintMode.text,
    this.logo = LogoCommand.raster,
    this.cut = PaperCut.partial,
    this.feedLines = 4,
    this.chunkSize = 256,
    this.chunkPauseMs = 20,
  });

  static int defaultChars(int mm) => mm == 58 ? 32 : 48;
  static int defaultDots(int mm) => mm == 58 ? 384 : 576;

  /// A printer is set up when it can be reached.
  bool get isConfigured => connection == PrinterConnection.bluetooth ? address.isNotEmpty : host.isNotEmpty;

  String get label => connection == PrinterConnection.bluetooth
      ? (name.isNotEmpty ? '$name ($address)' : address)
      : '${name.isNotEmpty ? '$name ' : ''}$host:$port';

  PrinterSettings copyWith({
    PrinterConnection? connection,
    String? name,
    String? address,
    String? host,
    int? port,
    int? paperMm,
    int? charsPerLine,
    int? dots,
    PrintMode? mode,
    LogoCommand? logo,
    PaperCut? cut,
    int? feedLines,
    int? chunkSize,
    int? chunkPauseMs,
  }) =>
      PrinterSettings(
        connection: connection ?? this.connection,
        name: name ?? this.name,
        address: address ?? this.address,
        host: host ?? this.host,
        port: port ?? this.port,
        paperMm: paperMm ?? this.paperMm,
        charsPerLine: charsPerLine ?? this.charsPerLine,
        dots: dots ?? this.dots,
        mode: mode ?? this.mode,
        logo: logo ?? this.logo,
        cut: cut ?? this.cut,
        feedLines: feedLines ?? this.feedLines,
        chunkSize: chunkSize ?? this.chunkSize,
        chunkPauseMs: chunkPauseMs ?? this.chunkPauseMs,
      ).normalised();

  /// Paper width change: chars and dots follow the new width's defaults.
  PrinterSettings withPaper(int mm) => copyWith(paperMm: mm, charsPerLine: defaultChars(mm), dots: defaultDots(mm));

  PrinterSettings forgetPrinter() => PrinterSettings(
        paperMm: paperMm,
        charsPerLine: charsPerLine,
        dots: dots,
        mode: mode,
        logo: logo,
        cut: cut,
        feedLines: feedLines,
        chunkSize: chunkSize,
        chunkPauseMs: chunkPauseMs,
      );

  PrinterSettings normalised() => PrinterSettings(
        connection: connection,
        name: name,
        address: address.trim(),
        host: host.trim(),
        port: port.clamp(1, 65535),
        paperMm: paperMm == 58 ? 58 : 80,
        charsPerLine: charsPerLine.clamp(24, 64),
        dots: dots.clamp(200, 832),
        mode: mode,
        logo: logo,
        cut: cut,
        feedLines: feedLines.clamp(0, 10),
        chunkSize: chunkSize.clamp(16, 4096),
        chunkPauseMs: chunkPauseMs.clamp(0, 1000),
      );

  Map<String, dynamic> toJson() => {
        'connection': connection.name,
        'name': name,
        'address': address,
        'host': host,
        'port': port,
        'paper_mm': paperMm,
        'chars_per_line': charsPerLine,
        'dots': dots,
        'mode': mode.name,
        'logo': logo.name,
        'cut': cut.name,
        'feed_lines': feedLines,
        'chunk_size': chunkSize,
        'chunk_pause_ms': chunkPauseMs,
      };

  factory PrinterSettings.fromJson(Object? json) {
    if (json is! Map) return const PrinterSettings();
    T pick<T extends Enum>(List<T> values, Object? v, T fallback) =>
        values.firstWhere((e) => e.name == asText(v), orElse: () => fallback);
    final mm = asInt(json['paper_mm'], fallback: 80) == 58 ? 58 : 80;
    return PrinterSettings(
      connection: pick(PrinterConnection.values, json['connection'], PrinterConnection.bluetooth),
      name: asText(json['name']),
      address: asText(json['address']),
      host: asText(json['host']),
      port: asInt(json['port'], fallback: 9100),
      paperMm: mm,
      charsPerLine: asInt(json['chars_per_line'], fallback: defaultChars(mm)),
      dots: asInt(json['dots'], fallback: defaultDots(mm)),
      mode: pick(PrintMode.values, json['mode'], PrintMode.text),
      logo: pick(LogoCommand.values, json['logo'], LogoCommand.raster),
      cut: pick(PaperCut.values, json['cut'], PaperCut.partial),
      feedLines: asInt(json['feed_lines'], fallback: 4),
      chunkSize: asInt(json['chunk_size'], fallback: 256),
      chunkPauseMs: asInt(json['chunk_pause_ms'], fallback: 20),
    ).normalised();
  }

  static Future<PrinterSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(kPrinterSettingsKey);
    if (s == null || s.isEmpty) {
      // Start from the paper width chosen in Stage 2 settings, if any.
      final mm = prefs.getInt('bill_paper_mm') == 58 ? 58 : 80;
      return const PrinterSettings().withPaper(mm);
    }
    try {
      return PrinterSettings.fromJson(jsonDecode(s));
    } catch (_) {
      return const PrinterSettings();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kPrinterSettingsKey, jsonEncode(toJson()));
    await prefs.setInt('bill_paper_mm', paperMm); // the PDF uses the same width
  }
}
