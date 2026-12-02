// Device settings for bills: logo and paper width (Stage 3 adds printers).
import 'dart:typed_data';

import 'package:ezbiz/billing/device_settings.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

typedef ImageBytesPicker = Future<Uint8List?> Function();

Future<Uint8List?> pickFromGallery() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  return file?.readAsBytes();
}

class BillSettingsPage extends StatefulWidget {
  const BillSettingsPage({super.key, this.settings, this.pickImage});
  final DeviceBillSettings? settings;
  final ImageBytesPicker? pickImage;

  @override
  State<BillSettingsPage> createState() => _BillSettingsPageState();
}

class _BillSettingsPageState extends State<BillSettingsPage> {
  late final DeviceBillSettings _settings = widget.settings ?? DeviceBillSettings();
  Uint8List? _logo;
  int _paperMm = 80;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final logo = await _settings.logo();
    final mm = await _settings.paperMm();
    if (mounted) {
      setState(() {
        _logo = logo;
        _paperMm = mm;
      });
    }
  }

  Future<void> _pickLogo() async {
    setState(() => _busy = true);
    try {
      final raw = await (widget.pickImage ?? pickFromGallery)();
      if (raw == null) return;
      final png = await _settings.saveLogo(raw);
      if (!mounted) return;
      if (png == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That file is not an image.')));
        return;
      }
      setState(() => _logo = png);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not use that image: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeLogo() async {
    await _settings.removeLogo();
    if (mounted) setState(() => _logo = null);
  }

  Future<void> _setPaper(int mm) async {
    await _settings.setPaperMm(mm);
    if (mounted) setState(() => _paperMm = mm);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Bill logo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Container(
          height: 120,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: Colors.black26), color: Colors.white),
          child: _logo == null
              ? const Text('No logo', key: Key('no-logo'))
              : Image.memory(_logo!, key: const Key('logo-preview'), fit: BoxFit.contain),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: ElevatedButton(
              key: const Key('pick-logo'),
              onPressed: _busy ? null : _pickLogo,
              child: Text(_logo == null ? 'Choose logo' : 'Change logo'),
            ),
          ),
          if (_logo != null) ...[
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(key: const Key('remove-logo'), onPressed: _removeLogo, child: const Text('Remove'))),
          ],
        ]),
        const SizedBox(height: 24),
        const Text('Paper width', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          key: const Key('paper-width'),
          segments: const [ButtonSegment(value: 58, label: Text('58 mm')), ButtonSegment(value: 80, label: Text('80 mm'))],
          selected: {_paperMm},
          onSelectionChanged: (v) => _setPaper(v.first),
        ),
        const SizedBox(height: 16),
        const Text('Printer setup comes in the next update.', style: TextStyle(color: Colors.black54)),
      ]),
    );
  }
}
