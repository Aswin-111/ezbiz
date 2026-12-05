// Small building blocks: press feedback, AmountText, AppCard, SectionHeader,
// MonogramTile, BrandLogo.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'format.dart';

/// Press feedback (§3.5 press): scale 0.97 for 120 ms, optional light haptic.
/// Under reduce motion the scale is skipped.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.haptic = false, this.borderRadius, this.semanticLabel});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool haptic;
  final BorderRadius? borderRadius;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final scale = (_down && !context.reduceMotion) ? AppMotion.pressScale : 1.0;
    return Semantics(
      button: enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        onLongPress: widget.onLongPress,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.lightImpact();
                widget.onTap!();
              },
        child: AnimatedScale(scale: scale, duration: AppMotion.press, curve: Curves.easeOut, child: widget.child),
      ),
    );
  }
}

/// §3.3 amount: ₹ and .paise at ~55 % size in a softer solid tone (not
/// opacity, which drops small text below WCAG 4.5:1), whole rupees full size.
/// Indian grouping, tabular figures.
class AmountText extends StatelessWidget {
  const AmountText(
    this.rupees, {
    super.key,
    this.size = 16,
    this.weight = FontWeight.w800,
    this.color = AppColors.ink900,
    this.symbolColor,
    this.paiseColor,
    this.compact = false,
    this.showPaise = true,
    this.tracking,
  });

  final num rupees;
  final double size;
  final FontWeight weight;
  final Color color;
  final Color? symbolColor;
  final Color? paiseColor;
  final bool compact;
  final bool showPaise;
  final double? tracking;

  /// Default ₹ colour: ink900 → ink700, white → 95 % white (on teal), any
  /// other colour unchanged. Each passes 4.5:1 wherever [color] does.
  static Color symbolFor(Color color) => switch (color) {
        AppColors.ink900 => AppColors.ink700,
        AppColors.surface => const Color(0xF2FFFFFF),
        _ => color,
      };

  /// Default .paise colour: ink900 → ink500, white → 90 % white, any other
  /// colour unchanged.
  static Color paiseFor(Color color) => switch (color) {
        AppColors.ink900 => AppColors.ink500,
        AppColors.surface => const Color(0xE6FFFFFF),
        _ => color,
      };

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontFamily: AppType.family,
      fontFamilyFallback: AppType.fallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: tracking ?? (size >= 28 ? -size * 0.025 : 0),
      fontFeatures: AppType.tabular,
      height: 1.15,
    );
    final small = base.copyWith(fontSize: size * 0.55, letterSpacing: 0);
    final plain = formatRupees(rupees);
    if (compact) {
      final c = compactRupees(rupees, symbol: false);
      return Text.rich(
        TextSpan(children: [
          TextSpan(text: rupees < 0 ? '−₹' : '₹', style: small.copyWith(color: symbolColor ?? symbolFor(color))),
          TextSpan(text: c.replaceFirst('−', ''), style: base),
        ]),
        semanticsLabel: compactRupees(rupees),
      );
    }
    final p = displayPaise(rupees).abs();
    final whole = indianGroup(p ~/ 100);
    final paise = (p % 100).toString().padLeft(2, '0');
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: rupees < 0 ? '−₹' : '₹', style: small.copyWith(color: symbolColor ?? symbolFor(color))),
        TextSpan(text: whole, style: base),
        if (showPaise) TextSpan(text: '.$paise', style: small.copyWith(color: paiseColor ?? paiseFor(color))),
      ]),
      semanticsLabel: plain,
      maxLines: 1,
      softWrap: false,
    );
  }
}

/// §4 AppCard: white, radius 20, 1 px lineSoft border; [raised] adds elevation 2.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.raised = false, this.radius = AppRadius.card, this.color = AppColors.surface, this.borderColor = AppColors.lineSoft, this.onTap, this.borderWidth = 1});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool raised;
  final double radius;
  final Color color;
  final Color borderColor;
  final double borderWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    Widget body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: r,
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: raised ? AppShadows.raised : null,
      ),
      child: child,
    );
    if (onTap != null) body = Pressable(onTap: onTap, child: body);
    return body;
  }
}

/// §4 SectionHeader: h3 title + trailing link (13/700 teal, chevron).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.actionKey});

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: Text(title, style: AppType.title.copyWith(fontWeight: FontWeight.w800))),
      if (action != null)
        InkWell(
          key: actionKey,
          onTap: onAction,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(action!, style: AppType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.teal700)),
              const Icon(PhosphorIconsRegular.caretRight, size: 16, color: AppColors.teal700),
            ]),
          ),
        ),
    ]);
  }
}

/// The four monogram tints (§4 MonogramTile), picked by a stable hash.
enum MonoTint { teal, amber, sand, mint }

class _TintStyle {
  const _TintStyle(this.gradient, this.text);
  final List<Color> gradient;
  final Color text;
}

const _tints = {
  MonoTint.teal: _TintStyle([AppColors.teal600, AppColors.teal800], AppColors.surface),
  MonoTint.amber: _TintStyle([AppColors.amber100, AppColors.amber200], AppColors.amber700),
  MonoTint.sand: _TintStyle([Color(0xFFEFECE4), Color(0xFFE1DCCF)], AppColors.ink700),
  MonoTint.mint: _TintStyle([Color(0xFFDCF1E6), Color(0xFFB8E3CF)], AppColors.teal800),
};

/// Two letters from a name: first letters of the first two words that have
/// letters; leading digits are used only when the name has no letters.
String monogramOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final lettered = words.where((w) => RegExp(r'[A-Za-zഀ-ൿ]').hasMatch(w)).toList();
  String firstLetter(String w) => RegExp(r'[A-Za-zഀ-ൿ]').firstMatch(w)!.group(0)!;
  if (lettered.isEmpty) {
    final digits = name.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? '?' : digits.substring(0, digits.length >= 2 ? 2 : 1);
  }
  if (lettered.length == 1) {
    final letters = lettered.first.replaceAll(RegExp(r'[^A-Za-zഀ-ൿ]'), '');
    return (letters.length >= 2 ? letters.substring(0, 2) : letters).toUpperCase();
  }
  return (firstLetter(lettered[0]) + firstLetter(lettered[1])).toUpperCase();
}

/// Stable across runs and builds (no String.hashCode, which is per-process).
MonoTint monogramTint(String name) {
  var h = 0;
  for (final c in name.trim().toUpperCase().codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return MonoTint.values[h % MonoTint.values.length];
}

class MonogramTile extends StatelessWidget {
  const MonogramTile(this.name, {super.key, this.size = 48, this.radius});

  final String name;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final t = _tints[monogramTint(name)]!;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius ?? (size >= 48 ? 16 : 14)),
          gradient: LinearGradient(begin: const Alignment(-0.5, -0.87), end: const Alignment(0.5, 0.87), colors: t.gradient),
        ),
        child: Text(monogramOf(name), style: TextStyle(fontFamily: AppType.family, fontSize: size * 0.32, fontWeight: FontWeight.w800, color: t.text)),
      ),
    );
  }
}

/// The owner's logo (white circle, "Ez Biz", tagline). One widget so the
/// file can be swapped for a bigger one in one place.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 48});

  static const asset = 'assets/brand/logo.png';
  final double size;

  @override
  Widget build(BuildContext context) {
    // The source is 2048 px; decode only what the screen needs.
    final px = (size * (MediaQuery.maybeDevicePixelRatioOf(context) ?? 3)).round();
    return Image.asset(
      asset,
      width: size,
      height: size,
      cacheWidth: px,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'EzBiz',
      errorBuilder: (_, __, ___) => SizedBox(width: size, height: size),
    );
  }
}
