// History tab (§6.11): Orders | Bills, a date pill per tab, then the list
// page for that tab. Also holds the pieces both lists share (summary card,
// day header, row).
import 'package:ezbiz/helper/fin_year.dart';
import 'package:ezbiz/pages/bill_history_page.dart';
import 'package:ezbiz/pages/order_history.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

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

  // Remembered per tab for the session. null = all dates (what the lists
  // have always asked for by default: no from/to).
  DateRange? _ordersRange;
  DateRange? _billsRange;

  Future<void> _chooseDates(bool bills) async {
    final current = bills ? _billsRange : _ordersRange;
    final picked = await showDateRangeSheet(context, initial: current ?? presetRange(DatePreset.today, DateTime.now()));
    if (picked == null || !mounted) return;
    setState(() => bills ? _billsRange = picked : _ordersRange = picked);
  }

  void _clearDates(bool bills) => setState(() => bills ? _billsRange = null : _ordersRange = null);

  @override
  Widget build(BuildContext context) {
    final both = widget.showOrders && widget.showBills;
    final bills = both ? _index == 1 : !widget.showOrders;
    final range = bills ? _billsRange : _ordersRange;
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
          child: Text('History', style: AppType.h1),
        ),
        if (both)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 14, AppSpace.gutter, 0),
            child: SegmentedTabs(
              labels: const ['Orders', 'Bills'],
              keys: const [Key('history-orders'), Key('history-bills')],
              index: _index,
              onChanged: (i) => setState(() => _index = i),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
          child: Row(children: [
            Expanded(
              child: range == null
                  ? _AllDatesPill(key: const Key('history-date'), onTap: () => _chooseDates(bills))
                  : DateRangePill(key: const Key('history-date'), range: range, onTap: () => _chooseDates(bills)),
            ),
            if (range != null) ...[
              const SizedBox(width: 8),
              SquareIconButton(
                key: const Key('history-date-clear'),
                icon: PhosphorIconsRegular.x,
                tooltip: 'Show all dates',
                size: 48,
                onPressed: () => _clearDates(bills),
              ),
            ],
          ]),
        ),
        // The lists run under the floating nav bar; they pad their own end.
        Expanded(
          child: IndexedStack(index: bills ? 1 : 0, children: [
            widget.showOrders
                ? OrderHistoryPage(embedded: true, from: _ordersRange?.from, to: _ordersRange?.to)
                : const SizedBox.shrink(),
            widget.showBills
                ? BillHistoryPage(embedded: true, from: _billsRange?.from, to: _billsRange?.to)
                : const SizedBox.shrink(),
          ]),
        ),
      ]),
    );
  }
}

/// The §8 pill when no range is chosen (the lists show every date).
class _AllDatesPill extends StatelessWidget {
  const _AllDatesPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Dates: all dates. Change',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(color: AppColors.lineSoft),
          ),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(gradient: AppGradients.amberTile, borderRadius: BorderRadius.circular(11)),
              child: const Icon(PhosphorIconsRegular.calendarBlank, size: 18, color: AppColors.amber700),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('All dates', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.title.copyWith(fontSize: 14, height: 18 / 14, fontWeight: FontWeight.w800)),
                Text('Tap to choose a range', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.meta.copyWith(fontSize: 11, height: 14 / 11)),
              ]),
            ),
            const SizedBox(width: 6),
            AppChip(label: 'Change', onTap: onTap, height: 32),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- shared

/// "TODAY · FRI 4 DEC", "YESTERDAY · THU 3 DEC", "WED 2 DEC" (year added
/// when it is not this year). [ymd] is a yyyy-MM-dd string.
String historyDayLabel(String ymd, {DateTime? now}) {
  final d = DateTime.tryParse(ymd.trim());
  if (d == null) return ymd.trim().isEmpty ? 'NO DATE' : ymd.trim().toUpperCase();
  final day = DateTime(d.year, d.month, d.day);
  final today = istDate(now ?? DateTime.now());
  final text = DateFormat(day.year == today.year ? 'EEE d MMM' : 'EEE d MMM yyyy').format(day).toUpperCase();
  if (day == today) return 'TODAY · $text';
  if (day == DateTime(today.year, today.month, today.day - 1)) return 'YESTERDAY · $text';
  return text;
}

/// "4:08 PM" from "16:08:00"; empty when there is no usable time.
String historyTime(Object? hms) {
  final parts = (hms ?? '').toString().trim().split(':');
  if (parts.length < 2) return '';
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h > 23 || m > 59) return '';
  return DateFormat('h:mm a').format(DateTime(2000, 1, 1, h, m));
}

/// Teal summary card: count, the main total, one secondary total.
class HistorySummaryCard extends StatelessWidget {
  const HistorySummaryCard({
    super.key,
    required this.countLabel,
    required this.mainLabel,
    required this.mainAmount,
    required this.secondLabel,
    required this.secondAmount,
  });

  final String countLabel;
  final String mainLabel;
  final num mainAmount;
  final String secondLabel;
  final num secondAmount;

  @override
  Widget build(BuildContext context) {
    final soft = AppType.meta.copyWith(color: const Color(0xE6FFFFFF));
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(gradient: AppGradients.tealPanel, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(countLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft.copyWith(color: AppColors.surface, fontWeight: FontWeight.w700)),
              Text(mainLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft.copyWith(fontSize: 11)),
            ]),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: AmountText(mainAmount, size: 24, color: AppColors.surface, symbolColor: AppColors.amber400, paiseColor: const Color(0xB8FFFFFF)),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Container(height: 1, color: const Color(0x29FFFFFF)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(secondLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft)),
          const SizedBox(width: 8),
          AmountText(secondAmount, size: 13, color: AppColors.surface, symbolColor: const Color(0xE6FFFFFF), paiseColor: const Color(0xE6FFFFFF)),
        ]),
      ]),
    );
  }
}

/// One history row: white card, 1 px border, no shadow. [dayHeader] is drawn
/// above the first row of each day.
class HistoryListRow extends StatelessWidget {
  const HistoryListRow({
    super.key,
    required this.title,
    required this.meta,
    required this.amount,
    required this.badges,
    required this.onTap,
    this.cancelled = false,
    this.dayHeader,
  });

  final String title;
  final String meta;
  /// Rupees, or null when the server sent none (shown as "—").
  final double? amount;
  final List<Widget> badges;
  final VoidCallback onTap;
  final bool cancelled;
  final String? dayHeader;

  @override
  Widget build(BuildContext context) {
    const strike = TextStyle(decoration: TextDecoration.lineThrough, decorationColor: AppColors.ink400);
    final amountColor = cancelled ? AppColors.ink400 : AppColors.ink900;
    Widget amountWidget = amount == null
        ? Text('—', style: AppType.num(AppType.title.copyWith(fontWeight: FontWeight.w800, color: amountColor)))
        : AmountText(amount!, size: 15, color: amountColor);
    if (cancelled) amountWidget = DefaultTextStyle.merge(style: strike, child: amountWidget);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (dayHeader != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter + 2, 16, AppSpace.gutter, 8),
          child: Text(dayHeader!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.meta.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.3)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, 8),
        child: AppCard(
          onTap: onTap,
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.num(AppType.title.copyWith(fontSize: 14, height: 18 / 14, color: cancelled ? AppColors.ink400 : AppColors.ink900))
                      .merge(cancelled ? strike : null),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
                ],
              ]),
            ),
            const SizedBox(width: 12),
            Flexible(
              flex: 2,
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                amountWidget,
                if (badges.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(alignment: WrapAlignment.end, spacing: 4, runSpacing: 4, children: badges),
                ],
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Loading spinner / end-of-list text under the last row.
class HistoryListFooter extends StatelessWidget {
  const HistoryListFooter({super.key, this.loading = false, this.text});

  final bool loading;
  final String? text;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.teal700))),
      );
    }
    if (text == null) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(child: Text(text!, style: AppType.meta)),
    );
  }
}

/// Empty / error state that still pulls to refresh.
class HistoryEmpty extends StatelessWidget {
  const HistoryEmpty({super.key, required this.title, required this.body, this.error = false, this.bottomPadding = 0});

  final String title;
  final String body;
  final bool error;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: (box.maxHeight - bottomPadding).clamp(0, double.infinity)),
          child: Center(
            child: EmptyState(
              title: title,
              body: body,
              image: error ? AppArt.offline : AppArt.noResults,
              anim: error ? AppArt.offlineAnim : null,
              icon: error ? PhosphorIconsRegular.cloudSlash : PhosphorIconsRegular.receipt,
              imageSize: 120,
            ),
          ),
        ),
      ),
    );
  }
}
