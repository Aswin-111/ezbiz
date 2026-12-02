// The `company` object from the login response (billing_mode_spec.md).
// An older server sends none: the company is orders-only, as before.
import 'dart:convert';

import 'package:ezbiz/helper/num_parse.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kCompanyPrefsKey = 'company';

class CompanyInfo {
  final List<String> modules;
  final String? gstType; // R, C, N, or null when not set
  final Map<String, dynamic> raw;

  const CompanyInfo({required this.modules, this.gstType, this.raw = const {}});

  static const ordersOnly = CompanyInfo(modules: ['O']);

  bool get hasOrders => modules.contains('O');
  bool get hasBills => modules.contains('B');

  String text(String key) => asText(raw[key]);

  factory CompanyInfo.fromJson(Object? json) {
    if (json is! Map) return ordersOnly;
    final map = Map<String, dynamic>.from(json);
    final mods = map['modules'] is List
        ? (map['modules'] as List).map((m) => asText(m).toUpperCase()).where((m) => m == 'O' || m == 'B').toSet().toList()
        : <String>[];
    final gst = asText(map['gst_type']).toUpperCase();
    return CompanyInfo(
      modules: mods.isEmpty ? const ['O'] : (mods..sort((a, b) => b.compareTo(a))), // O before B
      gstType: const ['R', 'C', 'N'].contains(gst) ? gst : null,
      raw: map,
    );
  }

  /// Saves the login response's company (or forgets it when absent).
  static Future<void> saveFromLogin(Object? json) async {
    final prefs = await SharedPreferences.getInstance();
    if (json is Map) {
      await prefs.setString(kCompanyPrefsKey, jsonEncode(json));
    } else {
      await prefs.remove(kCompanyPrefsKey);
    }
  }

  static Future<CompanyInfo> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(kCompanyPrefsKey);
    if (s == null || s.isEmpty) return ordersOnly;
    try {
      return CompanyInfo.fromJson(jsonDecode(s));
    } catch (_) {
      return ordersOnly;
    }
  }
}
