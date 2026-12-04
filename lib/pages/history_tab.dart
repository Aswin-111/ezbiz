// History tab: Orders | Bills. Stage 4 replaces the lists with the summary
// card and date pill (§6.11); for now the existing lists sit under the new
// header and segmented tabs.
import 'package:ezbiz/pages/bill_history_page.dart';
import 'package:ezbiz/pages/order_history.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key, required this.showOrders, required this.showBills, this.initialBills = false});

  final bool showOrders;
  final bool showBills;
  final bool initialBills;

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  late int _index = widget.initialBills && widget.showBills ? 1 : 0;

  @override
  Widget build(BuildContext context) {
    final both = widget.showOrders && widget.showBills;
    final bills = both ? _index == 1 : !widget.showOrders;
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
          child: Text('History', style: AppType.h1),
        ),
        if (both)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 14, AppSpace.gutter, 4),
            child: SegmentedTabs(
              labels: const ['Orders', 'Bills'],
              keys: const [Key('history-orders'), Key('history-bills')],
              index: _index,
              onChanged: (i) => setState(() => _index = i),
            ),
          ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
            child: IndexedStack(index: bills ? 1 : 0, children: [
              widget.showOrders ? const OrderHistoryPage(embedded: true) : const SizedBox.shrink(),
              widget.showBills ? const BillHistoryPage(embedded: true) : const SizedBox.shrink(),
            ]),
          ),
        ),
      ]),
    );
  }
}
