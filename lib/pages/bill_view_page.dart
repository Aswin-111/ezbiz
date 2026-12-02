// Bill result / reprint screen: preview, Share PDF, Print (Stage 3), Done.
// Bills can't be edited or deleted, so there are no such actions here.
import 'dart:io';
import 'dart:typed_data';

import 'package:ezbiz/billing/bill_document.dart';
import 'package:ezbiz/billing/bill_pdf.dart';
import 'package:ezbiz/billing/bill_preview.dart';
import 'package:ezbiz/billing/device_settings.dart';
import 'package:ezbiz/helper/num_parse.dart';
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
  const BillViewPage({super.key, required this.bill, required this.items, this.justSaved = false, this.sharer, this.settings});

  final Map<String, dynamic> bill;
  final List<dynamic> items;
  final bool justSaved;
  final PdfSharer? sharer;
  final DeviceBillSettings? settings;

  @override
  State<BillViewPage> createState() => _BillViewPageState();
}

class _BillViewPageState extends State<BillViewPage> {
  BillDocument? _doc;
  bool _sharing = false;
  late final DeviceBillSettings _settings = widget.settings ?? DeviceBillSettings();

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
    setState(() => _doc = buildBillDocument(widget.bill, widget.items, logo: logo, paperMm: mm));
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
                const Expanded(
                  child: Tooltip(
                    message: 'Set up a printer in Settings',
                    child: OutlinedButton(key: Key('bill-print'), onPressed: null, child: Text('Print')),
                  ),
                ),
              ]),
              const Text('Set up a printer in Settings', style: TextStyle(fontSize: 12, color: Colors.black54)),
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
