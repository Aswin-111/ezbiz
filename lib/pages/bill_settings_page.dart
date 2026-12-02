// Device settings for bills: logo, paper, receipt printer and test prints.

import 'package:ezbiz/billing/device_settings.dart';
import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/printing/printer_transport.dart';
import 'package:ezbiz/printing/test_prints.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;

typedef ImageBytesPicker = Future<Uint8List?> Function();

Future<Uint8List?> pickFromGallery() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  return file?.readAsBytes();
}

const kNothingPrintedHint =
    'Nothing printed? The printer may be in label (TSPL) mode or may not support ESC/POS. '
    'Switch it to receipt mode (see its manual), or use Share PDF instead.';
const kBluetoothPermissionReason = 'Bluetooth permission is needed to find and use your receipt printer.';

class BillSettingsPage extends StatefulWidget {
  const BillSettingsPage({super.key, this.settings, this.pickImage, this.printer, this.platform});
  final DeviceBillSettings? settings;
  final ImageBytesPicker? pickImage;
  final PrinterService? printer;
  final PrinterPlatform? platform;

  @override
  State<BillSettingsPage> createState() => _BillSettingsPageState();
}

class _BillSettingsPageState extends State<BillSettingsPage> {
  late final DeviceBillSettings _device = widget.settings ?? DeviceBillSettings();
  late final PrinterService _printer = widget.printer ?? PrinterService();
  late final PrinterPlatform _platform = widget.platform ?? const DevicePrinterPlatform();
  Uint8List? _logo;
  PrinterSettings _s = const PrinterSettings();
  bool _busy = false;
  final _host = TextEditingController();
  final _port = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final logo = await _device.logo();
    final s = await PrinterSettings.load();
    if (!mounted) return;
    setState(() {
      _logo = logo;
      _s = s;
      _host.text = s.host;
      _port.text = '${s.port}';
    });
  }

  Future<void> _update(PrinterSettings s) async {
    setState(() => _s = s);
    await s.save();
  }

  void _snack(String text, {VoidCallback? retry, SnackBarAction? action}) {
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 6),
      action: action ?? (retry == null ? null : SnackBarAction(label: 'Retry', onPressed: retry)),
    ));
  }

  // ---- logo ----
  Future<void> _pickLogo() async {
    setState(() => _busy = true);
    try {
      final raw = await (widget.pickImage ?? pickFromGallery)();
      if (raw == null) return;
      final png = await _device.saveLogo(raw);
      if (!mounted) return;
      if (png == null) {
        _snack('That file is not an image.');
        return;
      }
      setState(() => _logo = png);
    } catch (e) {
      if (mounted) _snack('Could not use that image: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeLogo() async {
    await _device.removeLogo();
    if (mounted) setState(() => _logo = null);
  }

  // ---- printer ----
  Future<bool> _bluetoothAllowed() async {
    final ok = await _platform.ensureBluetoothPermission();
    if (!ok && mounted) {
      _snack(kBluetoothPermissionReason, action: SnackBarAction(label: 'Open settings', onPressed: openAppSettings));
    }
    return ok;
  }

  Future<void> _choosePrinter() async {
    if (!await _bluetoothAllowed()) return;
    List<PairedPrinter> list;
    try {
      list = await _platform.pairedPrinters();
    } on PrintFailure catch (e) {
      if (mounted) _snack(e.message, retry: _choosePrinter);
      return;
    } catch (e) {
      if (mounted) _snack('Could not list Bluetooth printers: $e', retry: _choosePrinter);
      return;
    }
    if (!mounted) return;
    final picked = await showDialog<PairedPrinter>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Choose printer'),
        children: [
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No paired devices. Pair the printer in Android Bluetooth settings first (PIN is often 0000 or 1234).'),
            ),
          for (final d in list)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, d),
              child: ListTile(title: Text(d.name.isEmpty ? d.address : d.name), subtitle: Text(d.address)),
            ),
        ],
      ),
    );
    if (picked != null) {
      await _update(_s.copyWith(connection: PrinterConnection.bluetooth, name: picked.name, address: picked.address));
    }
  }

  Future<void> _saveNetwork() async {
    final port = int.tryParse(_port.text.trim()) ?? 9100;
    await _update(_s.copyWith(connection: PrinterConnection.network, host: _host.text.trim(), port: port));
    if (mounted) _snack('Network printer saved');
  }

  Future<void> _forget() async {
    await _update(_s.forgetPrinter());
    _host.clear();
    _port.text = '9100';
    if (mounted) _snack('Printer forgotten');
  }

  Future<void> _testPrint(Future<Uint8List?> Function() build) async {
    if (!_s.isConfigured) {
      _snack('Choose a printer first.');
      return;
    }
    if (_s.connection == PrinterConnection.bluetooth && !await _bluetoothAllowed()) return;
    setState(() => _busy = true);
    try {
      final bytes = await build();
      if (bytes == null) {
        if (mounted) _snack('Choose a logo first.');
        return;
      }
      await _printer.printJobs(_s, [bytes]);
      if (mounted) _snack('Sent to the printer. $kNothingPrintedHint');
    } on PrintFailure catch (e) {
      if (mounted) _snack(e.message, retry: () => _testPrint(build));
    } catch (e) {
      if (mounted) _snack('Printing failed: $e', retry: () => _testPrint(build));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _number(String label, int value, int min, int max, PrinterSettings Function(int) apply, {Key? key}) {
    return TextFormField(
      key: key,
      initialValue: '$value',
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: '$label ($min–$max)', isDense: true, border: const OutlineInputBorder()),
      onFieldSubmitted: (t) {
        final n = int.tryParse(t);
        if (n != null) _update(apply(n.clamp(min, max)));
      },
      onChanged: (t) {
        final n = int.tryParse(t);
        if (n != null && n >= min && n <= max) _update(apply(n));
      },
    );
  }

  Widget _segmented<T>(Key key, T value, Map<T, String> options, void Function(T) onChanged) => SegmentedButton<T>(
        key: key,
        segments: [for (final e in options.entries) ButtonSegment(value: e.key, label: Text(e.value))],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      );

  static const _title = TextStyle(fontSize: 16, fontWeight: FontWeight.bold);

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        // ---- logo ----
        const Text('Bill logo', style: _title),
        const SizedBox(height: 8),
        Container(
          height: 120,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: Colors.black26), color: Colors.white),
          child: _logo == null ? const Text('No logo', key: Key('no-logo')) : Image.memory(_logo!, key: const Key('logo-preview'), fit: BoxFit.contain),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: ElevatedButton(key: const Key('pick-logo'), onPressed: _busy ? null : _pickLogo, child: Text(_logo == null ? 'Choose logo' : 'Change logo')),
          ),
          if (_logo != null) ...[
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(key: const Key('remove-logo'), onPressed: _removeLogo, child: const Text('Remove'))),
          ],
        ]),

        // ---- printer ----
        const SizedBox(height: 24),
        const Text('Printer', style: _title),
        const SizedBox(height: 8),
        _segmented(const Key('connection'), s.connection, const {PrinterConnection.bluetooth: 'Bluetooth', PrinterConnection.network: 'Wi-Fi / LAN'},
            (v) => _update(s.copyWith(connection: v))),
        const SizedBox(height: 8),
        Text(s.isConfigured ? s.label : 'No printer chosen', key: const Key('printer-label')),
        const SizedBox(height: 8),
        if (s.connection == PrinterConnection.bluetooth)
          ElevatedButton(key: const Key('choose-printer'), onPressed: _busy ? null : _choosePrinter, child: const Text('Choose Bluetooth printer'))
        else ...[
          TextField(key: const Key('printer-host'), controller: _host, decoration: const InputDecoration(labelText: 'Printer IP address', isDense: true, border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(
            key: const Key('printer-port'),
            controller: _port,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Port (usually 9100)', isDense: true, border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          ElevatedButton(key: const Key('save-network'), onPressed: _saveNetwork, child: const Text('Save network printer')),
        ],
        if (s.isConfigured) TextButton(key: const Key('forget-printer'), onPressed: _forget, child: const Text('Forget printer')),

        // ---- paper ----
        const SizedBox(height: 16),
        const Text('Paper', style: _title),
        const SizedBox(height: 8),
        _segmented(const Key('paper-width'), s.paperMm, const {58: '58 mm', 80: '80 mm'}, (v) => _update(s.withPaper(v))),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _number('Characters per line', s.charsPerLine, 24, 64, (n) => _s.copyWith(charsPerLine: n), key: ValueKey('cpl-${s.paperMm}'))),
          const SizedBox(width: 8),
          Expanded(child: _number('Printable dots', s.dots, 200, 832, (n) => _s.copyWith(dots: n), key: ValueKey('dots-${s.paperMm}'))),
        ]),

        // ---- print style ----
        const SizedBox(height: 16),
        const Text('Print mode', style: _title),
        const SizedBox(height: 8),
        _segmented(const Key('print-mode'), s.mode, const {PrintMode.text: 'Text (fast)', PrintMode.image: 'Image'}, (v) => _update(s.copyWith(mode: v))),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Text uses printer fonts (₹ prints as Rs.). Image looks the same on every printer and prints any language, but is slower.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
        ),
        const SizedBox(height: 12),
        const Text('Logo command'),
        const SizedBox(height: 4),
        _segmented(const Key('logo-command'), s.logo, const {LogoCommand.raster: 'Raster (GS v 0)', LogoCommand.bitImage: 'Bit image (ESC *)', LogoCommand.off: 'Off'},
            (v) => _update(s.copyWith(logo: v))),
        const SizedBox(height: 12),
        const Text('Paper cut'),
        const SizedBox(height: 4),
        _segmented(const Key('paper-cut'), s.cut, const {PaperCut.none: 'None', PaperCut.partial: 'Partial', PaperCut.full: 'Full'}, (v) => _update(s.copyWith(cut: v))),
        const SizedBox(height: 8),
        _number('Blank lines before cut', s.feedLines, 0, 10, (n) => _s.copyWith(feedLines: n)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _number('Chunk size (bytes)', s.chunkSize, 16, 4096, (n) => _s.copyWith(chunkSize: n))),
          const SizedBox(width: 8),
          Expanded(child: _number('Pause (ms)', s.chunkPauseMs, 0, 1000, (n) => _s.copyWith(chunkPauseMs: n))),
        ]),

        // ---- test prints ----
        const SizedBox(height: 24),
        const Text('Test prints', style: _title),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(key: const Key('test-ruler'), onPressed: _busy ? null : () => _testPrint(() async => widthRuler(_s)), child: const Text('Width ruler')),
          OutlinedButton(key: const Key('test-styles'), onPressed: _busy ? null : () => _testPrint(() async => textStyles(_s)), child: const Text('Text styles')),
          OutlinedButton(key: const Key('test-logo'), onPressed: _busy ? null : () => _testPrint(() async => logoTest(_s, _logo)), child: const Text('Logo')),
          OutlinedButton(key: const Key('test-image'), onPressed: _busy ? null : () => _testPrint(() => imageSample(_s)), child: const Text('Image mode')),
          OutlinedButton(key: const Key('test-cut'), onPressed: _busy ? null : () => _testPrint(() async => cutTest(_s)), child: const Text('Cut')),
          for (final g in const ['R', 'C', 'N'])
            OutlinedButton(
              key: Key('test-bill-$g'),
              onPressed: _busy ? null : () => _testPrint(() => sampleBill(_s, g, logo: _logo)),
              child: Text('Sample bill $g'),
            ),
        ]),
        const Padding(padding: EdgeInsets.only(top: 12), child: Text(kNothingPrintedHint, key: Key('nothing-printed-hint'), style: TextStyle(fontSize: 12, color: Colors.black54))),
      ]),
    );
  }
}
