// §6.6 catalogue row: monogram, name (up to 2 lines), rate + "MRP ₹250" +
// "WS ₹21.00" / "WS —", stock pill, amber add button. Rows already in the
// cart get a mint background and teal border. Border only, no shadow (2,000+
// rows must scroll fast).
import 'package:ezbiz/helper/cart_formulas.dart' show rateText;
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class ShopItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final double rate;
  /// Stock on hand; may be negative or fractional (items sold by MTR).
  final num stock;
  final String uom;
  final VoidCallback onAdd;
  final bool showAddButton;
  /// Read-only wholesale rate (item_price2), shown next to the rate; null hides it.
  final double? wholesale;
  /// Already in the cart: tinted row, "In cart" instead of the add button
  /// (tapping it still runs [onAdd], which explains how to change it).
  final bool inCart;
  /// Tapping the row (not the button); defaults to [onAdd].
  final VoidCallback? onTap;

  const ShopItemCard({
    super.key,
    required this.item,
    required this.rate,
    required this.stock,
    required this.uom,
    required this.onAdd,
    this.showAddButton = true,
    this.wholesale,
    this.inCart = false,
    this.onTap,
  });

  /// "WS ₹112.00" or "WS —" (display of the read-only wholesale rate).
  static String wholesaleText(double w) => w > 0 ? 'WS ₹${rateText(w)}' : 'WS —';

  @override
  Widget build(BuildContext context) {
    final name = asText(item['item_name'], fallback: 'No Name');
    final mrp = asDouble(item['item_mrp']);
    final metaStyle = AppType.num(AppType.meta.copyWith(fontWeight: FontWeight.w500));
    final tap = showAddButton ? (onTap ?? onAdd) : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
      child: Material(
        color: inCart ? AppColors.rowHighlight : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: inCart ? AppColors.teal200 : AppColors.lineSoft),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MonogramTile(name, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: AppType.title.copyWith(fontSize: 14, height: 19 / 14), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: formatRupees(rate), style: AppType.num(AppType.title.copyWith(fontWeight: FontWeight.w800))),
                          if (uom.isNotEmpty) TextSpan(text: ' / $uom', style: metaStyle),
                        ]),
                        key: const Key('item-rate'),
                      ),
                      if (mrp > 0) Text('MRP ${formatRupees(mrp, decimals: mrp != mrp.roundToDouble())}', style: metaStyle),
                      if (wholesale != null) Text(wholesaleText(wholesale!), key: const Key('wholesale-rate'), style: metaStyle),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Flexible(child: StockPill(stock, key: const Key('item-stock'))),
                    const SizedBox(width: 8),
                    const Spacer(),
                    if (showAddButton)
                      inCart
                          ? Pressable(
                              key: const Key('in-cart'),
                              semanticLabel: '$name is in the cart',
                              onTap: onAdd,
                              child: Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(color: AppColors.teal800, borderRadius: BorderRadius.circular(12)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(PhosphorIconsBold.check, size: 16, color: AppColors.amber400),
                                  const SizedBox(width: 6),
                                  Text('In cart', style: AppType.buttonMd.copyWith(fontSize: 13)),
                                ]),
                              ),
                            )
                          : AddButton(qty: 0, itemName: name, addKey: const Key('add-item'), onAdd: onAdd),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
