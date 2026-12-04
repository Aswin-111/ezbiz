// §4 BottomNav (icons only), AppBottomSheet, EmptyState, SkeletonList,
// AppSnackbar, ScreenHeader.
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'app_button.dart';

class NavItem {
  const NavItem({required this.icon, required this.activeIcon, required this.label, this.key});
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final Key? key;
}

/// Floating white bar, 64 dp, radius 22. Four icons, no labels, no expanding
/// pill, no ＋ button. Active = teal icon (fill) + 5 dp amber dot under it.
class BottomNav extends StatelessWidget {
  const BottomNav({super.key, required this.items, required this.index, required this.onTap});

  static const defaultItems = [
    NavItem(icon: PhosphorIconsRegular.house, activeIcon: PhosphorIconsFill.house, label: 'Home', key: Key('nav-home')),
    NavItem(icon: PhosphorIconsRegular.users, activeIcon: PhosphorIconsFill.users, label: 'Customers', key: Key('nav-customers')),
    NavItem(icon: PhosphorIconsRegular.receipt, activeIcon: PhosphorIconsFill.receipt, label: 'History', key: Key('nav-history')),
    NavItem(icon: PhosphorIconsRegular.chartBar, activeIcon: PhosphorIconsFill.chartBar, label: 'Insights', key: Key('nav-insights')),
  ];

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.lineSoft),
          boxShadow: AppShadows.nav,
        ),
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Tooltip(
                message: items[i].label,
                child: Semantics(
                  button: true,
                  selected: i == index,
                  label: items[i].label,
                  child: InkResponse(
                    key: items[i].key,
                    radius: 28,
                    onTap: () => onTap(i),
                    child: SizedBox(
                      height: 56,
                      child: Stack(alignment: Alignment.center, children: [
                        ExcludeSemantics(
                          child: AnimatedSwitcher(
                            duration: AppMotion.standard,
                            child: Icon(
                              i == index ? items[i].activeIcon : items[i].icon,
                              key: ValueKey(i == index),
                              size: 24,
                              color: i == index ? AppColors.teal700 : AppColors.ink500,
                            ),
                          ),
                        ),
                        if (i == index)
                          Positioned(
                            bottom: 6,
                            child: Container(width: 5, height: 5, decoration: const BoxDecoration(color: AppColors.amber500, shape: BoxShape.circle)),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Radius 28 top, 40×5 grabber, 20 dp sides, 24 dp bottom, scrim (§4).
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder, bool isScrollControlled = true, bool isDismissible = true}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
    builder: (c) => AppBottomSheet(child: builder(c)),
  );
}

class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 10),
        Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(3)))),
        Flexible(child: Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 24), child: child)),
      ]),
    );
  }
}

/// Image or clip (160 dp), title, one line of body, optional button.
/// Asset names of the processed images and clips (§11–§12). Any of them may
/// be missing from a build; every slot falls back to the next option.
abstract final class AppArt {
  static const emptyCartAnim = 'assets/anim/empty_cart.webp';
  static const emptyCart = 'assets/images/empty_cart.webp';
  static const searchingAnim = 'assets/anim/searching.webp';
  static const noResults = 'assets/images/no_results.webp';
  static const offlineAnim = 'assets/anim/offline.webp';
  static const offline = 'assets/images/offline.webp';
  static const printingAnim = 'assets/anim/printing.webp';
  static const printer = 'assets/images/printer.webp';
  static const syncingAnim = 'assets/anim/syncing.webp';
  static const waitingAnim = 'assets/anim/waiting_approval.webp';
  static const deviceApproval = 'assets/images/device_approval.webp';
  static const noCustomers = 'assets/images/no_customers.webp';
  static const insightsEmpty = 'assets/images/insights_empty.webp';
  static const billSavedAnim = 'assets/anim/bill_saved.webp';
  static const billSaved = 'assets/images/bill_saved.webp';

  /// "assets/anim/x.webp" → "assets/anim/x_poster.png".
  static String posterOf(String anim) => anim.replaceFirst(RegExp(r'\.webp$'), '_poster.png');
}

/// A clip (animated WebP, silent) when present and motion is allowed, else
/// its poster, else the still image, else an icon in a soft circle. Animated
/// images stop when their route or tab is off screen (TickerMode), so loops
/// pause by themselves. Never used inside list rows.
class Illustration extends StatelessWidget {
  const Illustration({super.key, this.anim, this.image, this.icon, this.size = 160});

  final String? anim;
  final String? image;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    Widget iconFallback() => Container(
          width: size * 0.6,
          height: size * 0.6,
          decoration: const BoxDecoration(color: AppColors.teal50, shape: BoxShape.circle),
          child: Icon(icon ?? PhosphorIconsRegular.magnifyingGlass, size: size * 0.26, color: AppColors.teal700),
        );
    Widget asset(String path, Widget Function() orElse) =>
        Image.asset(path, width: size, height: size, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, __, ___) => orElse());
    // A clip shows its poster (or the still) until its first frame is decoded.
    Widget clip(String path, Widget Function() orElse) => Image.asset(
          path,
          width: size,
          height: size,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => orElse(),
          frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : asset(AppArt.posterOf(path), orElse),
        );
    Widget still() => image == null ? iconFallback() : asset(image!, iconFallback);
    Widget child;
    if (anim == null) {
      child = still();
    } else if (reduce) {
      child = asset(AppArt.posterOf(anim!), still); // posters only under reduce motion
    } else {
      child = clip(anim!, still);
    }
    return ExcludeSemantics(child: SizedBox(width: size, height: size, child: Center(child: child)));
  }
}

/// Image or clip (160 dp), title, one line of body, optional button.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.body, this.image, this.anim, this.icon, this.actionLabel, this.onAction, this.imageSize = 160});

  final String title;
  final String? body;
  /// Still image (IMG-xx); [icon] is the fallback when it is missing.
  final String? image;
  /// Optional clip (ANIM-xx), preferred over [image] when present.
  final String? anim;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double imageSize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Illustration(anim: anim, image: image, icon: icon, size: imageSize),
        const SizedBox(height: 12),
        Text(title, style: AppType.h3, textAlign: TextAlign.center),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(body!, style: AppType.body.copyWith(color: AppColors.ink500), textAlign: TextAlign.center),
        ],
        if (actionLabel != null) ...[
          const SizedBox(height: 18),
          AppButton(label: actionLabel!, onPressed: onAction, size: AppButtonSize.md, expand: false, variant: AppButtonVariant.secondary),
        ],
      ]),
    );
  }
}

/// Small inline banner (offline / syncing): optional 40 dp clip or icon,
/// one line of text, optional action.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.text, this.anim, this.icon = PhosphorIconsRegular.info, this.actionLabel, this.onAction, this.warning = false});

  final String text;
  final String? anim;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final fg = warning ? AppColors.amberNoteText : AppColors.teal800;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(color: warning ? AppColors.amber50 : AppColors.teal50, borderRadius: BorderRadius.circular(AppRadius.input)),
      child: Row(children: [
        anim == null
            ? Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 20, color: fg))
            : Illustration(anim: anim, icon: icon, size: 40),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: AppType.meta.copyWith(color: fg))),
        if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ]),
    );
  }
}

/// Grey/white shimmer blocks shaped like the real rows.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 6, this.rowHeight = 76, this.padding = const EdgeInsets.symmetric(horizontal: AppSpace.gutter)});
  final int count;
  final double rowHeight;
  final EdgeInsetsGeometry padding;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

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
    Widget block(double w, double h, {double r = 8}) => Container(width: w, height: h, decoration: BoxDecoration(color: AppColors.lineSoft, borderRadius: BorderRadius.circular(r)));
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Opacity(
          opacity: context.reduceMotion ? 0.8 : 0.55 + 0.45 * (1 - (2 * _c.value - 1).abs()),
          child: ListView.separated(
            padding: widget.padding,
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            itemCount: widget.count,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpace.cardGap),
            itemBuilder: (_, __) => Container(
              height: widget.rowHeight,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.card), border: Border.all(color: AppColors.lineSoft)),
              child: Row(children: [
                block(46, 46, r: 14),
                const SizedBox(width: 12),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [block(160, 12), const SizedBox(height: 8), block(100, 10)])),
                block(56, 14),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating ink pill, radius 16, icon + text, 16 dp above the bottom.
void showAppSnackbar(BuildContext context, String message, {IconData icon = PhosphorIconsRegular.info, SnackBarAction? action, Duration duration = const Duration(seconds: 3)}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    duration: duration,
    action: action,
    content: Row(children: [
      Icon(icon, size: 18, color: AppColors.amber400),
      const SizedBox(width: 10),
      Expanded(child: Text(message)),
    ]),
  ));
}

/// Screen header: back button (optional), overline, title, trailing.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, this.overline, required this.title, this.onBack, this.trailing, this.titleKey});

  final String? overline;
  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 0),
      child: Row(children: [
        if (onBack != null) ...[
          SquareIconButton(icon: PhosphorIconsRegular.caretLeft, tooltip: 'Back', onPressed: onBack),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (overline != null) Text(overline!.toUpperCase(), style: AppType.overline),
            Text(title, key: titleKey, style: AppType.h2.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}
