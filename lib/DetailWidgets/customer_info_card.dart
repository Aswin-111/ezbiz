// Customer card at the top of the catalogue / cart: white, monogram, name,
// price-level badge (wholesale only; retail is the default), and the address
// and phone when they exist — never "N/A". Collapses to [CustomerBar] while
// the item search is typed into (small screens).
import 'package:ezbiz/HomeWidgets/customer_list.dart' show isBlankValue;
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class CustomerInfoCard extends StatelessWidget {
  final String custName;
  final String custAddress;
  final String custPhone;
  final String custType; // 'W' or 'R'

  const CustomerInfoCard({
    Key? key,
    required this.custName,
    required this.custAddress,
    required this.custPhone,
    required this.custType,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final address = isBlankValue(custAddress) ? '' : custAddress.trim();
    final phone = isBlankValue(custPhone) ? '' : custPhone.trim();
    final meta = AppType.num(AppType.meta.copyWith(fontWeight: FontWeight.w500));
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 4),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          MonogramTile(custName.isEmpty ? '?' : custName, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(custName, style: AppType.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (custType == 'W') ...[const SizedBox(width: 6), const StatusBadge('Wholesale', tone: BadgeTone.amber, square: true)],
              ]),
              if (address.isNotEmpty || phone.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(children: [
                  if (address.isNotEmpty) ...[
                    const Icon(PhosphorIconsRegular.mapPin, size: 14, color: AppColors.ink500),
                    const SizedBox(width: 4),
                    Flexible(child: Text(address, style: meta, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  if (address.isNotEmpty && phone.isNotEmpty) const SizedBox(width: 10),
                  if (phone.isNotEmpty) ...[
                    const Icon(PhosphorIconsRegular.phone, size: 14, color: AppColors.ink500),
                    const SizedBox(width: 4),
                    Text(phone, style: meta),
                  ],
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
