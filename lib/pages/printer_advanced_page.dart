// Advanced printer settings (design_spec.md §6.14): the technical fields,
// each with one line of plain-language help. Every change goes through
// [PrinterAdvancedPage.onChanged], the printer settings page's own save.

import 'package:ezbiz/printing/printer_settings.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class PrinterAdvancedPage extends StatefulWidget {
  const PrinterAdvancedPage({super.key, required this.settings, required this.onChanged});

  /// The settings as they are now.
  final PrinterSettings settings;

  /// Saves a changed copy (the caller updates its state and storage).
  final Future<void> Function(PrinterSettings) onChanged;

  @override
  State<PrinterAdvancedPage> createState() => _PrinterAdvancedPageState();
}

class _PrinterAdvancedPageState extends State<PrinterAdvancedPage> {
  late PrinterSettings _s = widget.settings;
  late final _cpl = TextEditingController(text: '${_s.charsPerLine}');
  late final _dots = TextEditingController(text: '${_s.dots}');
  late final _feed = TextEditingController(text: '${_s.feedLines}');
  late final _chunk = TextEditingController(text: '${_s.chunkSize}');
  late final _pause = TextEditingController(text: '${_s.chunkPauseMs}');

  @override
  void dispose() {
    for (final c in [_cpl, _dots, _feed, _chunk, _pause]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _update(PrinterSettings s) async {
    setState(() => _s = s);
    await widget.onChanged(s);
  }

  Widget _help(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
      );

  Widget _number(String label, TextEditingController c, int min, int max, PrinterSettings Function(int) apply, String help, {Key? key}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppTextField(
        fieldKey: key,
        label: '$label ($min–$max)',
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onSubmitted: (t) {
          final n = int.tryParse(t);
          if (n != null) _update(apply(n.clamp(min, max)));
        },
        onChanged: (t) {
          final n = int.tryParse(t);
          if (n != null && n >= min && n <= max) _update(apply(n));
        },
      ),
      _help(help),
    ]);
  }

  Widget _choice<T>(Key key, String label, T value, Map<T, String> options, void Function(T) onChanged, String help) {
    final values = options.keys.toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: AppType.label),
      const SizedBox(height: 6),
      SegmentedTabs(
        key: key,
        height: 52,
        labels: options.values.toList(),
        index: values.indexOf(value).clamp(0, values.length - 1),
        onChanged: (i) => onChanged(values[i]),
      ),
      _help(help),
    ]);
  }

  Widget _group(String title, List<Widget> fields) => Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, 12),
        child: AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title.toUpperCase(), style: AppType.overline),
            for (final f in fields) ...[const SizedBox(height: 14), f],
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(0, 8, 0, 24), children: [
          ScreenHeader(overline: 'Printer', title: 'Advanced', onBack: () => Navigator.maybePop(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 16, AppSpace.gutter, 14),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.infoBg, borderRadius: BorderRadius.circular(AppRadius.input)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(PhosphorIconsRegular.info, size: 18, color: AppColors.infoText),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Change these only if bills print wrongly. Changing the paper width on the printer screen resets characters per line and dots.',
                    style: AppType.meta.copyWith(fontWeight: FontWeight.w500, color: AppColors.infoText),
                  ),
                ),
              ]),
            ),
          ),
          _group('Paper (${s.paperMm} mm)', [
            _number('Characters per line', _cpl, 24, 64, (n) => _s.copyWith(charsPerLine: n),
                'How many letters fit across one line. Lower it if lines wrap or get cut off.', key: ValueKey('cpl-${s.paperMm}')),
            _number('Printable dots', _dots, 200, 832, (n) => _s.copyWith(dots: n),
                'Width the printer can print, in dots. Used for the logo and Image mode (usually 384 for 58 mm, 576 for 80 mm).',
                key: ValueKey('dots-${s.paperMm}')),
          ]),
          _group('Logo and cut', [
            _choice(const Key('logo-command'), 'Logo command', s.logo,
                const {LogoCommand.raster: 'Raster (GS v 0)', LogoCommand.bitImage: 'Bit image (ESC *)', LogoCommand.off: 'Off'}, (v) => _update(s.copyWith(logo: v)),
                'How the logo is sent. Try Bit image if the logo prints as junk; Off skips the logo.'),
            _choice(const Key('paper-cut'), 'Paper cut', s.cut, const {PaperCut.none: 'None', PaperCut.partial: 'Partial', PaperCut.full: 'Full'},
                (v) => _update(s.copyWith(cut: v)), 'Whether the printer cuts the paper after a bill. Choose None if it has no cutter.'),
            _number('Blank lines before cut', _feed, 0, 10, (n) => _s.copyWith(feedLines: n),
                'Extra paper fed at the end so the last line clears the cutter or tear bar.'),
          ]),
          _group('Sending to the printer', [
            _number('Chunk size (bytes)', _chunk, 16, 4096, (n) => _s.copyWith(chunkSize: n),
                'How much is sent at a time. Lower it if long bills stop halfway.'),
            _number('Pause (ms)', _pause, 0, 1000, (n) => _s.copyWith(chunkPauseMs: n),
                'Wait between chunks. Raise it if the printer skips or garbles text.'),
          ]),
        ]),
      ),
    );
  }
}
