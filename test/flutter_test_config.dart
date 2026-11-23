import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/no_network.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Initialise the binding first so its own HttpOverrides does not replace ours.
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = NoNetworkHttpOverrides();
  await testMain();
}
