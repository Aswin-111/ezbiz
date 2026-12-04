// §6.4 Home dashboard. The Today card and the week chart come from
// GET /insights (the 7 IST days ending today). An older server without that
// route (or a failed call) falls back to summing the rep's orders
// (GET /order-reports) and bills (GET /bill-reports) on the device, and the
// week chart is hidden. Recent activity always comes from those two lists.
import 'dart:convert';

import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/pages/app_shell.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/pages/order_detail.dart';
import 'package:ezbiz/pages/settings_page.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/services/insights_api.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One order or bill in the dashboard's window (display only).
class ActivityEntry {
  const ActivityEntry({required this.isBill, required this.number, required this.customer, required this.date, required this.amount, required this.status, this.collected = 0, this.sortKey = '', this.raw = const {}});

  final bool isBill;
  final String number;
  final String customer;
  /// yyyy-MM-dd, as stored.
  final String date;
  final double amount;
  final String status;
  final double collected;
  final String sortKey;
  final Map<String, dynamic> raw;

  static String _orderStatus(String f) => switch (f.toUpperCase()) {
        'N' => 'Pending',
        'Y' => 'Billed',
        'C' => 'Cancelled',
        _ => f,
      };

  static String _payMode(String m) => switch (m.toUpperCase()) {
        'CASH' => 'Cash',
        'UPI' => 'UPI',
        'CREDIT' => 'Credit',
        _ => m,
      };

  factory ActivityEntry.order(Map<String, dynamic> o) => ActivityEntry(
        isBill: false,
        number: asText(o['ord_no']),
        customer: asText(o['cust_name']).trim(),
        date: asText(o['ord_date']),
        amount: asDouble(o['trx_netamount'] ?? o['trx_total']),
        status: _orderStatus(asText(o['status_flag'])),
        sortKey: '${asText(o['createdAt'])}|${asText(o['ord_date'])}|${asText(o['ord_time'])}',
        raw: o,
      );

  factory ActivityEntry.bill(Map<String, dynamic> b) {
    final customer = b['customer'] is Map ? b['customer'] as Map : const {};
    final cancelled = asText(b['status']).toUpperCase() == 'C';
    final amount = b['trx_total'] != null ? asDouble(b['trx_total']) : asDouble(b['total_paise']) / 100;
    final received = b['amount_received'] != null ? asDouble(b['amount_received']) : asDouble(b['received_paise']) / 100;
    return ActivityEntry(
      isBill: true,
      number: asText(b['bill_no']),
      customer: asText(customer['name']).trim(),
      date: asText(b['bill_date']),
      amount: amount,
      collected: received,
      status: cancelled ? 'Cancelled' : _payMode(asText(b['pay_mode'])),
      sortKey: '${asText(b['createdAt'])}|${asText(b['bill_date'])}|${asText(b['bill_time'])}',
      raw: b,
    );
  }

  bool get cancelled => status == 'Cancelled';
}

/// Totals for the dashboard, computed from [entries] (cancelled ones excluded).
class DashboardSummary {
  DashboardSummary(this.entries, this.today);

  final List<ActivityEntry> entries;
  final DateTime today;

  static final _d = DateFormat('yyyy-MM-dd');

  Iterable<ActivityEntry> _on(DateTime day) => entries.where((e) => !e.cancelled && e.date == _d.format(day));

  double salesOn(DateTime day) => _on(day).fold(0.0, (a, e) => a + e.amount);
  int ordersOn(DateTime day) => _on(day).where((e) => !e.isBill).length;
  int billsOn(DateTime day) => _on(day).where((e) => e.isBill).length;
  double collectedOn(DateTime day) => _on(day).fold(0.0, (a, e) => a + e.collected);

  List<DateTime> get week => [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
  List<double> get weekSales => [for (final d in week) salesOn(d)];
  double get weekTotal => weekSales.fold(0.0, (a, b) => a + b);
  double get previousWeekTotal => [for (var i = 13; i >= 7; i--) salesOn(DateTime(today.year, today.month, today.day - i))].fold(0.0, (a, b) => a + b);

  List<ActivityEntry> get recent {
    final list = [...entries]..sort((a, b) => b.sortKey.compareTo(a.sortKey));
    return list.take(5).toList();
  }
}

class HomeDashboard extends StatefulWidget {
  const HomeDashboard({super.key, this.api, this.now});

  final ApiClient? api;
  /// Fixed clock for tests.
  final DateTime Function()? now;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  late final ApiClient _api = widget.api ?? ApiClient.shared;
  CompanyInfo _company = CompanyInfo.ordersOnly;
  String _repName = '';
  DashboardSummary? _summary;
  /// Server numbers for the last 7 days; null on an older server or error.
  Insights? _insights;
  String? _error;
  bool _loading = true;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<Map<String, dynamic>>> _rows(String path, String from, String to) async {
    final res = await _api.get(path, query: {'page': '1', 'limit': '1000', 'from': from, 'to': to});
    if (res.statusCode != 200) throw StateError(ApiClient.messageOf(res) ?? 'Error ${res.statusCode}');
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    final data = body is Map && body['data'] is List ? body['data'] as List : const [];
    return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final company = await CompanyInfo.load();
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('user_name') ?? '';
    final today = DateTime(_now.year, _now.month, _now.day);
    final f = DateFormat('yyyy-MM-dd');
    // Two weeks: this week's columns and the trend against the week before.
    final from = f.format(today.subtract(const Duration(days: 13)));
    final to = f.format(today);
    // Never throws; null means "use the on-device numbers".
    final insightsFuture = fetchInsights(_api, range: presetRange(DatePreset.last7, _now));
    try {
      final showOrders = company.hasOrders || !company.hasBills;
      final results = await Future.wait([
        showOrders ? _rows('/order-reports', from, to) : Future.value(<Map<String, dynamic>>[]),
        company.hasBills ? _rows('/bill-reports', from, to) : Future.value(<Map<String, dynamic>>[]),
      ]);
      final insights = await insightsFuture;
      if (!mounted) return;
      setState(() {
        _company = company;
        _repName = name;
        _insights = insights;
        _summary = DashboardSummary([
          ...results[0].map(ActivityEntry.order),
          ...results[1].map(ActivityEntry.bill),
        ], today);
        _loading = false;
      });
    } catch (e) {
      final insights = await insightsFuture;
      if (!mounted) return;
      setState(() {
        _company = company;
        _repName = name;
        _insights = insights;
        _loading = false;
        _error = e is ApiException ? kCantReachServer : (insights != null ? 'Could not load recent activity.' : 'Could not load today\'s sales.');
      });
    }
  }

  String get _greeting {
    final h = _now.hour;
    if (h < 12) return 'Good morning,';
    if (h < 17) return 'Good afternoon,';
    return 'Good evening,';
  }

  void _pick(PickMode mode) => ShellScope.maybeOf(context)?.select(ShellTab.customers, pick: mode);

  Future<void> _openEntry(ActivityEntry e) async {
    if (!e.isBill) {
      final n = int.tryParse(e.number);
      if (n == null) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailPage(ordNo: n)));
      return;
    }
    try {
      final res = await _api.get('/bills/${asText(e.raw['_id'])}');
      if (!mounted || res.statusCode == 401) return;
      if (res.statusCode != 200) {
        showAppSnackbar(context, ApiClient.messageOf(res) ?? 'Could not open the bill.', icon: PhosphorIconsRegular.warningCircle);
        return;
      }
      final body = jsonDecode(res.body);
      final bill = body is Map && body['bill'] is Map ? Map<String, dynamic>.from(body['bill'] as Map) : <String, dynamic>{};
      final items = body is Map && body['items'] is List ? body['items'] as List : const [];
      await Navigator.push(context, MaterialPageRoute(builder: (_) => BillViewPage(bill: bill, items: items)));
    } on ApiException {
      if (mounted) showAppSnackbar(context, kCantReachServer, icon: PhosphorIconsRegular.warningCircle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('home-dashboard'),
          padding: EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, bottom + 8),
          children: [
            _topBar(),
            const SizedBox(height: 18),
            if (_loading && _summary == null && _insights == null)
              const SkeletonList(count: 3, rowHeight: 120, padding: EdgeInsets.zero)
            else ...[
              if (_error != null) ...[_errorCard(), const SizedBox(height: 14)],
              _today(),
              const SizedBox(height: 14),
              _tiles(),
              const SizedBox(height: 14),
              // No week chart without server numbers (older server).
              if (_insights != null) ...[_week(), const SizedBox(height: 18)] else const SizedBox(height: 4),
              if (_summary != null) ..._recent(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    return Row(children: [
      const BrandLogo(size: 48),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_greeting, style: AppType.body.copyWith(fontSize: 13, color: AppColors.ink500)),
          Text(_repName.isEmpty ? 'Welcome' : _repName, key: const Key('home-rep-name'), style: AppType.h2.copyWith(fontSize: 18), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
      SquareIconButton(
        key: const Key('home-settings'),
        icon: PhosphorIconsRegular.gear,
        tooltip: 'Settings',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())),
      ),
    ]);
  }

  Widget _errorCard() => InfoBanner(text: _error!, anim: AppArt.offlineAnim, icon: PhosphorIconsRegular.cloudSlash, warning: true, actionLabel: 'Try again', onAction: _load);

  Widget _today() {
    final ins = _insights;
    if (ins != null && ins.daily.isNotEmpty) return _todayFromInsights(ins);
    final s = _summary;
    final today = DateTime(_now.year, _now.month, _now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final sales = s?.salesOn(today) ?? 0;
    final stats = <TodayStat>[
      if (_company.hasOrders || !_company.hasBills) TodayStat(label: 'Orders', value: '${s?.ordersOn(today) ?? 0}'),
      if (_company.hasBills) ...[
        TodayStat(label: 'Bills', value: '${s?.billsOn(today) ?? 0}'),
        TodayStat(label: 'Collected', value: compactRupees(s?.collectedOn(today) ?? 0), dot: true),
      ],
    ];
    return TodayCard(
      key: const Key('today-card'),
      amount: sales,
      dateLabel: DateFormat('EEE, d MMM').format(today),
      trendPercent: s == null ? null : percentChange(sales, s.salesOn(yesterday)),
      stats: stats,
    );
  }

  /// Today = the last daily entry, yesterday the one before it (trend).
  Widget _todayFromInsights(Insights ins) {
    final day = ins.daily.last;
    final yesterday = ins.daily.length > 1 ? ins.daily[ins.daily.length - 2] : null;
    final date = day.day ?? presetRange(DatePreset.today, _now).to;
    final stats = <TodayStat>[
      if (_company.hasOrders || !_company.hasBills) TodayStat(label: 'Orders', value: '${day.ordersCount}'),
      if (_company.hasBills) ...[
        TodayStat(label: 'Bills', value: '${day.billsCount}'),
        TodayStat(label: 'Collected', value: compactRupees(day.collectedPaise / 100), dot: true),
      ],
    ];
    return TodayCard(
      key: const Key('today-card'),
      amount: day.salesPaise / 100,
      dateLabel: DateFormat('EEE, d MMM').format(date),
      trendPercent: yesterday == null ? null : percentChange(day.salesPaise, yesterday.salesPaise),
      stats: stats,
    );
  }

  Widget _tiles() {
    final tiles = <Widget>[
      if (_company.hasOrders || !_company.hasBills)
        QuickTile(key: const Key('tile-new-order'), title: 'New order', hint: 'Pick a customer', icon: PhosphorIconsRegular.shoppingCartSimple, onTap: () => _pick(PickMode.order)),
      if (_company.hasBills)
        QuickTile(key: const Key('tile-new-bill'), title: 'New bill', hint: 'Bill and print', icon: PhosphorIconsRegular.receipt, tone: QuickTileTone.amber, onTap: () => _pick(PickMode.bill)),
    ];
    return Row(children: [
      for (var i = 0; i < tiles.length; i++) ...[
        if (i > 0) const SizedBox(width: 12),
        Expanded(child: tiles[i]),
      ],
    ]);
  }

  Widget _week() {
    final ins = _insights!;
    final days = ins.daily.length > 7 ? ins.daily.sublist(ins.daily.length - 7) : ins.daily;
    final weekSales = [for (final d in days) d.salesPaise / 100];
    final weekLabels = [for (final d in days) d.day == null ? '' : DateFormat('EEE').format(d.day!)];
    final weekTotal = ins.totals.salesPaise / 100;
    final trend = percentChange(ins.totals.salesPaise, ins.previousTotals.salesPaise);
    return AppCard(
      key: const Key('week-card'),
      radius: 22,
      borderColor: AppColors.weekCardBorder,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader('This week', action: 'Insights', onAction: () => ShellScope.maybeOf(context)?.select(ShellTab.insights)),
        const SizedBox(height: 2),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          AmountText(weekTotal, size: 20, showPaise: false),
          if (trend != null) ...[
            const SizedBox(width: 8),
            Text('${trend >= 0 ? '+' : '−'}${trend.abs().toStringAsFixed(1)}%', style: AppType.num(AppType.meta.copyWith(fontWeight: FontWeight.w700, color: trend >= 0 ? AppColors.teal800 : AppColors.dangerText))),
          ],
        ]),
        const SizedBox(height: 10),
        // No chart without data (§7): a line of text instead.
        if (weekSales.any((v) => v > 0))
          WeekColumns(values: weekSales, labels: weekLabels, highlight: weekSales.length - 1)
        else
          Padding(
            key: const Key('week-empty'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No sales yet this week. Orders and bills will show here day by day.', style: AppType.meta.copyWith(fontWeight: FontWeight.w500)),
          ),
      ]),
    );
  }

  List<Widget> _recent() {
    final recent = _summary!.recent;
    return [
      SectionHeader('Recent activity', action: recent.isEmpty ? null : 'See all', onAction: () => ShellScope.maybeOf(context)?.select(ShellTab.history)),
      const SizedBox(height: 10),
      if (recent.isEmpty)
        AppCard(
          child: Row(children: [
            const Icon(PhosphorIconsRegular.receipt, color: AppColors.ink400),
            const SizedBox(width: 12),
            Expanded(child: Text('No orders or bills in the last 7 days.', style: AppType.body.copyWith(color: AppColors.ink500))),
          ]),
        ),
      for (final e in recent) ...[
        _ActivityRow(entry: e, onTap: () => _openEntry(e)),
        const SizedBox(height: 8),
      ],
    ];
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.entry, required this.onTap});
  final ActivityEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    String day;
    try {
      day = DateFormat('d MMM').format(DateTime.parse(e.date));
    } catch (_) {
      day = e.date;
    }
    return AppCard(
      padding: const EdgeInsets.all(12),
      radius: 18,
      onTap: onTap,
      child: Row(children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: e.isBill ? AppColors.amber50 : AppColors.teal50, borderRadius: BorderRadius.circular(AppRadius.tile)),
          child: Icon(e.isBill ? PhosphorIconsRegular.receipt : PhosphorIconsRegular.shoppingCartSimple, size: 20, color: e.isBill ? AppColors.amber700 : AppColors.teal700),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              e.isBill ? 'Bill ${e.number}' : 'Order #${e.number}',
              style: AppType.num(AppType.title.copyWith(fontSize: 14, decoration: e.cancelled ? TextDecoration.lineThrough : null)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text([if (e.customer.isNotEmpty) e.customer, day].join(' · '), style: AppType.meta.copyWith(fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AmountText(e.amount, size: 14),
          const SizedBox(height: 4),
          StatusBadge.forStatus(e.status),
        ]),
      ]),
    );
  }
}
