// §4 AppButton: primary / accent / secondary / destructive / ghost, lg or md.
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'basics.dart';

enum AppButtonVariant { primary, accent, secondary, destructive, ghost }

enum AppButtonSize { lg, md }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.lg,
    this.icon,
    this.trailing,
    this.trailingIcon,
    this.loading = false,
    this.expand = true,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  /// Trailing amount pill text (e.g. "₹200.01"), shown in a translucent pill.
  final String? trailing;
  final IconData? trailingIcon;
  /// Keeps the width and shows a 20 dp spinner instead of the label.
  final bool loading;
  final bool expand;
  final String? semanticLabel;

  bool get _enabled => onPressed != null && !loading;

  @override
  Widget build(BuildContext context) {
    final height = size == AppButtonSize.lg ? 56.0 : 48.0;
    final text = (size == AppButtonSize.lg ? AppType.buttonLg : AppType.buttonMd);
    final disabled = onPressed == null;

    Gradient? gradient;
    Color? bg;
    Color fg;
    Border? border;
    List<BoxShadow>? shadow;
    switch (variant) {
      case AppButtonVariant.primary:
        gradient = disabled ? null : AppGradients.primaryButton;
        fg = AppColors.surface;
        shadow = disabled ? null : AppShadows.tealGlow;
      case AppButtonVariant.accent:
        gradient = disabled ? null : AppGradients.amberCta;
        fg = AppColors.ink900;
        shadow = disabled ? null : AppShadows.amberGlow;
      case AppButtonVariant.secondary:
        bg = AppColors.surface;
        fg = AppColors.teal700;
        border = Border.all(color: AppColors.line);
      case AppButtonVariant.destructive:
        bg = AppColors.dangerBg;
        fg = AppColors.dangerText;
      case AppButtonVariant.ghost:
        bg = Colors.transparent;
        fg = AppColors.teal700;
    }
    if (disabled && variant != AppButtonVariant.ghost) {
      bg = AppColors.lineSoft;
      fg = AppColors.ink400;
      border = null;
    }

    final label = Text(this.label, style: text.copyWith(color: fg), maxLines: 1, overflow: TextOverflow.ellipsis);
    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: trailing != null ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
      children: [
        if (trailing != null) const SizedBox(width: 12),
        if (icon != null) ...[Icon(icon, size: size == AppButtonSize.lg ? 20 : 18, color: variant == AppButtonVariant.primary && !disabled ? AppColors.amber400 : fg), SizedBox(width: size == AppButtonSize.lg ? 10 : 8)],
        if (trailing != null) Expanded(child: label) else Flexible(child: label),
        if (trailingIcon != null && trailing == null) ...[const SizedBox(width: 10), Icon(trailingIcon, size: 20, color: fg)],
        if (trailing != null)
          Container(
            height: height - 16,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(13)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(trailing!, style: text.copyWith(color: fg, fontWeight: FontWeight.w800, fontFeatures: AppType.tabular)),
              if (trailingIcon != null) ...[const SizedBox(width: 6), Icon(trailingIcon, size: 18, color: AppColors.amber400)],
            ]),
          ),
      ],
    );
    // Loading keeps the label's layout (invisible) so the width never jumps.
    final content = loading
        ? Stack(alignment: Alignment.center, children: [
            Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: row),
            SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg)),
          ])
        : row;

    final box = Container(
      height: height,
      width: expand ? double.infinity : null,
      padding: EdgeInsets.symmetric(horizontal: trailing != null ? 8 : (size == AppButtonSize.lg ? 20 : 12)),
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? bg : null,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: border,
        boxShadow: shadow,
      ),
      // widthFactor 1 when not expanded: hug the content instead of filling
      // a bounded parent (Container.alignment would always fill it).
      child: Center(widthFactor: expand ? null : 1, child: content),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: semanticLabel ?? (loading ? this.label : null),
      child: Pressable(onTap: _enabled ? onPressed : null, haptic: variant == AppButtonVariant.primary, child: box),
    );
  }
}

/// A 44 dp square icon button with a white fill and 1 px line border
/// (back, bell, settings). Always has a tooltip.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.badge = false, this.size = 44, this.background = AppColors.surface, this.iconColor = AppColors.ink900, this.bordered = true});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool badge;
  final double size;
  final Color background;
  final Color iconColor;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.tile), side: bordered ? const BorderSide(color: AppColors.line) : BorderSide.none),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.tile),
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(alignment: Alignment.center, children: [
                Icon(icon, size: 21, color: iconColor),
                if (badge)
                  Positioned(
                    top: 10,
                    right: 11,
                    child: Container(width: 8, height: 8, decoration: BoxDecoration(color: AppColors.amber500, shape: BoxShape.circle, border: Border.all(color: AppColors.surface, width: 2))),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
