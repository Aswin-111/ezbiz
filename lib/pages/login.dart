import 'dart:convert';

import 'package:ezbiz/Consts/consts.dart';
import 'package:ezbiz/helper/device_id.dart';
import 'package:ezbiz/pages/app_shell.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/billing/company.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ezbiz/pages/device_approval_page.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({Key? key}) : super(key: key);

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController username = TextEditingController();
  final TextEditingController password = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;

  // Device ID reveal state — loaded async after first frame; controls the
  // pre-login "Show my device ID" widget so a user can copy their ID and
  // send it to their admin before ever attempting login.
  String? _deviceId;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeIn,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));
    _animationController.forward();

    // Prime the device ID so it's available both for the pre-login reveal
    // and (via cache) synchronously during 403 handling.
    DeviceId.get().then((id) {
      if (!mounted) return;
      setState(() => _deviceId = id);
    });
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<http.Response> createPost(String url,
      {Map<String, String>? headers, body}) async {
    final response = await http.post(
      Uri.parse(url),
      headers: headers,
      body: body,
    );
    return response;
  }

  void _snack(String text, {bool error = true}) {
    showAppSnackbar(context, text, icon: error ? PhosphorIconsRegular.warningCircle : PhosphorIconsRegular.check);
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reduce = context.reduceMotion;
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Light hero: logo + illustration. While typing it shrinks so the
          // card (and the Sign in button) stay above the keyboard.
          AnimatedContainer(
            duration: reduce ? Duration.zero : AppMotion.emphasized,
            curve: AppMotion.emphasizedCurve,
            height: (keyboard ? 140.0 : 380.0) + MediaQuery.paddingOf(context).top,
            decoration: const BoxDecoration(gradient: AppGradients.lightHero),
            child: SafeArea(
              bottom: false,
              child: Stack(children: [
                const Positioned(top: 12, left: 16, child: BrandLogo(size: 64)),
                if (!keyboard)
                  const Positioned(left: 0, right: 0, top: 72, bottom: 40, child: Center(child: _LoginArt())),
              ]),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FadeTransition(
                opacity: reduce ? const AlwaysStoppedAnimation(1) : _fadeAnimation,
                child: SlideTransition(
                  position: reduce ? const AlwaysStoppedAnimation(Offset.zero) : _slideAnimation,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.sheet),
                      border: Border.all(color: AppColors.lineSoft),
                      boxShadow: const [
                        BoxShadow(color: Color(0x0D16201D), offset: Offset(0, 4), blurRadius: 12),
                        BoxShadow(color: Color(0x1416201D), offset: Offset(0, 18), blurRadius: 40),
                      ],
                    ),
                    child: AutofillGroup(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('Welcome back', style: AppType.h1),
                        const SizedBox(height: 4),
                        Text('Sign in to start selling', style: AppType.body.copyWith(color: AppColors.ink500)),
                        const SizedBox(height: 16),
                        AppTextField(
                          fieldKey: const Key('login-username'),
                          label: 'Username',
                          controller: username,
                          prefixIcon: PhosphorIconsRegular.user,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          fieldKey: const Key('login-password'),
                          label: 'Password',
                          controller: password,
                          obscureText: _obscurePassword,
                          prefixIcon: PhosphorIconsRegular.lockSimple,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) {
                            if (!_isLoading) _handleLogin();
                          },
                          suffix: IconButton(
                            tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                            style: IconButton.styleFrom(backgroundColor: AppColors.teal50, minimumSize: const Size(36, 36), fixedSize: const Size(36, 36), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            icon: Icon(_obscurePassword ? PhosphorIconsRegular.eye : PhosphorIconsRegular.eyeSlash, size: 18, color: AppColors.teal700),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        const SizedBox(height: 16),
                        AppButton(
                          key: const Key('login-submit'),
                          label: 'Sign in',
                          trailingIcon: PhosphorIconsBold.arrowRight,
                          loading: _isLoading,
                          onPressed: _isLoading ? null : _handleLogin,
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Column(children: [
            TextButton.icon(
              key: const Key('show-device-id'),
              onPressed: _showDeviceIdSheet,
              icon: const Icon(PhosphorIconsRegular.deviceMobile, size: 16),
              label: const Text('Show my device ID'),
            ),
            Text('Trouble signing in? Ask your admin.', style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
            SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
          ]),
        ]),
      ),
    );
  }

  /// Before signing in, a rep can copy or send their device ID to the admin.
  Future<void> _showDeviceIdSheet() async {
    final id = _deviceId ?? await DeviceId.get();
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      builder: (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Your device ID', style: AppType.h2),
        const SizedBox(height: 6),
        Text('Your admin approves this ID before you can sign in.', style: AppType.body.copyWith(color: AppColors.ink500)),
        const SizedBox(height: 16),
        DeviceIdCard(deviceId: id),
        const SizedBox(height: 16),
        AppButton(label: 'Send ID to admin', icon: PhosphorIconsRegular.shareNetwork, onPressed: () => shareDeviceId(id)),
      ]),
    );
  }

  Future<void> _handleLogin() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final userName = username.text;
      final userPassword = password.text;
      final deviceId = await DeviceId.get();

      final http.Response response = await ApiClient.shared.postPublic(
        '/login',
        body: jsonEncode({
          "user_name": userName,
          "user_password": userPassword,
          "mac_address": deviceId,
        }),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;

        final token = data['token'] as String?;
        final user = data['user'] as Map<String, dynamic>?;

        if (token == null || user == null) {
          throw Exception("Invalid login response: token/user missing");
        }

        final prefs = await SharedPreferences.getInstance();

        await prefs.setString('auth_token', token);
        await prefs.setString(
            'comp_code', user['comp_code']?.toString() ?? '');
        await prefs.setString('user_id', user['user_id']?.toString() ?? '');
        await prefs.setString('user_name', user['user_name']?.toString() ?? '');
        await prefs.setString('user_type', user['user_type']?.toString() ?? '');
        // Billing mode: modules and print details (absent on older servers).
        await CompanyInfo.saveFromLogin(data['company']);

        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const AppShell()),
        );
      } else if (response.statusCode == 403) {
        // Device not on the whitelist. Show the server's message and the
        // device ID the user needs to send their admin.
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final serverMessage = (data['message'] as String?) ??
            'This device is not approved.';
        // Trust the server's echoed mac_address if present, else fall back
        // to the locally-known value.
        final id = (data['mac_address'] as String?)?.trim().isNotEmpty == true
            ? data['mac_address'].toString()
            : deviceId;

        await _showNotApprovedDialog(message: serverMessage, deviceId: id);
      } else {
        final code = response.statusCode;
        final String text;
        if (code == 401) {
          text = 'Username or password incorrect';
        } else if (code == 429) {
          text = ApiClient.messageOf(response) ??
              'Too many attempts. Please wait and try again.';
        } else if (code >= 500) {
          text = kCantReachServer;
        } else {
          text = ApiClient.messageOf(response) ??
              'Username or password incorrect';
        }
        _snack(text);
      }
    } catch (e) {
      debugPrint('Login error: $e');
      if (!mounted) return;
      _snack(e is ApiException ? kCantReachServer : 'Error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// §6.3: a full screen instead of the old dialog (same information).
  Future<void> _showNotApprovedDialog({
    required String message,
    required String deviceId,
  }) async {
    final retry = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => DeviceApprovalPage(deviceId: deviceId, message: message)),
    );
    if (retry == true && mounted && !_isLoading) await _handleLogin();
  }
}

/// Vector placeholder for IMG-02 (amber bag, receipt card, coins); the
/// processed image is used when it exists.
class _LoginArt extends StatelessWidget {
  const _LoginArt();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/login.webp',
      width: 280,
      height: 250,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => SizedBox(
        width: 280,
        height: 230,
        child: Stack(children: [
          Positioned(
            left: 30,
            top: 40,
            child: Transform.rotate(
              angle: -0.17,
              child: Container(
                width: 104,
                height: 140,
                decoration: BoxDecoration(color: const Color(0xD9FFFFFF), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.teal200, width: 1.5)),
              ),
            ),
          ),
          Positioned(
            left: 118,
            top: 70,
            child: Container(
              width: 96,
              height: 124,
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFDC25A), AppColors.amber600]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(PhosphorIconsBold.check, color: AppColors.surface, size: 30),
            ),
          ),
          for (final c in const [(232.0, 30.0, 40.0), (30.0, 14.0, 26.0), (252.0, 150.0, 18.0)])
            Positioned(
              left: c.$1,
              top: c.$2,
              child: Container(
                width: c.$3,
                height: c.$3,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE3A3), Color(0xFFE8A21A)])),
              ),
            ),
        ]),
      ),
    );
  }
}
