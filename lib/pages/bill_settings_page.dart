// Device settings for bills (design_spec.md §6.14): printer card (printer,
// connection, paper width, print mode), Wi-Fi printer address, logo, test
// prints, and an "Advanced" row to the technical fields.

import 'package:ezbiz/billing/device_settings.dart';
import 'package:ezbiz/pages/printer_advanced_page.dart';
import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/printing/printer_transport.dart';
import 'package:ezbiz/printing/test_prints.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;
import 'package:phosphor_flutter/phosphor_flutter.dart';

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

  Future<void> _openAdvanced() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PrinterAdvancedPage(settings: _s, onChanged: _update)));
  }

  // ---- layout ----
  static const _onTeal = Color(0xE6FFFFFF);
  static const _onTealSoft = Color(0xB3FFFFFF);

  Widget _section(String text, {String? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 22, AppSpace.gutter, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(text, style: AppType.overline)),
          if (trailing != null) Text(trailing, style: AppType.meta.copyWith(fontSize: 11, color: AppColors.ink400)),
        ]),
      );

  Widget _gutter(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter), child: child);

  /// A labelled segmented control on the teal card. [key] and the option
  /// labels are what the E2E suite taps.
  Widget _segmented<T>(Key key, String label, T value, Map<T, String> options, void Function(T) onChanged) {
    final values = options.keys.toList();
    return Row(children: [
      SizedBox(width: 72, child: Text(label, style: AppType.meta.copyWith(color: _onTeal))),
      Expanded(
        child: SegmentedTabs(
          key: key,
          dark: true,
          height: 40,
          labels: options.values.toList(),
          index: values.indexOf(value).clamp(0, values.length - 1),
          onChanged: (i) => onChanged(values[i]),
        ),
      ),
    ]);
  }

  Widget _printerTile() => Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: const Color(0x1AFFFFFF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x29FFFFFF)),
        ),
        alignment: Alignment.center,
        child: Image.asset(
          'assets/images/printer.webp',
          width: 46,
          height: 46,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(PhosphorIconsRegular.printer, size: 28, color: AppColors.surface),
        ),
      );

  Widget _cardButton({required Key key, required String label, required VoidCallback? onTap}) => Material(
        color: const Color(0x1FFFFFFF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0x2EFFFFFF))),
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            child: Text(label, style: AppType.meta.copyWith(fontWeight: FontWeight.w700, color: onTap == null ? _onTealSoft : AppColors.surface)),
          ),
        ),
      );

  Widget _printerCard(PrinterSettings s) {
    final bluetooth = s.connection == PrinterConnection.bluetooth;
    final type = bluetooth ? 'Bluetooth' : 'Wi-Fi / LAN';
    return Container(
      key: const Key('printer-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: AppGradients.tealPanel, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _printerTile(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                s.isConfigured ? s.label : 'No printer chosen',
                key: const Key('printer-label'),
                style: AppType.title.copyWith(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.surface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Row(children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: s.isConfigured ? AppColors.teal400 : AppColors.amber400,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: (s.isConfigured ? AppColors.teal400 : AppColors.amber400).withValues(alpha: 0.3), spreadRadius: 3)],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${s.isConfigured ? 'Saved' : 'Not set up'} · $type',
                    style: AppType.meta.copyWith(color: _onTeal),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            ]),
          ),
          if (bluetooth) ...[
            const SizedBox(width: 8),
            _cardButton(key: const Key('choose-printer'), label: s.isConfigured ? 'Change' : 'Choose', onTap: _busy ? null : _choosePrinter),
          ],
        ]),
        const SizedBox(height: 16),
        _segmented(const Key('connection'), 'Connect by', s.connection, const {PrinterConnection.bluetooth: 'Bluetooth', PrinterConnection.network: 'Wi-Fi / LAN'},
            (v) => _update(s.copyWith(connection: v))),
        const SizedBox(height: 10),
        _segmented(const Key('paper-width'), 'Paper', s.paperMm, const {58: '58 mm', 80: '80 mm'}, (v) => _update(s.withPaper(v))),
        const SizedBox(height: 10),
        _segmented(const Key('print-mode'), 'Print as', s.mode, const {PrintMode.text: 'Text (fast)', PrintMode.image: 'Image'}, (v) => _update(s.copyWith(mode: v))),
        const SizedBox(height: 10),
        Text(
          'Text uses printer fonts (₹ prints as Rs.). Image looks the same on every printer and prints any language, but is slower.',
          style: AppType.meta.copyWith(fontWeight: FontWeight.w500, color: _onTeal),
        ),
        if (s.isConfigured)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('forget-printer'),
              onPressed: _forget,
              style: TextButton.styleFrom(foregroundColor: AppColors.surface, padding: const EdgeInsets.symmetric(horizontal: 8)),
              icon: const Icon(PhosphorIconsRegular.trash, size: 16),
              label: Text('Forget printer', style: AppType.meta.copyWith(fontWeight: FontWeight.w700, color: AppColors.surface)),
            ),
          ),
      ]),
    );
  }

  Widget _networkCard() => AppCard(
        key: const Key('network-card'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: AppColors.teal50, borderRadius: BorderRadius.circular(AppRadius.tile)),
              child: const Icon(PhosphorIconsRegular.wifiHigh, size: 20, color: AppColors.teal700),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Wi-Fi printer', style: AppType.title),
                const SizedBox(height: 2),
                Text('The phone and printer must be on the same Wi-Fi.', style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 3,
              child: AppTextField(
                label: 'Printer IP address',
                fieldKey: const Key('printer-host'),
                controller: _host,
                hint: '192.168.1.50',
                keyboardType: TextInputType.url,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: AppTextField(
                label: 'Port',
                fieldKey: const Key('printer-port'),
                controller: _port,
                hint: '9100',
                keyboardType: TextInputType.number,
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text('The port is usually 9100.', style: AppType.meta.copyWith(fontWeight: FontWeight.w500, color: AppColors.ink400)),
          const SizedBox(height: 12),
          AppButton(key: const Key('save-network'), label: 'Save network printer', size: AppButtonSize.md, onPressed: _saveNetwork),
        ]),
      );

  Widget _logoCard() {
    final logo = _logo;
    return AppCard(
      key: const Key('logo-card'),
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 72,
            height: 52,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: logo == null ? AppColors.surfaceAlt : AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: logo == null ? AppColors.ink400.withValues(alpha: 0.5) : AppColors.line),
            ),
            alignment: Alignment.center,
            child: logo == null
                ? const Icon(PhosphorIconsRegular.imageSquare, key: Key('no-logo'), size: 24, color: AppColors.ink400, semanticLabel: 'No logo')
                : Image.memory(logo, key: const Key('logo-preview'), fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Logo on bills', style: AppType.title.copyWith(fontSize: 14)),
              const SizedBox(height: 2),
              Text(logo == null ? 'No logo yet. It prints at the top of every bill.' : 'Printed at the top of every bill',
                  style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: AppButton(
              key: const Key('pick-logo'),
              label: logo == null ? 'Choose logo' : 'Change logo',
              icon: PhosphorIconsRegular.image,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.md,
              onPressed: _busy ? null : _pickLogo,
            ),
          ),
          if (logo != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                key: const Key('remove-logo'),
                label: 'Remove',
                icon: PhosphorIconsRegular.trash,
                variant: AppButtonVariant.destructive,
                size: AppButtonSize.md,
                onPressed: _removeLogo,
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  Widget _testTile(String key, IconData icon, String label, Future<Uint8List?> Function() build) {
    final enabled = !_busy;
    return Pressable(
      key: Key(key),
      onTap: enabled ? () => _testPrint(build) : null,
      semanticLabel: 'Test print: $label',
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.lineSoft),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 22, color: enabled ? AppColors.teal700 : AppColors.ink400),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: enabled ? AppColors.ink900 : AppColors.ink400),
          ),
        ]),
      ),
    );
  }

  Widget _testGrid() {
    final tiles = [
      _testTile('test-ruler', PhosphorIconsRegular.ruler, 'Width ruler', () async => widthRuler(_s)),
      _testTile('test-styles', PhosphorIconsRegular.textAa, 'Text styles', () async => textStyles(_s)),
      _testTile('test-logo', PhosphorIconsRegular.imageSquare, 'Logo', () async => logoTest(_s, _logo)),
      _testTile('test-cut', PhosphorIconsRegular.scissors, 'Cut', () async => cutTest(_s)),
      _testTile('test-bill-N', PhosphorIconsRegular.receipt, 'Sample bill', () => sampleBill(_s, 'N', logo: _logo)),
      _testTile('test-bill-R', PhosphorIconsRegular.invoice, 'Tax invoice', () => sampleBill(_s, 'R', logo: _logo)),
      _testTile('test-bill-C', PhosphorIconsRegular.fileText, 'Bill of supply', () => sampleBill(_s, 'C', logo: _logo)),
      _testTile('test-image', PhosphorIconsRegular.image, 'Image mode', () => imageSample(_s)),
    ];
    return LayoutBuilder(builder: (context, c) {
      const gap = 10.0;
      final w = (c.maxWidth - gap * 2) / 3;
      return Wrap(spacing: gap, runSpacing: gap, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
    });
  }

  Widget _advancedRow() => AppCard(
        key: const Key('printer-advanced'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        radius: 18,
        onTap: _openAdvanced,
        child: Row(children: [
          const Icon(PhosphorIconsRegular.slidersHorizontal, size: 22, color: AppColors.ink700),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Advanced', style: AppType.title.copyWith(fontSize: 14)),
              const SizedBox(height: 1),
              Text('Characters per line, dots, paper cut, chunk size, logo command',
                  style: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 8),
          const Icon(PhosphorIconsRegular.caretRight, size: 18, color: AppColors.ink400),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(0, 8, 0, 24), children: [
          ScreenHeader(overline: 'Settings', title: 'Printer and bill logo', onBack: () => Navigator.maybePop(context)),
          _section('PRINTER'),
          _gutter(_printerCard(s)),
          if (s.connection == PrinterConnection.network) ...[
            const SizedBox(height: 12),
            _gutter(_networkCard()),
          ],
          const SizedBox(height: 12),
          _gutter(_logoCard()),
          _section('TEST PRINTS', trailing: 'Tap to print one'),
          _gutter(_testGrid()),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
            child: Text(kNothingPrintedHint, key: const Key('nothing-printed-hint'), style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
          ),
          const SizedBox(height: 12),
          _gutter(_advancedRow()),
        ]),
      ),
    );
  }
}
