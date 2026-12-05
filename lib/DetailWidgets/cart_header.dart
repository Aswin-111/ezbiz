// Header of the catalogue / cart screens (§6.6, §6.8): back, overline
// ("NEW ORDER", "NEW BILL", "EDITING ORDER #14"), customer name, and the
// price-level badge when it isn't the default.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class CartHeader extends StatelessWidget implements PreferredSizeWidget {
  const CartHeader({super.key, required this.overline, required this.title, required this.onBack, this.custType = ''});

  final String overline;
  final String title;
  final VoidCallback onBack;
  final String custType;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.ground,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 10, AppSpace.gutter, 0),
          child: Row(children: [
            SquareIconButton(icon: PhosphorIconsRegular.caretLeft, tooltip: 'Back', onPressed: onBack),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(overline, key: const Key('cart-overline'), style: AppType.overline),
                Text(title, style: AppType.h2.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            if (custType.toUpperCase() == 'W') const StatusBadge('Wholesale', tone: BadgeTone.amber, square: true),
          ]),
        ),
      ),
    );
  }
}

/// All / In cart switch above the list (the catalogue and the cart share one
/// screen); the close button returns to the cart.
class CartViewChips extends StatelessWidget {
  const CartViewChips({super.key, required this.showingCatalogue, required this.cartLines, required this.onCatalogue, required this.onCart});

  final bool showingCatalogue;
  final int cartLines;
  final VoidCallback onCatalogue;
  final VoidCallback onCart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, 8, 0),
      child: Row(children: [
        AppChip(key: const Key('chip-catalogue'), label: 'All', selected: showingCatalogue, onTap: onCatalogue),
        const SizedBox(width: 8),
        AppChip(key: const Key('chip-cart'), label: 'In cart', count: cartLines, selected: !showingCatalogue, onTap: onCart),
        const Spacer(),
        if (showingCatalogue)
          IconButton(key: const Key('catalogue-close'), tooltip: 'Back to the cart', icon: const Icon(PhosphorIconsRegular.x, size: 20), onPressed: onCart),
      ]),
    );
  }
}
