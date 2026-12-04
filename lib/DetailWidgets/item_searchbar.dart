// Catalogue search (§4 AppSearchField look): 52 dp, white, radius 16, search
// icon, clear button when there is text.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class ItemSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final FocusNode? focusNode;
  final String hint;

  const ItemSearchBar({
    Key? key,
    required this.controller,
    required this.onTap,
    required this.onChanged,
    required this.onClear,
    this.focusNode,
    this.hint = 'Search items',
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(color: AppColors.line),
          boxShadow: const [BoxShadow(color: Color(0x0A16201D), offset: Offset(0, 1), blurRadius: 2)],
        ),
        padding: const EdgeInsets.only(left: 14, right: 4),
        child: Row(children: [
          const Icon(PhosphorIconsRegular.magnifyingGlass, size: 20, color: AppColors.ink500),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onTap: onTap,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: AppType.body.copyWith(color: AppColors.ink900),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: AppType.body.copyWith(color: AppColors.ink400),
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              icon: const Icon(PhosphorIconsRegular.x, size: 18, color: AppColors.ink500),
              onPressed: onClear,
            ),
        ]),
      ),
    );
  }
}
