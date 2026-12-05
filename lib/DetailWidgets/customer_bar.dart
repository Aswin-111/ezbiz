import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// One-line customer bar shown instead of [CustomerInfoCard] while the item
/// search has focus and the keyboard is open (tall keyboards leave no room
/// for the full card). Tap to expand the card again.
class CustomerBar extends StatelessWidget {
  final String name;
  final VoidCallback onTap;

  const CustomerBar({super.key, required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 4, AppSpace.gutter, 4),
      child: Material(
        color: AppColors.teal50,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.input), side: const BorderSide(color: AppColors.teal200)),
        child: InkWell(
          key: const Key('customer-bar'),
          borderRadius: BorderRadius.circular(AppRadius.input),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(children: [
              const Icon(PhosphorIconsRegular.user, color: AppColors.teal700, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.title.copyWith(fontSize: 14, color: AppColors.teal900))),
              const Icon(PhosphorIconsRegular.caretDown, color: AppColors.teal700, size: 18),
            ]),
          ),
        ),
      ),
    );
  }
}
