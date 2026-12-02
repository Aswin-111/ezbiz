// Bill result / reprint screen: preview, Share PDF, Print (Stage 3), Done.
// Bills can't be edited or deleted, so there are no such actions here.
import 'dart:io';
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/billing/bill_pdf.dart';
import 'package:ezbiz/billing/bill_preview.dart';
import 'package:ezbiz/billing/device_settings.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/pages/bill_settings_page.dart';
import 'package:ezbiz/printing/bill_printer.dart';
import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/printing/printer_transport.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

typedef PdfSharer = Future<void> Function(Uint8List pdf, String fileName);

Future<void> sharePdfFile(Uint8List pdf, String fileName) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(pdf, flush: true);
  await Share.shareXFiles([XFile(file.path, mimeType: 'application/pdf')], subject: fileName);
}

class BillViewPage extends StatefulWidget {
  const BillViewPage({super.key, required this.bill, required this.items, this.justSaved = false, this.sharer, this.settings, this.printer, this.platform});

  final Map<String, dynamic> bill;
  final List<dynamic> items;
  final bool justSaved;
  final PdfSharer? sharer;
  final DeviceBillSettings? settings;
  final PrinterService? printer;
  final PrinterPlatform? platform;

  @override
  State<BillViewPage> createState() => _BillViewPageState();
}

class _BillViewPageState extends State<BillViewPage> {
  BillDocument? _doc;
  bool _sharing = false;
  bool _printing = false;
  Uint8List? _logo;
  late final DeviceBillSettings _settings = widget.settings ?? DeviceBillSettings();
  late final PrinterService _printer = widget.printer ?? PrinterService();
  late final PrinterPlatform _platform = widget.platform ?? const DevicePrinterPlatform();

  @override
  void initState() {
    super.initState();
    _build();
  }

  Future<void> _build() async {
    Uint8List? logo;
    var mm = 80;
    try {
      logo = await _settings.logo();
      mm = await _settings.paperMm();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _logo = logo;
      _doc = buildBillDocument(widget.bill, widget.items, logo: logo, paperMm: mm);
    });
  }

  Future<void> _openPrinterSetup() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BillSettingsPage(settings: widget.settings, printer: widget.printer, platform: widget.platform)),
    );
    await _build(); // paper width or logo may have changed
  }

  Future<int?> _askCopies() {
    var copies = 1;
    return showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Print bill'),
          content: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('Copies'),
            IconButton(key: const Key('copies-minus'), onPressed: copies > 1 ? () => setD(() => copies--) : null, icon: const Icon(Icons.remove)),
            Text('$copies', key: const Key('copies-value'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            IconButton(key: const Key('copies-plus'), onPressed: copies < 5 ? () => setD(() => copies++) : null, icon: const Icon(Icons.add)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(key: const Key('copies-print'), onPressed: () => Navigator.pop(ctx, copies), child: const Text('Print')),
          ],
        ),
      ),
    );
  }

  Future<void> _print({int? copies}) async {
    if (_printing) return;
    final s = await PrinterSettings.load();
    if (!mounted) return;
    if (!s.isConfigured) {
      await _openPrinterSetup();
      return;
    }
    final n = copies ?? await _askCopies();
    if (n == null || !mounted) return;
    if (s.connection == PrinterConnection.bluetooth && !await _platform.ensureBluetoothPermission()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(kBluetoothPermissionReason)));
      return;
    }
    setState(() => _printing = true);
    try {
      // Same document as the PDF, laid out for this printer's width.
      final doc = buildBillDocument(widget.bill, widget.items, logo: _logo, paperMm: s.paperMm);
      final bytes = await renderBillBytes(doc, s);
      // Every copy is identical (no "Duplicate" heading).
      await _printer.printJobs(s, List.filled(n, bytes));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n == 1 ? 'Printed' : 'Printed $n copies')));
      }
    } on PrintFailure catch (e) {
      if (mounted) _failed(e.message, n);
    } catch (e) {
      if (mounted) _failed('Printing failed: $e', n);
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  void _failed(String message, int copies) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$message The bill is saved; you can print it again any time.'),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(label: 'Retry', onPressed: () => _print(copies: copies)),
    ));
  }

  String get _fileName => 'Bill_${asText(widget.bill['bill_no']).replaceAll(RegExp(r'[^A-Za-z0-9-]'), '_')}.pdf';

  Future<void> _share() async {
    final doc = _doc;
    if (doc == null || _sharing) return;
    setState(() => _sharing = true);
    try {
      final pdf = await renderBillPdf(doc);
      await (widget.sharer ?? sharePdfFile)(pdf, _fileName);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create the PDF: $e')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        title: Text(widget.justSaved ? 'Bill saved' : 'Bill ${asText(widget.bill['bill_no'])}'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: doc == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: BillPreview(doc: doc))),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: ElevatedButton.icon(
                    key: const Key('bill-share'),
                    onPressed: doc == null || _sharing ? null : _share,
                    icon: const Icon(Icons.share),
                    label: const Text('Share PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('bill-print'),
                    onPressed: doc == null || _printing ? null : () => _print(),
                    icon: const Icon(Icons.print),
                    label: const Text('Print'),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
