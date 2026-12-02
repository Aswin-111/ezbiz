// Getting bytes to a printer: Bluetooth Classic (SPP) or raw TCP (port 9100).
// Data goes out in chunks with a pause between them, because cheap printers
// garble output when their buffer overflows.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ezbiz/printing/printer_settings.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

/// A print problem the rep can act on (shown with Retry). The bill itself is
/// already saved, so nothing is lost.
class PrintFailure implements Exception {
  final String message;
  const PrintFailure(this.message);
  @override
  String toString() => message;
}

abstract class PrinterTransport {
  Future<void> connect();
  Future<void> write(Uint8List data);
  Future<void> disconnect();
}

class BluetoothTransport implements PrinterTransport {
  BluetoothTransport(this.address);
  final String address;

  @override
  Future<void> connect() async {
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw const PrintFailure('Bluetooth is off. Turn it on and try again.');
    }
    if (await PrintBluetoothThermal.connectionStatus) await PrintBluetoothThermal.disconnect;
    final ok = await PrintBluetoothThermal.connect(macPrinterAddress: address).timeout(
      const Duration(seconds: 15),
      onTimeout: () => false,
    );
    if (!ok) {
      throw const PrintFailure("Couldn't connect to the printer. Check it is on, nearby and not printing for another phone.");
    }
  }

  @override
  Future<void> write(Uint8List data) async {
    if (!await PrintBluetoothThermal.writeBytes(data)) {
      throw const PrintFailure('The printer stopped responding. Check paper and battery, then retry.');
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
  }
}

class NetworkTransport implements PrinterTransport {
  NetworkTransport(this.host, this.port);
  final String host;
  final int port;
  Socket? _socket;

  @override
  Future<void> connect() async {
    try {
      _socket = await Socket.connect(host, port, timeout: const Duration(seconds: 6));
    } on SocketException {
      throw PrintFailure("Couldn't reach the printer at $host:$port. Check it is on and on the same Wi-Fi.");
    }
  }

  @override
  Future<void> write(Uint8List data) async {
    final s = _socket;
    if (s == null) throw const PrintFailure('Not connected to the printer.');
    try {
      s.add(data);
      await s.flush();
    } on SocketException {
      throw const PrintFailure('The printer connection dropped. Retry.');
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _socket?.flush();
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }
}

PrinterTransport transportFor(PrinterSettings s) =>
    s.connection == PrinterConnection.network ? NetworkTransport(s.host, s.port) : BluetoothTransport(s.address);

/// Splits [data] into pieces of at most [size] bytes, in order.
List<Uint8List> chunk(Uint8List data, int size) => [
      for (var i = 0; i < data.length; i += size) Uint8List.sublistView(data, i, i + size > data.length ? data.length : i + size),
    ];

/// Prints [jobs] (e.g. one per copy) over one connection, chunked, then
/// disconnects — also after a failure.
class PrinterService {
  PrinterService({PrinterTransport Function(PrinterSettings)? transport, Future<void> Function(Duration)? pause})
      : _transport = transport ?? transportFor,
        _pause = pause ?? Future<void>.delayed;

  final PrinterTransport Function(PrinterSettings) _transport;
  final Future<void> Function(Duration) _pause;

  Future<void> printJobs(PrinterSettings s, List<Uint8List> jobs) async {
    if (!s.isConfigured) throw const PrintFailure('No printer is set up. Choose one in Settings.');
    final t = _transport(s);
    try {
      await t.connect();
      for (final job in jobs) {
        for (final piece in chunk(job, s.chunkSize)) {
          await t.write(piece);
          if (s.chunkPauseMs > 0) await _pause(Duration(milliseconds: s.chunkPauseMs));
        }
      }
    } on PrintFailure {
      rethrow;
    } catch (e) {
      throw PrintFailure('Printing failed: $e');
    } finally {
      await t.disconnect();
    }
  }
}

// ---- Bluetooth permissions and paired printers ----

class PairedPrinter {
  final String name;
  final String address;
  const PairedPrinter(this.name, this.address);
}

abstract class PrinterPlatform {
  /// Asks for the Bluetooth permissions at the moment they are needed.
  /// Returns false when the rep refuses.
  Future<bool> ensureBluetoothPermission();
  Future<List<PairedPrinter>> pairedPrinters();
}

/// The runtime permissions printing asks for. On Android 12+ they show the
/// system prompt. On Android 9–11 permission_handler reports them granted
/// from the legacy BLUETOOTH permission (declared with maxSdkVersion 30), so
/// older phones are never blocked.
const kPrinterPermissions = [Permission.bluetoothConnect, Permission.bluetoothScan];

/// Printing may go ahead only when every requested permission is granted
/// (or limited). Missing, denied, permanently denied or restricted → no.
bool bluetoothPermissionsOk(Map<Permission, PermissionStatus> statuses) =>
    kPrinterPermissions.every((p) => statuses[p]?.isGranted == true || statuses[p]?.isLimited == true);

class DevicePrinterPlatform implements PrinterPlatform {
  const DevicePrinterPlatform();

  @override
  Future<bool> ensureBluetoothPermission() async {
    if (!Platform.isAndroid) return true;
    // Android 12+: BLUETOOTH_CONNECT / BLUETOOTH_SCAN at runtime. On
    // Android 9–11 these report granted (the legacy BLUETOOTH permissions
    // are install-time); location is only needed for discovery, which we
    // don't do — printers are picked from the paired list.
    final statuses = await kPrinterPermissions.request();
    return bluetoothPermissionsOk(statuses);
  }

  @override
  Future<List<PairedPrinter>> pairedPrinters() async {
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw const PrintFailure('Bluetooth is off. Turn it on, then try again.');
    }
    final list = await PrintBluetoothThermal.pairedBluetooths;
    return [for (final d in list) PairedPrinter(d.name, d.macAdress)];
  }
}
