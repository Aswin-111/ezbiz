// §6.5 customer cards: monogram, name, "area · phone" (missing parts hidden,
// never "N/A"), price-level badge only when not the default (retail), dues in
// amber700 or "No dues". Tapping a card expands it with New order / New bill
// (only the modules the company has); in pick mode it starts that flow.
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/pages/app_shell.dart';
import 'package:ezbiz/pages/userdetail.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Text values the server sends for "nothing" (never shown on a card).
bool isBlankValue(Object? v) {
  final s = asText(v).trim();
  return s.isEmpty || const {'N/A', 'NA', 'NULL', '-', '—', '0'}.contains(s.toUpperCase());
}

class CustomerList extends StatefulWidget {
  final List<dynamic> users;
  final String searchName;
  final String? selectedArea;
  /// Orders-off companies: tapping a customer starts a bill.
  final bool billMode;
  final CompanyInfo company;
  final PickMode? pickMode;
  final VoidCallback? onPicked;

  const CustomerList({
    super.key,
    required this.users,
    required this.searchName,
    required this.selectedArea,
    this.billMode = false,
    this.company = CompanyInfo.ordersOnly,
    this.pickMode,
    this.onPicked,
  });

  @override
  State<CustomerList> createState() => _CustomerListState();
}

class _CustomerListState extends State<CustomerList> {
  String? _expanded;

  Future<void> _start(dynamic user, {required bool bill}) async {
    final prefs = await SharedPreferences.getInstance();
    final compCode = prefs.getString('comp_code') ?? '';
    if (!mounted) return;
    widget.onPicked?.call();
    setState(() => _expanded = null);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => UserDetailsPage(
          userData: user,
          compCode: compCode,
          custType: (user['cust_type'] ?? '').toString(),
          billMode: bill,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListView.builder(
      // Always scrollable so pull-to-refresh works on a short list.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, bottom + 16),
      itemCount: widget.users.length,
      itemBuilder: (context, index) {
        final user = widget.users[index] as Map;
        final matchesName = asText(user['cust_name']).toLowerCase().contains(widget.searchName.toLowerCase());
        final matchesArea = (widget.selectedArea == 'All' || asText(user['cust_address']).contains(widget.selectedArea ?? ''));
        if (!(matchesArea && matchesName)) return const SizedBox.shrink();
        final id = asText(user['cust_code'], fallback: '$index');
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
          child: CustomerCard(
            user: user,
            expanded: _expanded == id && widget.pickMode == null,
            showOrders: widget.company.hasOrders || !widget.company.hasBills,
            showBills: widget.company.hasBills,
            onTap: () {
              final pick = widget.pickMode;
              if (pick != null) {
                _start(user, bill: pick == PickMode.bill);
              } else {
                setState(() => _expanded = _expanded == id ? null : id);
              }
            },
            onNewOrder: () => _start(user, bill: false),
            onNewBill: () => _start(user, bill: true),
          ),
        );
      },
    );
  }
}

class CustomerCard extends StatelessWidget {
  const CustomerCard({super.key, required this.user, required this.expanded, required this.showOrders, required this.showBills, required this.onTap, required this.onNewOrder, required this.onNewBill});

  final Map user;
  final bool expanded;
  final bool showOrders;
  final bool showBills;
  final VoidCallback onTap;
  final VoidCallback onNewOrder;
  final VoidCallback onNewBill;

  @override
  Widget build(BuildContext context) {
    final name = asText(user['cust_name']).trim();
    final area = [user['cust_area'], user['cust_address']].map((v) => asText(v).trim()).firstWhere((v) => !isBlankValue(v), orElse: () => '');
    final phone = isBlankValue(user['cust_phone']) ? '' : asText(user['cust_phone']).trim();
    final meta = [if (area.isNotEmpty) area, if (phone.isNotEmpty) phone].join(' · ');
    final type = asText(user['cust_type']).trim().toUpperCase();
    final balance = asDouble(user['display_balance']);
    final reduce = context.reduceMotion;

    final row = Row(children: [
      MonogramTile(name.isEmpty ? '?' : name, size: 48),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(name, style: AppType.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (type == 'W') ...[const SizedBox(width: 6), const StatusBadge('Wholesale', tone: BadgeTone.amber, square: true)],
          ]),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(meta, style: AppType.num(AppType.meta.copyWith(fontWeight: FontWeight.w500)), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ]),
      ),
      const SizedBox(width: 8),
      if (balance > 0.004)
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AmountText(balance, size: 14, color: AppColors.amber700, showPaise: balance != balance.roundToDouble()),
          const SizedBox(height: 2),
          Text('due', style: AppType.meta.copyWith(fontSize: 11)),
        ])
      else if (balance < -0.004)
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AmountText(-balance, size: 14, color: AppColors.teal700, showPaise: balance != balance.roundToDouble()),
          const SizedBox(height: 2),
          Text('advance', style: AppType.meta.copyWith(fontSize: 11)),
        ])
      else
        Text('No dues', style: AppType.meta.copyWith(color: AppColors.teal700)),
    ]);

    final actions = Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(children: [
        if (showOrders)
          Expanded(child: AppButton(key: const Key('cust-new-order'), label: 'New order', icon: PhosphorIconsRegular.shoppingCartSimple, size: AppButtonSize.md, onPressed: onNewOrder)),
        if (showOrders && showBills) const SizedBox(width: 10),
        if (showBills)
          Expanded(child: AppButton(key: const Key('cust-new-bill'), label: 'New bill', icon: PhosphorIconsRegular.receipt, variant: AppButtonVariant.accent, size: AppButtonSize.md, onPressed: onNewBill)),
      ]),
    );

    return AnimatedContainer(
      duration: reduce ? Duration.zero : AppMotion.standard,
      curve: AppMotion.standardCurve,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: expanded ? AppColors.teal600 : AppColors.lineSoft, width: expanded ? 2 : 1),
        boxShadow: expanded ? AppShadows.selectedCard : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(expanded ? 13 : 14),
            child: AnimatedSize(
              duration: reduce ? Duration.zero : AppMotion.standard,
              curve: AppMotion.standardCurve,
              alignment: Alignment.topCenter,
              child: Column(mainAxisSize: MainAxisSize.min, children: [row, if (expanded) actions]),
            ),
          ),
        ),
      ),
    );
  }
}
