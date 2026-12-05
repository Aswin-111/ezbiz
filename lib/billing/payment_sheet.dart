// Payment step of a new bill (§6.9): mode tiles, amount received, balances,
// and Swipe to save (replaces the old "Save bill?" dialog; the warning stays
// visible next to the swipe). Same arithmetic as before: payment.dart's
// defaultReceivedPaise / parseReceivedPaise / BalanceView.
import 'package:ezbiz/billing/payment.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class PaymentChoice {
  final PayMode mode;
  final int receivedPaise;
  const PaymentChoice(this.mode, this.receivedPaise);
}

/// Shown under the swipe; the same words the confirmation dialog used.
const kBillLockText = "Bills can't be edited after saving.";

Future<PaymentChoice?> showPaymentSheet(BuildContext context, {required int totalPaise, required int oldBalancePaise, String? customerName, String? confirmText}) {
  return showModalBottomSheet<PaymentChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
    builder: (_) => PaymentSheet(totalPaise: totalPaise, oldBalancePaise: oldBalancePaise, customerName: customerName, confirmText: confirmText),
  );
}

class PaymentSheet extends StatefulWidget {
  const PaymentSheet({super.key, required this.totalPaise, required this.oldBalancePaise, this.customerName, this.confirmText});
  final int totalPaise;
  final int oldBalancePaise;
  final String? customerName;
  /// The "can't edit" warning shown next to the swipe.
  final String? confirmText;

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  PayMode _mode = PayMode.cash;
  late final TextEditingController _amount = TextEditingController(text: paiseToFixed(widget.totalPaise));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _setMode(PayMode m) {
    setState(() {
      _mode = m;
      _amount.text = paiseToFixed(defaultReceivedPaise(m, widget.totalPaise));
    });
  }

  void _setAmount(int paise) => setState(() => _amount.text = paiseToFixed(paise));

  static IconData _icon(PayMode m) => switch (m) {
        PayMode.cash => PhosphorIconsRegular.money,
        PayMode.upi => PhosphorIconsRegular.qrCode,
        PayMode.credit => PhosphorIconsRegular.clockCountdown,
      };

  @override
  Widget build(BuildContext context) {
    final received = parseReceivedPaise(_amount.text);
    final view = BalanceView(oldPaise: widget.oldBalancePaise, billPaise: widget.totalPaise, receivedPaise: received ?? 0);
    final rowStyle = AppType.num(AppType.body.copyWith(fontWeight: FontWeight.w600, color: AppColors.ink700));
    Widget line(String label, int paise, {bool bold = false, Key? key}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(label, style: bold ? AppType.title : rowStyle)),
            // Text kept as '₹<amount>' (tests read these keys).
            Text('₹${paiseToFixed(paise)}', key: key, style: bold ? AppType.num(AppType.h3.copyWith(fontWeight: FontWeight.w800, color: AppColors.amber700)) : rowStyle),
          ]),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // Scrolls when the keyboard (amount field) leaves less room than the sheet.
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.paddingOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(3)))),
          const SizedBox(height: 14),
          if (widget.customerName != null && widget.customerName!.isNotEmpty) Text('NEW BILL · ${widget.customerName!.toUpperCase()}', style: AppType.overline, maxLines: 1, overflow: TextOverflow.ellipsis),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text('Payment', style: AppType.h2)),
            AmountText(fromPaise(widget.totalPaise), size: 22),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            for (final m in PayMode.values) ...[
              if (m != PayMode.values.first) const SizedBox(width: 10),
              Expanded(child: _ModeTile(mode: m, icon: _icon(m), selected: _mode == m, onTap: () => _setMode(m))),
            ],
          ]),
          const SizedBox(height: 16),
          Text('Amount received now', style: AppType.label),
          const SizedBox(height: 6),
          TextField(
            key: const Key('amount-received'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
            style: AppType.num(AppType.h2.copyWith(fontSize: 22)),
            decoration: InputDecoration(
              prefixText: '₹ ',
              prefixStyle: AppType.h3.copyWith(color: AppColors.ink400),
              errorText: received == null ? 'Enter an amount of 0 or more' : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AppChip(key: const Key('pay-full'), label: 'Full ${formatRupees(fromPaise(widget.totalPaise))}', selected: received == widget.totalPaise, onTap: () => _setAmount(widget.totalPaise)),
            AppChip(key: const Key('pay-nothing'), label: 'Nothing', selected: received == 0, onTap: () => _setAmount(0)),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(AppRadius.card)),
            child: Column(children: [
              line('Old balance', view.oldPaise, key: const Key('pay-old')),
              line('This bill', view.billPaise, key: const Key('pay-bill')),
              line('Received', view.receivedPaise, key: const Key('pay-received')),
              const Divider(height: 16),
              line('New balance', view.newPaise, bold: true, key: const Key('pay-new')),
            ]),
          ),
          const SizedBox(height: 18),
          SwipeToConfirm(
            thumbKey: const Key('pay-confirm'),
            label: 'Swipe to save bill',
            semanticAction: 'Save bill',
            confirmTitle: widget.confirmText ?? kBillLockText,
            enabled: received != null,
            onConfirmed: () => Navigator.pop(context, PaymentChoice(_mode, received!)),
          ),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(PhosphorIconsRegular.lockSimple, size: 16, color: AppColors.amber700),
            const SizedBox(width: 6),
            Flexible(child: Text(widget.confirmText ?? kBillLockText, key: const Key('bill-lock-note'), textAlign: TextAlign.center, style: AppType.meta.copyWith(color: AppColors.amberNoteText))),
          ]),
        ]),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.mode, required this.icon, required this.selected, required this.onTap});
  final PayMode mode;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        key: Key('pay-mode-${mode.code}'),
        onTap: onTap,
        child: Container(
          height: 76,
          decoration: BoxDecoration(
            gradient: selected ? AppGradients.tealPanel : null,
            color: selected ? null : AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: selected ? null : Border.all(color: AppColors.line),
          ),
          child: Stack(children: [
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 22, color: selected ? AppColors.surface : AppColors.teal700),
                const SizedBox(height: 6),
                Text(mode.label, style: AppType.title.copyWith(fontSize: 14, color: selected ? AppColors.surface : AppColors.ink900)),
              ]),
            ),
            if (selected)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(color: AppColors.amber500, shape: BoxShape.circle),
                  child: const Icon(PhosphorIconsBold.check, size: 12, color: AppColors.ink900),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
