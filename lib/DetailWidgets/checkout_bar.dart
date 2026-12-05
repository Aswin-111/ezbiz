// §6.8 cart review bottom bar: white panel with the primary button and the
// total in a pill ("Place order · ₹200.01", "Continue to payment",
// "Save changes"). [total] and [onPressed] are read by the tests.
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class CheckoutBar extends StatelessWidget {
  final double total;
  /// Null disables the button (e.g. while an order is being sent).
  final VoidCallback? onPressed;
  final String title;

  const CheckoutBar({
    Key? key,
    required this.total,
    required this.onPressed,
    this.title = 'Place order',
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(AppSpace.gutter, 16, AppSpace.gutter, 16 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [BoxShadow(color: Color(0x1416201D), offset: Offset(0, -10), blurRadius: 30)],
      ),
      child: AppButton(
        key: const Key('checkout-action'),
        label: title,
        trailing: formatRupees(total),
        trailingIcon: PhosphorIconsBold.arrowRight,
        onPressed: onPressed,
      ),
    );
  }
}
