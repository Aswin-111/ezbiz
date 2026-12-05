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
import 'package:ezbiz/pages/bill_history_page.dart' show billStatusLabel;
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

typedef PdfSharer = Future<void> Function(Uint8List pdf, String fileName);

Future<void> sharePdfFile(Uint8List pdf, String fileName) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(pdf, flush: true);
  await Share.shareXFiles([
    XFile(file.path, mimeType: 'application/pdf'),
  ], subject: fileName);
}

class BillViewPage extends StatefulWidget {
  const BillViewPage({
    super.key,
    required this.bill,
    required this.items,
    this.justSaved = false,
    this.sharer,
    this.settings,
    this.printer,
    this.platform,
  });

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
  PrinterSettings? _printerSettings;
  late final DeviceBillSettings _settings =
      widget.settings ?? DeviceBillSettings();
  late final PrinterService _printer = widget.printer ?? PrinterService();
  late final PrinterPlatform _platform =
      widget.platform ?? const DevicePrinterPlatform();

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
    PrinterSettings? ps;
    try {
      ps = await PrinterSettings.load();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _printerSettings = ps;
      _logo = logo;
      _doc = buildBillDocument(
        widget.bill,
        widget.items,
        logo: logo,
        paperMm: mm,
      );
    });
  }

  Future<void> _openPrinterSetup() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => BillSettingsPage(
              settings: widget.settings,
              printer: widget.printer,
              platform: widget.platform,
            ),
      ),
    );
    await _build(); // paper width or logo may have changed
  }

  Future<int?> _askCopies() {
    var copies = 1;
    return showDialog<int>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setD) => AlertDialog(
                  title: const Text('Print bill'),
                  content: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Copies'),
                      IconButton(
                        key: const Key('copies-minus'),
                        onPressed:
                            copies > 1 ? () => setD(() => copies--) : null,
                        icon: const Icon(Icons.remove),
                      ),
                      Text(
                        '$copies',
                        key: const Key('copies-value'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        key: const Key('copies-plus'),
                        onPressed:
                            copies < 5 ? () => setD(() => copies++) : null,
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      key: const Key('copies-print'),
                      onPressed: () => Navigator.pop(ctx, copies),
                      child: const Text('Print'),
                    ),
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
    if (s.connection == PrinterConnection.bluetooth &&
        !await _platform.ensureBluetoothPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(kBluetoothPermissionReason)),
        );
      }
      return;
    }
    setState(() => _printing = true);
    try {
      // Same document as the PDF, laid out for this printer's width.
      final doc = buildBillDocument(
        widget.bill,
        widget.items,
        logo: _logo,
        paperMm: s.paperMm,
      );
      final bytes = await renderBillBytes(doc, s);
      // Every copy is identical (no "Duplicate" heading).
      await _printer.printJobs(s, List.filled(n, bytes));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(n == 1 ? 'Printed' : 'Printed $n copies')),
        );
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$message The bill is saved; you can print it again any time.',
        ),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () => _print(copies: copies),
        ),
      ),
    );
  }

  String get _fileName =>
      'Bill_${asText(widget.bill['bill_no']).replaceAll(RegExp(r'[^A-Za-z0-9-]'), '_')}.pdf';

  Future<void> _share() async {
    final doc = _doc;
    if (doc == null || _sharing) return;
    setState(() => _sharing = true);
    try {
      final pdf = await renderBillPdf(doc);
      await (widget.sharer ?? sharePdfFile)(pdf, _fileName);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not create the PDF: $e')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  String get _printerLine {
    final s = _printerSettings;
    if (s == null) return '';
    if (!s.isConfigured) return 'Set up a printer first';
    return '${s.label} · ${s.paperMm} mm';
  }

  String get _payMode => switch (asText(
    widget.bill['pay_mode'],
  ).toUpperCase()) {
    'CASH' => 'Cash',
    'UPI' => 'UPI',
    'CREDIT' => 'Credit',
    final m => m,
  };

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final billNo = asText(widget.bill['bill_no'], fallback: '—');
    final amount = asDouble(widget.bill['trx_total']);
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: Stack(
        children: [
          _content(doc, billNo, amount),
          // Printing in progress (ANIM-05, else the printer image, else an icon).
          if (_printing)
            Positioned.fill(
              child: ColoredBox(
                key: const Key('printing-overlay'),
                color: const Color(0x99F4F6F5),
                child: Center(
                  child: AppCard(
                    raised: true,
                    padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // IMG-08 still with a gentle pulse, plus a progress bar.
                        const Pulse(
                          child: Illustration(image: AppArt.printer, icon: PhosphorIconsRegular.printer, size: 120, animate: false),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: 140,
                          child: LinearProgressIndicator(minHeight: 4, borderRadius: BorderRadius.circular(4), value: context.reduceMotion ? 0.6 : null),
                        ),
                        const SizedBox(height: 10),
                        Text('Printing…', style: AppType.h3),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _bottomBar(doc),
    );
  }

  Widget _content(BillDocument? doc, String billNo, double amount) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            decoration:
                widget.justSaved
                    ? const BoxDecoration(gradient: AppGradients.lightHero)
                    : null,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  8,
                  AppSpace.gutter,
                  0,
                ),
                child:
                    widget.justSaved
                        ? Column(
                          children: [
                            const SizedBox(height: 12),
                            // IMG-10 still: slides up, then a check badge pops.
                            const _SavedHeaderArt(),
                            const SizedBox(height: 8),
                            Text(
                              'Bill saved',
                              key: const Key('bill-saved-title'),
                              style: AppType.h1,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                billNo,
                                formatRupees(amount),
                                if (_payMode.isNotEmpty) _payMode,
                              ].join(' · '),
                              style: AppType.num(
                                AppType.body.copyWith(
                                  color: AppColors.ink500,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        )
                        : Row(
                          children: [
                            SquareIconButton(
                              icon: PhosphorIconsRegular.caretLeft,
                              tooltip: 'Back',
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Bill $billNo',
                                style: AppType.h2.copyWith(fontSize: 18),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            StatusBadge.forStatus(
                              billStatusLabel(widget.bill['status']),
                            ),
                          ],
                        ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            12,
            AppSpace.gutter,
            24,
          ),
          sliver: SliverToBoxAdapter(
            child:
                doc == null
                    ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                    : _ReceiptCard(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: BillPreview(doc: doc),
                        ),
                      ),
                    ),
          ),
        ),
      ],
    );
  }

  Widget _bottomBar(BillDocument? doc) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        14,
        AppSpace.gutter,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1416201D),
            offset: Offset(0, -10),
            blurRadius: 30,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppButton(
            key: const Key('bill-print'),
            label: 'Print bill',
            icon: PhosphorIconsRegular.printer,
            loading: _printing,
            onPressed: doc == null || _printing ? null : () => _print(),
          ),
          if (_printerLine.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _printerLine,
              key: const Key('bill-printer-line'),
              style: AppType.meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  key: const Key('bill-share'),
                  label: 'Share PDF',
                  icon: PhosphorIconsRegular.shareNetwork,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.md,
                  loading: _sharing,
                  onPressed: doc == null || _sharing ? null : _share,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  key: const Key('bill-done'),
                  label: 'Done',
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.md,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Receipt card: white, soft border, zigzag bottom edge.
class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _Zigzag(),
      child: Container(
        key: const Key('bill-receipt'),
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
        color: AppColors.surface,
        child: child,
      ),
    );
  }
}

class _Zigzag extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const tooth = 10.0;
    final p =
        Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width, size.height - tooth);
    var x = size.width;
    var down = true;
    while (x > 0) {
      x -= tooth;
      p.lineTo(
        x.clamp(0, size.width),
        down ? size.height : size.height - tooth,
      );
      down = !down;
    }
    return p..close();
  }

  @override
  bool shouldReclip(_Zigzag oldClipper) => false;
}

class _SavedCheck extends StatelessWidget {
  const _SavedCheck();

  @override
  Widget build(BuildContext context) => Container(
    width: 96,
    height: 96,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: AppColors.teal500,
    ),
    child: const Icon(
      PhosphorIconsBold.check,
      size: 48,
      color: AppColors.surface,
    ),
  );
}

/// Bill saved (§10): the receipt still slides up 24 dp and fades in, then a
/// teal check badge pops with a soft spring. Still only under reduce motion.
class _SavedHeaderArt extends StatefulWidget {
  const _SavedHeaderArt();

  @override
  State<_SavedHeaderArt> createState() => _SavedHeaderArtState();
}

class _SavedHeaderArtState extends State<_SavedHeaderArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = Image.asset(AppArt.billSaved, height: 120, errorBuilder: (_, __, ___) => const _SavedCheck());
    final badge = Container(
      key: const Key('bill-saved-badge'),
      width: 34,
      height: 34,
      decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.teal600, border: Border.all(color: AppColors.surface, width: 3), boxShadow: AppShadows.tealGlow),
      child: const Icon(PhosphorIconsBold.check, size: 18, color: AppColors.surface),
    );
    if (context.reduceMotion) {
      return SizedBox(height: 120, width: 150, child: Stack(children: [Center(child: still), Positioned(right: 4, top: 2, child: badge)]));
    }
    final rise = CurvedAnimation(parent: _c, curve: const Interval(0, 0.45, curve: Curves.easeOutCubic));
    final pop = CurvedAnimation(parent: _c, curve: const Interval(0.45, 1, curve: Curves.elasticOut));
    return SizedBox(
      height: 120,
      width: 150,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Stack(children: [
          Center(
            child: Opacity(
              opacity: rise.value.clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, 24 * (1 - rise.value)), child: still),
            ),
          ),
          Positioned(right: 4, top: 2, child: Transform.scale(scale: pop.value.clamp(0.0, 1.4), child: badge)),
        ]),
      ),
    );
  }
}
