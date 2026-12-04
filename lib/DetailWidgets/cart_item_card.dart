// §6.8 cart line: monogram, name, "2 × ₹100.01" (net rate as stored),
// "15% OFF" chip, line total, edit and remove. Values are read from the line
// exactly as the cart stored them (money.dart computed them); display only.
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class CartItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const CartItemCard({
    Key? key,
    required this.item,
    required this.onEdit,
    required this.onDelete,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final name = asText(item['item_name'], fallback: 'No Name');
    final qty = asDouble(item['qty']);
    final free = asDouble(item['free']);
    final disc = asDouble(item['discount'] ?? item['item_disc']);
    final net = item['netrate'] != null ? asDouble(item['netrate']) : null;
    final meta = AppType.num(AppType.meta);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card), side: const BorderSide(color: AppColors.lineSoft)),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(children: [
              MonogramTile(name, size: 42, radius: 13),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: AppType.title.copyWith(fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(net != null ? '${formatQty(qty)} × ${formatRupees(net)}' : 'Qty: ${formatQty(qty)}', key: const Key('cart-line-qty'), style: meta),
                    if (free > 0) Text('+${formatQty(free)} free', style: meta),
                    if (disc > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.teal100, borderRadius: BorderRadius.circular(6)),
                        child: Text('${formatQty(disc)}% OFF', style: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.teal800)),
                      ),
                  ]),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                AmountText(asDouble(item['subtotal']), size: 15, key: const Key('cart-line-total')),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    key: const Key('cart-edit'),
                    tooltip: 'Edit item',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(PhosphorIconsRegular.pencilSimple, size: 20, color: AppColors.teal700),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    key: const Key('cart-delete'),
                    tooltip: 'Remove item',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(PhosphorIconsRegular.trash, size: 20, color: AppColors.dangerText),
                    onPressed: onDelete,
                  ),
                ]),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
