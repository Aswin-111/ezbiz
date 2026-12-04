// §6.15 "Order placed": a short success overlay (≈1.2 s) with a code check
// animation. It closes by itself and the caller then goes exactly where the
// app went before (the order PDF); "View order" is optional during it.
import 'dart:async';

import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

const kOrderPlacedDuration = Duration(milliseconds: 1200);

/// Shows the overlay; resolves to true only when the rep tapped "View order".
Future<bool> showOrderPlaced(BuildContext context, {String? orderNo, Duration duration = kOrderPlacedDuration}) async {
  HapticFeedback.mediumImpact();
  final r = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: AppColors.scrim,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (c, _, __) => _OrderPlaced(orderNo: orderNo, duration: duration),
    transitionBuilder: (c, a, _, child) => FadeTransition(opacity: a, child: child),
  );
  return r == true;
}

class _OrderPlaced extends StatefulWidget {
  const _OrderPlaced({required this.orderNo, required this.duration});
  final String? orderNo;
  final Duration duration;

  @override
  State<_OrderPlaced> createState() => _OrderPlacedState();
}

class _OrderPlacedState extends State<_OrderPlaced> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..forward();
  Timer? _timer;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () => _close(false));
  }

  void _close(bool view) {
    if (_closed || !mounted) return;
    _closed = true;
    _timer?.cancel();
    Navigator.of(context).pop(view);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    final title = widget.orderNo == null || widget.orderNo!.isEmpty ? 'Order placed' : 'Order #${widget.orderNo} placed';
    return Center(
      child: Material(
        key: const Key('order-placed'),
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.hero),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final t = reduce ? 1.0 : Curves.easeOutBack.transform(_c.value);
                return Transform.scale(
                  scale: 0.6 + 0.4 * t,
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppGradients.primaryButton, boxShadow: AppShadows.tealGlow),
                    child: Opacity(opacity: reduce ? 1 : _c.value, child: const Icon(PhosphorIconsBold.check, size: 48, color: AppColors.surface)),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Text(title, key: const Key('order-placed-title'), style: AppType.h2, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text('Opening the order PDF…', style: AppType.meta),
            if (widget.orderNo != null && widget.orderNo!.isNotEmpty) ...[
              const SizedBox(height: 12),
              TextButton(key: const Key('order-placed-view'), onPressed: () => _close(true), child: const Text('View order')),
            ],
          ]),
        ),
      ),
    );
  }
}
