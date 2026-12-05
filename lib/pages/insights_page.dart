// §6.13 Insights (4th tab): h1 + date pill, KPI tiles, sales trend, monthly
// columns and top items, all from GET /insights. An older server (404) or a
// failed call shows a calm "needs a server update" state with Try again.
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/services/insights_api.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// The 30 IST days ending today (the "Last 30 days" preset).
DateRange last30Days(DateTime now) => presetRange(DatePreset.last30, now);

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key, this.api, this.now});

  final ApiClient? api;
  /// Fixed clock for tests.
  final DateTime Function()? now;

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  late final ApiClient _api = widget.api ?? ApiClient.shared;
  // Remembered for the session (the tab is kept alive by the shell).
  late DateRange _range = last30Days(_now);
  CompanyInfo _company = CompanyInfo.ordersOnly;
  Insights? _data;
  bool _loading = true;
  bool _failed = false;
  int _request = 0;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    final company = await CompanyInfo.load();
    final data = await fetchInsights(_api, range: _range);
    if (!mounted || id != _request) return;
    setState(() {
      _company = company;
      _data = data;
      _failed = data == null;
      _loading = false;
    });
  }

  Future<void> _pickRange() async {
    final r = await showDateRangeSheet(context, initial: _range, now: _now);
    if (r == null || r == _range || !mounted) return;
    setState(() => _range = r);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final data = _data;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('insights-page'),
          padding: EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, bottom + 8),
          children: [
            _header(),
            const SizedBox(height: 16),
            if (_failed)
              EmptyState(
                key: const Key('insights-update'),
                icon: PhosphorIconsRegular.cloudArrowUp,
                title: 'Insights need a server update',
                body: 'Charts will show here once your server is updated. Ask your admin, then try again.',
                actionLabel: 'Try again',
                onAction: _load,
              )
            else if (data == null)
              const SkeletonList(count: 3, rowHeight: 150, padding: EdgeInsets.zero)
            else if (data.isEmpty)
              EmptyState(
                key: const Key('insights-empty'),
                image: AppArt.insightsEmpty,
                icon: PhosphorIconsRegular.chartBar,
                title: 'No sales in these dates yet',
                body: 'Orders and bills you make will show here as charts.',
                actionLabel: 'Change dates',
                onAction: _pickRange,
              )
            else
              // While a new range loads, the old charts stay, dimmed.
              AnimatedOpacity(
                opacity: _loading ? 0.55 : 1,
                duration: AppMotion.standard,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _content(data)),
              ),
          ],
        ),
      ),
    );
  }

  /// h1 and the compact pill on one line; the pill drops below the title when
  /// the line can't give it [_pillMin] (small screens, large text).
  // The pill sits beside the title only when its full range text fits; else under it.
  static const _pillMin = 290.0, _pillMax = 320.0;

  Widget _header() => LayoutBuilder(builder: (context, c) {
        final title = Text('Insights', style: AppType.h1, maxLines: 1);
        final titleWidth = (TextPainter(
          text: TextSpan(text: 'Insights', style: AppType.h1),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout())
            .width;
        final room = c.maxWidth - titleWidth - 12;
        final pill = DateRangePill(key: const Key('insights-range'), range: _range, onTap: _pickRange, compact: true);
        if (room >= _pillMin) {
          return Row(children: [
            title,
            const Spacer(),
            SizedBox(width: room.clamp(_pillMin, _pillMax), child: pill),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title,
          const SizedBox(height: 10),
          pill,
        ]);
      });

  static double _r(int paise) => paise / 100;

  static ({String text, bool up})? _pct(num current, num previous) {
    final p = percentChange(current, previous);
    if (p == null) return null;
    return (text: '${p.abs().toStringAsFixed(1)}%', up: p >= 0);
  }

  static ({String text, bool up})? _delta(int current, int previous) {
    final d = current - previous;
    return (text: d == 0 ? '0' : '${d > 0 ? '+' : '−'}${d.abs()}', up: d >= 0);
  }

  List<Widget> _content(Insights d) {
    final t = d.totals, p = d.previousTotals;
    final showOrders = _company.hasOrders || !_company.hasBills;
    final sales = _pct(t.salesPaise, p.salesPaise);
    final kpis = <Widget>[
      KpiTile(key: const Key('kpi-sales'), label: 'Sales', value: compactRupees(_r(t.salesPaise)), change: sales?.text, up: sales?.up, highlight: true),
      if (showOrders)
        Builder(builder: (_) {
          final c = _delta(t.ordersCount, p.ordersCount);
          return KpiTile(key: const Key('kpi-orders'), label: 'Orders', value: '${t.ordersCount}', change: c?.text, up: c?.up);
        })
      else
        Builder(builder: (_) {
          final c = _delta(t.billsCount, p.billsCount);
          return KpiTile(key: const Key('kpi-bills'), label: 'Bills', value: '${t.billsCount}', change: c?.text, up: c?.up);
        }),
      if (_company.hasBills)
        Builder(builder: (_) {
          final c = _pct(t.avgBillPaise, p.avgBillPaise);
          return KpiTile(key: const Key('kpi-avg-bill'), label: 'Avg bill', value: formatRupees(_r(t.avgBillPaise), decimals: false), change: c?.text, up: c?.up);
        }),
    ];

    final dayFmt = DateFormat('d MMM');
    final current = [for (final e in d.daily) _r(e.salesPaise)];
    final dates = [for (var i = 0; i < d.daily.length; i++) d.daily[i].day ?? _range.from.add(Duration(days: i))];
    final previous = [for (final e in d.previousDaily) _r(e.salesPaise)];

    final months = d.months.length > 6 ? d.months.sublist(d.months.length - 6) : d.months;
    final monthValues = [for (final m in months) _r(m.salesPaise)];
    final monthLabels = [for (final m in months) m.start == null ? m.month : DateFormat('MMM').format(m.start!)];
    final mtd = months.lastIndexWhere((m) => m.mtd);
    final starts = months.map((m) => m.start).whereType<DateTime>().toList();
    final monthSpan = starts.isEmpty
        ? ''
        : starts.first.year == starts.last.year
            ? '${DateFormat('MMM').format(starts.first)} – ${DateFormat('MMM yyyy').format(starts.last)}'
            : '${DateFormat('MMM yyyy').format(starts.first)} – ${DateFormat('MMM yyyy').format(starts.last)}';

    final items = [for (final i in d.topItems) TopItemBar(i.label, _r(i.valuePaise))];

    return [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < kpis.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: kpis[i]),
          ],
        ]),
      ),
      if (chartHasData(current)) ...[
        const SizedBox(height: 14),
        _card(
          key: const Key('insights-trend'),
          child: SalesTrendChart(
            current: current,
            previous: previous,
            dates: dates,
            header: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Sales trend', style: _title),
              const SizedBox(height: 2),
              Text('Daily, ${dayFmt.format(_range.from)} – ${dayFmt.format(_range.to)}', style: _sub),
            ]),
          ),
        ),
      ],
      if (chartHasData(monthValues)) ...[
        const SizedBox(height: 14),
        _card(
          key: const Key('insights-monthly'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _cardHeader('Monthly sales', monthSpan),
            const SizedBox(height: 14),
            MonthlyColumnsChart(values: monthValues, labels: monthLabels, mtdIndex: mtd < 0 ? null : mtd),
          ]),
        ),
      ],
      if (items.any((e) => e.value > 0)) ...[
        const SizedBox(height: 14),
        _card(
          key: const Key('insights-top-items'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _cardHeader('Top items', 'By sales'),
            const SizedBox(height: 14),
            TopItemsBars(items: items),
          ]),
        ),
      ],
    ];
  }

  static final _title = AppType.title.copyWith(fontWeight: FontWeight.w800);
  static final _sub = AppType.meta.copyWith(fontWeight: FontWeight.w500);

  Widget _cardHeader(String title, String sub) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(child: Text(title, style: _title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (sub.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(child: Text(sub, style: AppType.meta, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right)),
        ],
      ]);

  Widget _card({Key? key, required Widget child}) => Container(
        key: key,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.lineSoft),
          boxShadow: const [BoxShadow(color: Color(0x0A16201D), offset: Offset(0, 2), blurRadius: 8)],
        ),
        child: child,
      );
}
