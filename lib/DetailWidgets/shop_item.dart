// lib/widgets/shop_item_card.dart
import 'package:ezbiz/helper/cart_formulas.dart' show rateText;
import 'package:ezbiz/helper/num_parse.dart';
import 'package:flutter/material.dart';

class ShopItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final double rate;
  /// Stock on hand; may be negative or fractional (items sold by MTR).
  final num stock;
  final String uom;
  final VoidCallback onAdd;
  // final VoidCallback? onAdd;
  final bool showAddButton; // ✅ NEW
  /// Read-only wholesale rate (item_price2), shown next to the rate; null hides it.
  final double? wholesale;


   const ShopItemCard({
    super.key,
    required this.item,
    required this.rate,
    required this.stock,
    required this.uom,
    required this.onAdd,
    this.showAddButton = true, // ✅ default ON
    this.wholesale,
  });


  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0A8371), Color(0xFF0B9A85)],
              ),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.inventory_2_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asText(item['item_name'], fallback: 'No Name'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFFAF8),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.inventory,
                          size: 14, color: Color(0xFF0A8371)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Stock: ${qtyText(stock)}',
                      style: TextStyle(
                          fontSize: 13, color: Colors.grey[600]),
                    ),
                    const SizedBox(width: 12),
                    const Icon(Icons.currency_rupee,
                        size: 14, color: Colors.grey),
                    Text(
                      '$rate${uom.isNotEmpty ? ' / $uom' : ''}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[800],
                      ),
                    ),
                    if (wholesale != null) ...[
                      const SizedBox(width: 12),
                      Text(
                        'Wholesale: ${rateText(wholesale!)}',
                        key: const Key('wholesale-rate'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
         if (showAddButton)
  Container(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF0A8371), Color(0xFF0B9A85)],
      ),
      borderRadius: BorderRadius.circular(15),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF0A8371).withOpacity(0.3),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: IconButton(
      icon: const Icon(Icons.add, color: Colors.white, size: 24),
      onPressed: onAdd,
    ),
  ),

        ],
      ),
    );
  }
}
