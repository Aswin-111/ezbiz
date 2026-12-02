// Host side of the on-device E2E suite (integration_test/e2e_test.dart).
// Saves screenshots and the test's report into $E2E_OUT (the run folder).
import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final out = Platform.environment['E2E_OUT'] ?? 'build/e2e';
  final phase = Platform.environment['E2E_PHASE'] ?? 'run';
  await integrationDriver(
    onScreenshot: (name, bytes, [args]) async {
      final f = File('$out/screens/$name.png');
      await f.create(recursive: true);
      await f.writeAsBytes(bytes);
      return true;
    },
    responseDataCallback: (data) async {
      final f = File('$out/phone-$phase.json');
      await f.create(recursive: true);
      await f.writeAsString(const JsonEncoder.withIndent('  ').convert(data ?? {}));
    },
    writeResponseOnFailure: true,
  );
}
