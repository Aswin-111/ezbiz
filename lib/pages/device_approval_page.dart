// §6.3 device approval as a full screen (replaces the old dialog; same
// information and logic): illustration, explanation, the device ID with copy,
// three steps, "Send ID to admin" (share sheet) and "I'm approved, try again".
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:share_plus/share_plus.dart';

Future<void> shareDeviceId(String id) => Share.share('My EzBiz device ID: $id\nPlease approve this device.', subject: 'EzBiz device ID');

/// Mono device ID with a copy button. The ID is a SelectableText (key
/// `device-id`) so it can also be selected by hand.
class DeviceIdCard extends StatelessWidget {
  const DeviceIdCard({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('YOUR DEVICE ID', style: AppType.overline),
            const SizedBox(height: 4),
            SelectableText(
              deviceId,
              key: const Key('device-id'),
              style: AppType.body.copyWith(fontFamily: 'monospace', fontFamilyFallback: const ['monospace'], fontSize: 13, color: AppColors.ink900, height: 19 / 13),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        SquareIconButton(
          icon: PhosphorIconsRegular.copy,
          tooltip: 'Copy device ID',
          background: AppColors.teal50,
          iconColor: AppColors.teal700,
          bordered: false,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: deviceId));
            if (context.mounted) showAppSnackbar(context, 'Device ID copied', icon: PhosphorIconsRegular.check);
          },
        ),
      ]),
    );
  }
}

class DeviceApprovalPage extends StatelessWidget {
  const DeviceApprovalPage({super.key, required this.deviceId, required this.message});

  final String deviceId;
  /// The server's message (shown under the title).
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('device-approval'),
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            // Not a lazy list: everything (the device ID included) is always built.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(alignment: Alignment.centerLeft, child: SquareIconButton(icon: PhosphorIconsRegular.caretLeft, tooltip: 'Back', onPressed: () => Navigator.maybePop(context))),
              const SizedBox(height: 8),
              SizedBox(
                height: 200,
                // IMG-03 still (else the drawn art) with a soft teal ring
                // pulsing behind the shield; no ring under reduce motion.
                child: Stack(alignment: Alignment.center, children: [
                  const Align(alignment: Alignment(0.22, 0.28), child: _PulseRing()),
                  AppearIn(
                    child: Image.asset(
                      AppArt.deviceApproval,
                      height: 200,
                      errorBuilder: (_, __, ___) => const _ApprovalArt(),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              Text('Waiting for approval', textAlign: TextAlign.center, style: AppType.h1.copyWith(fontSize: 24)),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  "This phone isn't approved yet. Send your device ID to your admin. You can sign in as soon as they approve it.",
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: AppColors.ink500),
                ),
              ),
              if (message.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(message, key: const Key('device-approval-message'), textAlign: TextAlign.center, style: AppType.meta),
              ],
              const SizedBox(height: 20),
              DeviceIdCard(deviceId: deviceId),
              const SizedBox(height: 18),
              const _Steps(),
            ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 20),
            child: Column(children: [
              AppButton(key: const Key('send-device-id'), label: 'Send ID to admin', icon: PhosphorIconsRegular.shareNetwork, onPressed: () => shareDeviceId(deviceId)),
              const SizedBox(height: 10),
              AppButton(
                key: const Key('approved-try-again'),
                label: "I'm approved, try again",
                icon: PhosphorIconsRegular.arrowsClockwise,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.md,
                onPressed: () => Navigator.pop(context, true),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String label, {required Color bg, Color? border, required Color fg, Color labelColor = AppColors.ink900}) => SizedBox(
          width: 84,
          child: Column(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: border == null ? null : Border.all(color: border, width: 2)),
              child: Text(n, style: AppType.meta.copyWith(fontWeight: FontWeight.w800, color: fg)),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, style: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: labelColor)),
          ]),
        );
    Widget line(Gradient? g, {Color? c}) => Expanded(child: Container(height: 2, margin: const EdgeInsets.only(bottom: 18), decoration: BoxDecoration(gradient: g, color: c)));
    return Semantics(
      label: 'Step 1 share your ID, step 2 your admin approves, step 3 sign in',
      child: ExcludeSemantics(
        child: Row(children: [
          step('1', 'Share ID', bg: AppColors.teal700, fg: AppColors.surface),
          line(const LinearGradient(colors: [AppColors.teal700, AppColors.line])),
          step('2', 'Admin approves', bg: AppColors.surface, border: AppColors.amber500, fg: AppColors.amber700),
          line(null, c: AppColors.line),
          step('3', 'Sign in', bg: AppColors.lineSoft, fg: AppColors.ink500, labelColor: AppColors.ink500),
        ]),
      ),
    );
  }
}

/// Vector placeholder for IMG-03 (phone guarded by a shield).
class _ApprovalArt extends StatelessWidget {
  const _ApprovalArt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 220,
        height: 200,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            width: 76,
            height: 132,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.teal600, AppColors.teal800]),
            ),
          ),
          Positioned(
            right: 36,
            top: 92,
            child: Container(
              width: 52,
              height: 58,
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFDC25A), AppColors.amber600]),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(10), bottom: Radius.circular(26)),
                border: Border.all(color: const Color(0xFFFFF0CC), width: 2),
              ),
              child: const Icon(PhosphorIconsFill.lockSimple, color: AppColors.surface, size: 22),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A teal ring that grows and fades behind the shield, every 2 s.
class _PulseRing extends StatefulWidget {
  const _PulseRing();

  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 2));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = Curves.easeOut.transform(_c.value);
        final d = 56 + 64 * t;
        return Container(
          key: const Key('approval-pulse'),
          width: d,
          height: d,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.teal500.withValues(alpha: 0.16 * (1 - t)),
            border: Border.all(color: AppColors.teal500.withValues(alpha: 0.35 * (1 - t)), width: 2),
          ),
        );
      },
    );
  }
}
