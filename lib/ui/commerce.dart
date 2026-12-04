// §4 QtyStepper, AddButton (morphs into the stepper), CartBar.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'format.dart';

/// Teal pill with a white minus, the number and an amber plus. The number
/// rolls up or down when it changes. [big] is the item-sheet variant.
class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.qty, required this.onMinus, required this.onPlus, this.big = false, this.minusKey, this.plusKey});

  final num qty;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final bool big;
  final Key? minusKey;
  final Key? plusKey;

  @override
  Widget build(BuildContext context) {
    final num = _RollingNumber(text: formatQty(qty), style: AppType.num(big ? AppType.h1.copyWith(fontSize: 28) : AppType.title.copyWith(fontWeight: FontWeight.w800, color: AppColors.surface)));
    if (big) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        _BigBtn(key: minusKey, icon: PhosphorIconsBold.minus, label: 'Decrease quantity', onTap: onMinus, primary: false),
        SizedBox(width: 64, child: Center(child: num)),
        _BigBtn(key: plusKey, icon: PhosphorIconsBold.plus, label: 'Increase quantity', onTap: onPlus, primary: true),
      ]);
    }
    return Container(
      height: 36,
      decoration: BoxDecoration(color: AppColors.teal800, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _SmallBtn(key: minusKey, icon: PhosphorIconsBold.minus, color: AppColors.surface, label: 'Decrease', onTap: onMinus),
        ConstrainedBox(constraints: const BoxConstraints(minWidth: 24), child: Center(child: num)),
        _SmallBtn(key: plusKey, icon: PhosphorIconsBold.plus, color: AppColors.amber400, label: 'Increase', onTap: onPlus),
      ]),
    );
  }
}

class _SmallBtn extends StatelessWidget {
  const _SmallBtn({super.key, required this.icon, required this.color, required this.label, required this.onTap});
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 16, color: color)),
        ),
      );
}

class _BigBtn extends StatelessWidget {
  const _BigBtn({super.key, required this.icon, required this.label, required this.onTap, required this.primary});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: Pressable(
          semanticLabel: label,
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: primary ? AppGradients.primaryButton : null,
              color: primary ? null : AppColors.surface,
              border: primary ? null : Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(16),
              boxShadow: primary ? AppShadows.tealGlow : null,
            ),
            child: Icon(icon, size: 20, color: primary ? AppColors.surface : AppColors.ink900),
          ),
        ),
      );
}

class _RollingNumber extends StatelessWidget {
  const _RollingNumber({required this.text, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return Text(text, style: style);
    return AnimatedSwitcher(
      duration: AppMotion.standard,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(anim), child: child),
      ),
      child: Text(text, key: ValueKey(text), style: style),
    );
  }
}

/// 40×36 amber add button; when [qty] > 0 it morphs into a [QtyStepper]
/// (260 ms, easeOutBack).
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.qty, required this.onAdd, this.onMinus, this.onPlus, this.itemName = 'item', this.addKey});

  final num qty;
  final VoidCallback? onAdd;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final String itemName;
  final Key? addKey;

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    final child = qty > 0
        ? QtyStepper(key: const ValueKey('stepper'), qty: qty, onMinus: onMinus, onPlus: onPlus)
        : Tooltip(
            key: const ValueKey('add'),
            message: 'Add $itemName',
            child: Pressable(
              key: addKey,
              semanticLabel: 'Add $itemName',
              haptic: true,
              onTap: onAdd,
              child: Container(
                width: 40,
                height: 36,
                decoration: BoxDecoration(gradient: AppGradients.amberCta, borderRadius: BorderRadius.circular(12), boxShadow: AppShadows.amberGlow),
                child: const Icon(PhosphorIconsBold.plus, size: 18, color: AppColors.ink900),
              ),
            ),
          );
    if (reduce) return child;
    return AnimatedSwitcher(
      duration: AppMotion.addToCart,
      switchInCurve: AppMotion.addToCartCurve,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (c, a) => ScaleTransition(scale: a, alignment: Alignment.centerRight, child: FadeTransition(opacity: a, child: c)),
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerRight, children: [...previous, if (current != null) current]),
      child: child,
    );
  }
}

/// Floating 72 dp teal bar: cart tile with an amber count badge, units and
/// total, and an amber action button ("Review").
class CartBar extends StatelessWidget {
  const CartBar({super.key, required this.lines, required this.units, required this.total, required this.onAction, this.actionLabel = 'Review', this.actionKey, this.enabled = true});

  final int lines;
  final num units;
  final num total;
  final VoidCallback? onAction;
  final String actionLabel;
  final Key? actionKey;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        height: 72,
        padding: const EdgeInsets.only(left: 18, right: 10),
        decoration: BoxDecoration(gradient: AppGradients.tealPanel, borderRadius: BorderRadius.circular(AppRadius.hero), boxShadow: AppShadows.cartBar),
        child: Row(children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: 0,
                top: 4,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(13)),
                  child: const Icon(PhosphorIconsRegular.shoppingCartSimple, size: 20, color: AppColors.surface),
                ),
              ),
              Positioned(
                right: -1,
                top: -1,
                child: _Bump(
                  value: lines,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.amber500, borderRadius: BorderRadius.circular(9), border: Border.all(color: AppColors.teal800, width: 2)),
                    child: Text('$lines', style: AppType.num(AppType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.ink900))),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${formatQty(units)} ${units == 1 ? 'unit' : 'units'}', style: AppType.num(AppType.meta.copyWith(color: const Color(0xE6FFFFFF)))),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: AmountText(total, size: 18, color: AppColors.surface)),
            ]),
          ),
          Pressable(
            key: actionKey,
            haptic: true,
            semanticLabel: actionLabel,
            onTap: enabled ? onAction : null,
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(gradient: enabled ? AppGradients.amberCta : null, color: enabled ? null : const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(AppRadius.button)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(actionLabel, style: AppType.buttonMd.copyWith(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink900)),
                const SizedBox(width: 8),
                const Icon(PhosphorIconsBold.arrowRight, size: 18, color: AppColors.ink900),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Badge bump 1 → 1.25 → 1 whenever [value] changes.
class _Bump extends StatefulWidget {
  const _Bump({required this.value, required this.child});
  final int value;
  final Widget child;

  @override
  State<_Bump> createState() => _BumpState();
}

class _BumpState extends State<_Bump> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: AppMotion.addToCart);

  @override
  void didUpdateWidget(_Bump old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !context.reduceMotion) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(scale: 1 + 0.25 * (1 - (2 * _c.value - 1).abs()), child: child),
        child: widget.child,
      );
}
