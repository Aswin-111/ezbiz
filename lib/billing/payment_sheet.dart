// Payment step of a new bill: mode, amount received, balances.
import 'package:ezbiz/billing/payment.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PaymentChoice {
  final PayMode mode;
  final int receivedPaise;
  const PaymentChoice(this.mode, this.receivedPaise);
}

Future<PaymentChoice?> showPaymentSheet(BuildContext context, {required int totalPaise, required int oldBalancePaise}) {
  return showModalBottomSheet<PaymentChoice>(
    context: context,
    isScrollControlled: true,
    builder: (_) => PaymentSheet(totalPaise: totalPaise, oldBalancePaise: oldBalancePaise),
  );
}

class PaymentSheet extends StatefulWidget {
  const PaymentSheet({super.key, required this.totalPaise, required this.oldBalancePaise});
  final int totalPaise;
  final int oldBalancePaise;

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

  @override
  Widget build(BuildContext context) {
    final received = parseReceivedPaise(_amount.text);
    final view = BalanceView(oldPaise: widget.oldBalancePaise, billPaise: widget.totalPaise, receivedPaise: received ?? 0);
    Widget line(String label, int paise, {bool bold = false, Key? key}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
            Text('₹${paiseToFixed(paise)}', key: key, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          ]),
        );
    // Scrolls when the keyboard (amount field) leaves less room than the sheet.
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Payment', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SegmentedButton<PayMode>(
            segments: [for (final m in PayMode.values) ButtonSegment(value: m, label: Text(m.label))],
            selected: {_mode},
            onSelectionChanged: (s) => _setMode(s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('amount-received'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
            decoration: InputDecoration(
              labelText: 'Amount received',
              prefixText: '₹',
              errorText: received == null ? 'Enter an amount of 0 or more' : null,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          line('Old balance', view.oldPaise, key: const Key('pay-old')),
          line('This bill', view.billPaise, key: const Key('pay-bill')),
          line('Received', view.receivedPaise, key: const Key('pay-received')),
          const Divider(),
          line('New balance', view.newPaise, bold: true, key: const Key('pay-new')),
          const SizedBox(height: 12),
          ElevatedButton(
            key: const Key('pay-confirm'),
            onPressed: received == null ? null : () => Navigator.pop(context, PaymentChoice(_mode, received)),
            child: const Text('Save Bill'),
          ),
        ],
      ),
    );
  }
}
