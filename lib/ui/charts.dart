// §7 charts: SalesTrendChart (line), MonthlyColumnsChart (columns),
// TopItemsBars (custom) and KpiTile. Values are rupees (display only). Every
// chart draws in over 650 ms (easeOutQuart), animates between values when its
// data changes, sits in a RepaintBoundary, skips animation under reduce
// motion, and draws nothing when all its values are zero.
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'format.dart';

/// True when at least one value is non-zero (a chart is worth drawing).
bool chartHasData(Iterable<num> values) => values.any((v) => v != 0);

final _axis = AppType.num(AppType.meta.copyWith(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.ink400));
const _grid = [3, 4];

FlLine _gridLine(double _) => const FlLine(color: AppColors.lineSoft, strokeWidth: 1, dashArray: _grid);

/// A round step (1, 2, 2.5, 5 × 10ⁿ) near [raw].
double _niceStep(double raw) {
  if (raw <= 0 || !raw.isFinite) return 1;
  final exp = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / exp;
  final n = f <= 1 ? 1.0 : (f <= 2 ? 2.0 : (f <= 2.5 ? 2.5 : (f <= 5 ? 5.0 : 10.0)));
  return n * exp;
}

/// Draw-in progress 0 → 1 (once, on first build); 1 at once under reduce
/// motion. [builder] also gets the duration the chart should use for its own
/// implicit animation (zero while drawing in, so the two don't fight).
class _DrawIn extends StatelessWidget {
  const _DrawIn({required this.builder});
  final Widget Function(BuildContext context, double t, Duration chartDuration) builder;

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: reduce ? Duration.zero : AppMotion.chartDraw,
      curve: AppMotion.chartCurve,
      builder: (context, t, _) => builder(context, t, reduce || t < 1 ? Duration.zero : AppMotion.chartDraw),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label, style: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700)),
      ]);
}

/// §7 Sales trend: daily [current] values (teal700 2.6 px + fill) over
/// [dates], [previous] period by index (amber, dashed 4/4, 85 %). [header]
/// sits left of the legend chips (they wrap below it on narrow screens).
class SalesTrendChart extends StatelessWidget {
  const SalesTrendChart({
    super.key,
    required this.current,
    required this.dates,
    this.previous = const [],
    this.header,
    this.height = 170,
    this.empty,
    this.currentLabel = 'This',
    this.previousLabel = 'Previous',
  });

  final List<double> current;
  final List<DateTime> dates;
  final List<double> previous;
  final Widget? header;
  final double height;
  final Widget? empty;
  final String currentLabel;
  final String previousLabel;

  @override
  Widget build(BuildContext context) {
    if (current.isEmpty || !chartHasData(current)) return empty ?? const SizedBox.shrink();
    final n = current.length;
    final prev = previous.length > n ? previous.sublist(0, n) : previous;
    final hasPrev = chartHasData(prev);
    final maxV = [...current, if (hasPrev) ...prev].fold<double>(0, math.max);
    final step = _niceStep(maxV / 3);
    final maxY = step * (maxV / step).ceil();
    final currentIndex = hasPrev ? 1 : 0;
    final dayFmt = DateFormat('d MMM');
    final tipFmt = DateFormat('EEE, d MMM');
    String dateAt(int i) => i >= 0 && i < dates.length ? dayFmt.format(dates[i]) : '';

    final peak = current.indexOf(current.reduce(math.max));
    final total = current.fold<double>(0, (a, b) => a + b);
    final semantics = [
      'Sales trend over $n days: total ${formatRupees(total, decimals: false)}',
      'highest ${formatRupees(current[peak], decimals: false)}${dateAt(peak).isEmpty ? '' : ' on ${dateAt(peak)}'}',
      if (hasPrev) 'previous period ${formatRupees(prev.fold<double>(0, (a, b) => a + b), decimals: false)}',
    ].join(', ');

    final legend = Wrap(spacing: 10, children: [
      _LegendChip(color: AppColors.teal700, label: currentLabel),
      if (hasPrev) _LegendChip(color: AppColors.amber500, label: previousLabel),
    ]);

    final chart = Semantics(
      label: semantics,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            height: height,
            child: _DrawIn(builder: (context, t, duration) {
              final bars = <LineChartBarData>[
                if (hasPrev)
                  LineChartBarData(
                    spots: [for (var i = 0; i < prev.length; i++) FlSpot(i.toDouble(), prev[i] * t)],
                    isCurved: true,
                    curveSmoothness: 0.35,
                    preventCurveOverShooting: true,
                    color: AppColors.amber500.withValues(alpha: 0.85),
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dashArray: const [4, 4],
                    dotData: const FlDotData(show: false),
                  ),
                LineChartBarData(
                  spots: [for (var i = 0; i < n; i++) FlSpot(i.toDouble(), current[i] * t)],
                  isCurved: true,
                  curveSmoothness: 0.35,
                  preventCurveOverShooting: true,
                  color: AppColors.teal700,
                  barWidth: 2.6,
                  isStrokeCapRound: true,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [AppColors.teal500.withValues(alpha: 0.25), AppColors.teal500.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ];
              return LineChart(
                duration: duration,
                curve: AppMotion.chartCurve,
                LineChartData(
                  minX: 0,
                  maxX: math.max(n - 1, 1).toDouble(),
                  minY: 0,
                  maxY: maxY,
                  lineBarsData: bars,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(drawVerticalLine: false, horizontalInterval: step, getDrawingHorizontalLine: _gridLine),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        interval: step,
                        getTitlesWidget: (v, meta) => SideTitleWidget(
                          meta: meta,
                          space: 4,
                          child: Text(compactRupees(v, symbol: false), style: _axis, maxLines: 1),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        interval: n <= 4 ? 1 : (n - 1) / 3,
                        getTitlesWidget: (v, meta) {
                          final i = v.round();
                          return SideTitleWidget(
                            meta: meta,
                            space: 6,
                            fitInside: SideTitleFitInsideData.fromTitleMeta(meta, distanceFromEdge: 0),
                            child: Text(dateAt(i), style: _axis, maxLines: 1),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    getTouchedSpotIndicator: (bar, indexes) => [
                      for (final _ in indexes)
                        bar.dashArray != null
                            ? null
                            : TouchedSpotIndicatorData(
                                const FlLine(color: AppColors.teal700, strokeWidth: 1, dashArray: [2, 3]),
                                FlDotData(
                                  getDotPainter: (spot, pct, bar, i) => FlDotCirclePainter(radius: 5.5, color: AppColors.surface, strokeWidth: 3, strokeColor: AppColors.teal700),
                                ),
                              ),
                    ],
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => AppColors.ink900,
                      tooltipBorderRadius: BorderRadius.circular(10),
                      tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      tooltipMargin: 12,
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItems: (spots) => [
                        for (final s in spots)
                          s.barIndex != currentIndex
                              ? null
                              : LineTooltipItem(
                                  '${s.spotIndex < dates.length ? tipFmt.format(dates[s.spotIndex]) : ''}\n',
                                  AppType.meta.copyWith(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.surface.withValues(alpha: 0.7)),
                                  textAlign: TextAlign.left,
                                  children: [
                                    TextSpan(
                                      text: formatRupees(current[s.spotIndex.clamp(0, n - 1)], decimals: false),
                                      style: AppType.num(AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.surface)),
                                    ),
                                  ],
                                ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.start,
        spacing: 12,
        runSpacing: 6,
        children: [if (header != null) header!, Padding(padding: const EdgeInsets.only(top: 3), child: legend)],
      ),
      const SizedBox(height: 12),
      chart,
    ]);
  }
}

/// §7 Monthly sales: up to the last 6 months. Normal months teal200, the
/// month before [mtdIndex] a teal gradient, the best complete month an amber
/// gradient with a value bubble, the month-to-date one teal100 with "MTD".
class MonthlyColumnsChart extends StatelessWidget {
  const MonthlyColumnsChart({super.key, required this.values, required this.labels, this.mtdIndex, this.height = 180, this.empty});

  final List<double> values;
  final List<String> labels;
  /// Index (in [values]) of the month-to-date month, usually the last.
  final int? mtdIndex;
  final double height;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    if (!chartHasData(values)) return empty ?? const SizedBox.shrink();
    // Only the last 6.
    final skip = math.max(0, values.length - 6);
    final v = values.sublist(skip);
    final l = [for (var i = 0; i < v.length; i++) skip + i < labels.length ? labels[skip + i] : ''];
    final mtd = mtdIndex == null ? null : mtdIndex! - skip;
    final n = v.length;
    int? best;
    for (var i = 0; i < n; i++) {
      if (i == mtd || v[i] <= 0) continue;
      if (best == null || v[i] > v[best]) best = i;
    }
    final prevMonth = mtd != null && mtd > 0 ? mtd - 1 : null;
    final maxV = v.fold<double>(0, math.max);
    final maxY = maxV * 1.32;

    final semantics = [
      'Monthly sales: ${[for (var i = 0; i < n; i++) '${l[i]}${i == mtd ? ' so far' : ''} ${compactRupees(v[i])}'].join(', ')}',
      if (best != null) 'best month ${l[best]}',
    ].join('. ');

    return Semantics(
      label: semantics,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            height: height,
            child: LayoutBuilder(builder: (context, c) {
              final width = math.min(34.0, c.maxWidth / math.max(n, 1) * 0.62);
              final radius = math.min(10.0, width / 2);
              return _DrawIn(builder: (context, t, duration) {
                BarChartRodData rod(int i) {
                  final y = v[i] * t;
                  final top = BorderRadius.vertical(top: Radius.circular(radius));
                  if (i == best) {
                    return BarChartRodData(
                      toY: y,
                      width: width,
                      borderRadius: top,
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [AppColors.amber400, AppColors.amber600]),
                    );
                  }
                  if (i == mtd) {
                    return BarChartRodData(
                      toY: y,
                      width: width,
                      borderRadius: top,
                      color: AppColors.teal100,
                      borderSide: const BorderSide(color: AppColors.teal200),
                      label: BarChartRodLabel(
                        show: true,
                        text: v[i] > 0 ? '${compactRupees(v[i])}\nMTD' : 'MTD',
                        style: AppType.num(AppType.meta.copyWith(fontSize: 9, height: 1.15, fontWeight: FontWeight.w700, color: AppColors.teal700)),
                        offset: const Offset(0, 4),
                      ),
                    );
                  }
                  if (i == prevMonth) {
                    return BarChartRodData(
                      toY: y,
                      width: width,
                      borderRadius: top,
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [AppColors.teal500, AppColors.teal700]),
                    );
                  }
                  return BarChartRodData(toY: y, width: width, borderRadius: top, color: AppColors.teal200);
                }

                return BarChart(
                  duration: duration,
                  curve: AppMotion.chartCurve,
                  BarChartData(
                    minY: 0,
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(drawVerticalLine: false, horizontalInterval: maxY / 3, getDrawingHorizontalLine: _gridLine),
                    barGroups: [
                      for (var i = 0; i < n; i++) BarChartGroupData(x: i, barRods: [rod(i)], showingTooltipIndicators: i == best ? const [0] : const []),
                    ],
                    barTouchData: BarTouchData(
                      enabled: false,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.ink900,
                        tooltipBorderRadius: BorderRadius.circular(10),
                        tooltipPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        tooltipMargin: 6,
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, gi, r, ri) => gi != best
                            ? null
                            : BarTooltipItem(compactRupees(v[gi]), AppType.num(AppType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.surface))),
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: const AxisTitles(),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 22,
                          getTitlesWidget: (x, meta) {
                            final i = x.round();
                            if (i < 0 || i >= n) return const SizedBox.shrink();
                            return SideTitleWidget(
                              meta: meta,
                              space: 6,
                              child: Text(
                                l[i],
                                maxLines: 1,
                                style: AppType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w700, color: i == best ? AppColors.amber700 : AppColors.ink400),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              });
            }),
          ),
        ),
      ),
    );
  }
}

/// One row of [TopItemsBars].
class TopItemBar {
  const TopItemBar(this.name, this.value);
  final String name;
  final double value;
}

/// §7 Top items: name + value above a 10 dp ground-colour track; the first
/// bar a teal gradient, then teal400, 300, 200. Widths grow from 0.
class TopItemsBars extends StatelessWidget {
  const TopItemsBars({super.key, required this.items, this.maxItems = 5, this.empty});

  final List<TopItemBar> items;
  final int maxItems;
  final Widget? empty;

  static const _fills = [AppColors.teal400, AppColors.teal300, AppColors.teal200];

  @override
  Widget build(BuildContext context) {
    final rows = items.where((e) => e.value > 0).take(maxItems).toList();
    if (rows.isEmpty) return empty ?? const SizedBox.shrink();
    final maxV = rows.map((e) => e.value).fold<double>(0, math.max);
    final reduce = context.reduceMotion;
    final text = AppType.label.copyWith(color: AppColors.ink900);
    return RepaintBoundary(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Semantics(
            label: '${rows[i].name}, ${formatRupees(rows[i].value, decimals: false)}',
            excludeSemantics: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(rows[i].name, style: text, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 10),
                Text(compactRupees(rows[i].value), style: AppType.num(text)),
              ]),
              const SizedBox(height: 6),
              Container(
                height: 10,
                decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(5)),
                alignment: Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('top-item-$i'),
                  tween: Tween(begin: reduce ? rows[i].value / maxV : 0, end: rows[i].value / maxV),
                  duration: reduce ? Duration.zero : AppMotion.chartDraw,
                  curve: AppMotion.chartCurve,
                  builder: (context, f, _) => FractionallySizedBox(
                    widthFactor: f.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        color: i == 0 ? null : _fills[math.min(i - 1, _fills.length - 1)],
                        gradient: i == 0 ? const LinearGradient(colors: [AppColors.teal700, AppColors.teal500]) : null,
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// Insights KPI tile: label, big value, optional change line. [highlight] is
/// the teal Sales tile (white text, amber arrow). [up] colours the change on
/// white tiles (teal up, red down) and picks the arrow.
class KpiTile extends StatelessWidget {
  const KpiTile({super.key, required this.label, required this.value, this.change, this.up, this.highlight = false});

  final String label;
  final String value;
  final String? change;
  final bool? up;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final fg = highlight ? AppColors.surface : AppColors.ink900;
    final changeColor = highlight ? AppColors.surface : (up == false ? AppColors.dangerText : AppColors.teal700);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: highlight ? const LinearGradient(begin: Alignment(-0.34, -0.94), end: Alignment(0.34, 0.94), colors: [AppColors.teal700, AppColors.teal800]) : null,
        color: highlight ? null : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: highlight ? null : Border.all(color: AppColors.lineSoft),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.meta.copyWith(fontSize: 11, color: highlight ? AppColors.surface.withValues(alpha: 0.9) : AppColors.ink500)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: AppType.num(AppType.h3.copyWith(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: fg))),
        ),
        if (change != null) ...[
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (up != null) ...[
                Icon(up! ? PhosphorIconsBold.trendUp : PhosphorIconsBold.trendDown, size: 12, color: highlight ? AppColors.amber400 : changeColor),
                const SizedBox(width: 3),
              ],
              Text(change!, maxLines: 1, style: AppType.num(AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: changeColor))),
            ]),
          ),
        ],
      ]),
    );
  }
}
