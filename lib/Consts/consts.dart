import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// const baseUrl = 'https://txxp36hr-8080.inc1.devtunnels.ms';
/// Override with `--dart-define=API_BASE_URL=...` for local/dev builds.
/// Release builds without the define keep using production.
const baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://ezbiz.co.in/ezbizserver',
);

/// SharedPreferences key of the unsent cart saved on a 401 (CartDraft).
const kCartDraftKey = 'cart_draft_v1';

final navigatorKey = GlobalKey<NavigatorState>();

class AuthStorage {
  static const _kToken = 'auth_token';

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kToken, token);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kToken);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
  }

  /// Clears everything set at login (token + user profile fields).
  /// Note: intentionally does NOT clear the device_id stored by
  /// [DeviceId] — that identifier is per-install and must survive
  /// logout so the same device stays whitelisted across user switches.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove('comp_code');
    await prefs.remove('user_id');
    await prefs.remove('user_name');
    await prefs.remove('user_type');
    await prefs.remove('login_response');
  }

  /// Explicit user logout: [clearAll] plus the unsent cart draft, so it is
  /// never offered to the next user. The 401 path uses [clearAll] only and
  /// keeps the draft for the same user to restore after logging back in.
  static Future<void> logout() async {
    await clearAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kCartDraftKey);
  }
}
