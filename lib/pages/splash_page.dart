// §6.1 splash: light background, the real logo, one line, a progress bar bound
// to real startup work (prefs, device ID, company), version. Leaves after at
// least 900 ms, as soon as the session check is done.
import 'dart:async';

import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/helper/device_id.dart';
import 'package:ezbiz/pages/app_shell.dart';
import 'package:ezbiz/pages/login.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App version shown on the splash (kept in step with pubspec.yaml).
const kAppVersion = '1.2.0';

/// Processed Grok clip (tool/assets/process_anim.py); the code animation is
/// used when it is missing or reduce motion is on.
const kSplashClip = 'assets/anim/splash.webp';
const kSplashPoster = 'assets/anim/splash_poster.png';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key, this.minDuration = const Duration(milliseconds: 900)});

  final Duration minDuration;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  double _progress = 0;
  String _status = 'Starting…';
  bool? _hasClip;

  @override
  void initState() {
    super.initState();
    _intro.forward();
    _checkClip();
    _start();
  }

  Future<void> _checkClip() async {
    try {
      await rootBundle.load(kSplashClip);
      if (mounted) setState(() => _hasClip = true);
    } catch (_) {
      if (mounted) setState(() => _hasClip = false);
    }
  }

  void _step(double p, String s) {
    if (!mounted) return;
    setState(() {
      _progress = p;
      _status = s;
    });
  }

  Future<void> _start() async {
    final started = DateTime.now();
    _step(0.15, 'Starting…');
    final prefs = await SharedPreferences.getInstance();
    _step(0.45, 'Checking this device…');
    try {
      await DeviceId.get();
    } catch (_) {/* the sign-in screen shows the error */}
    _step(0.75, 'Loading your company…');
    await CompanyInfo.load();
    final compCode = prefs.getString('comp_code');
    final token = prefs.getString('auth_token');
    final signedIn = compCode != null && compCode.isNotEmpty && token != null && token.isNotEmpty;
    _step(1, signedIn ? 'Opening your dashboard…' : 'Ready');
    final left = widget.minDuration - DateTime.now().difference(started);
    if (left > Duration.zero) await Future<void>.delayed(left);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: AppMotion.emphasized,
      pageBuilder: (_, __, ___) => signedIn ? const AppShell() : const SignUpScreen(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: AppMotion.emphasizedCurve), child: child),
    ));
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: Container(
          key: const Key('splash'),
          decoration: const BoxDecoration(gradient: AppGradients.splash),
          child: SafeArea(
            child: Column(children: [
              const Spacer(flex: 5),
              SizedBox(width: 176, height: 176, child: _logo(reduce)),
              const SizedBox(height: 22),
              _fadeUp(0.35, Text('Orders and billing for your business', style: AppType.body.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2, color: AppColors.ink500), textAlign: TextAlign.center)),
              const Spacer(flex: 6),
              Container(
                width: 148,
                height: 4,
                decoration: BoxDecoration(color: AppColors.teal100, borderRadius: BorderRadius.circular(4)),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: reduce ? Duration.zero : AppMotion.standard,
                  widthFactor: _progress,
                  child: Container(decoration: BoxDecoration(gradient: AppGradients.progress, borderRadius: BorderRadius.circular(4))),
                ),
              ),
              const SizedBox(height: 14),
              Text(_status, key: const Key('splash-status'), style: AppType.meta),
              const SizedBox(height: 28),
              Text('VERSION $kAppVersion', style: AppType.overline.copyWith(color: AppColors.ink400)),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _fadeUp(double start, Widget child) {
    if (context.reduceMotion) return child;
    final a = CurvedAnimation(parent: _intro, curve: Interval(start, (start + 0.4).clamp(0, 1), curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(animation: a, builder: (_, c) => Transform.translate(offset: Offset(0, 8 * (1 - a.value)), child: c), child: child),
    );
  }

  Widget _logo(bool reduce) {
    if (_hasClip == true) {
      return Image.asset(reduce ? kSplashPoster : kSplashClip, width: 176, height: 176, gaplessPlayback: true, errorBuilder: (_, __, ___) => const BrandLogo(size: 176));
    }
    if (reduce) return const BrandLogo(size: 176);
    // Code animation (§10): scale 0.86 → 1 with a fade (420 ms), then one
    // amber shine across the logo (600 ms).
    final scale = CurvedAnimation(parent: _intro, curve: const Interval(0, 0.38, curve: Curves.easeOutCubic));
    final shine = CurvedAnimation(parent: _intro, curve: const Interval(0.38, 0.93, curve: Curves.easeInOut));
    return AnimatedBuilder(
      animation: _intro,
      builder: (context, _) => Opacity(
        opacity: scale.value,
        child: Transform.scale(
          scale: 0.86 + 0.14 * scale.value,
          child: Stack(children: [
            const BrandLogo(size: 176),
            if (shine.value > 0 && shine.value < 1)
              Positioned.fill(
                child: ClipOval(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(-1.6 + 3.2 * shine.value, -0.4),
                          end: Alignment(-1.0 + 3.2 * shine.value, 0.4),
                          colors: const [Color(0x00FDB943), Color(0x55FDB943), Color(0x00FDB943)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
