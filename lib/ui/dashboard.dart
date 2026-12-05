// §4 TodayCard, QuickTile, WeekColumns (Home "This week"), SwipeToConfirm.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'format.dart';

class TodayStat {
  const TodayStat({required this.label, required this.value, this.dot = false});
  final String label;
  final String value;
  /// Amber dot before the label (Collected).
  final bool dot;
}

/// Teal "Today" card: overline + date chip, the amount (₹ in amber200, paise
/// white 72 %), trend chip, white hairline, three stats. No glows, no rings.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.amount, required this.dateLabel, this.trendPercent, this.stats = const [], this.title = "TODAY'S SALES", this.trendSuffix = 'vs yesterday'});

  final num amount;
  final String dateLabel;
  final double? trendPercent;
  final List<TodayStat> stats;
  final String title;
  final String trendSuffix;

  @override
  Widget build(BuildContext context) {
    final chip = BoxDecoration(color: const Color(0x24000000), borderRadius: BorderRadius.circular(AppRadius.pill));
    final chipText = AppType.meta.copyWith(color: AppColors.surface, fontWeight: FontWeight.w700);
    final up = (trendPercent ?? 0) >= 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppGradients.todayCard,
        borderRadius: BorderRadius.circular(AppRadius.hero),
        border: Border.all(color: const Color(0x24FFFFFF)),
        boxShadow: const [BoxShadow(color: Color(0x470A8371), offset: Offset(0, 12), blurRadius: 30)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: AppType.overline.copyWith(color: AppColors.surface))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: chip, child: Text(dateLabel, style: chipText)),
        ]),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AmountText(amount, size: 40, color: AppColors.surface, symbolColor: AppColors.amber200, paiseColor: const Color(0xB8FFFFFF), tracking: -1.2),
        ),
        if (trendPercent != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: chip,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(up ? PhosphorIconsBold.trendUp : PhosphorIconsBold.trendDown, size: 14, color: AppColors.surface),
              const SizedBox(width: 4),
              Text('${trendPercent!.abs().toStringAsFixed(1)}% ${up ? '' : 'down '}$trendSuffix', style: AppType.num(chipText)),
            ]),
          ),
        ],
        if (stats.isNotEmpty) ...[
          Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 16), color: const Color(0x33FFFFFF)),
          IntrinsicHeight(
            child: Row(children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) Container(width: 1, color: const Color(0x33FFFFFF), margin: const EdgeInsets.only(right: 16)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (stats[i].dot) ...[Container(width: 6, height: 6, decoration: const BoxDecoration(color: AppColors.amber500, shape: BoxShape.circle)), const SizedBox(width: 5)],
                      Flexible(child: Text(stats[i].label, style: AppType.meta.copyWith(fontSize: 11, color: AppColors.surface), overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 3),
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(stats[i].value, style: AppType.num(AppType.h3.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.surface)))),
                  ]),
                ),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}

enum QuickTileTone { teal, amber }

/// Radius 22, tinted gradient, 44 dp icon tile, title 15/800 + one-line hint,
/// ↗ arrow top-right.
class QuickTile extends StatelessWidget {
  const QuickTile({super.key, required this.title, required this.hint, required this.icon, required this.onTap, this.tone = QuickTileTone.teal});

  final String title;
  final String hint;
  final IconData icon;
  final VoidCallback? onTap;
  final QuickTileTone tone;

  @override
  Widget build(BuildContext context) {
    final teal = tone == QuickTileTone.teal;
    return Pressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: '$title. $hint',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(gradient: teal ? AppGradients.tealTile : AppGradients.amberTile, borderRadius: BorderRadius.circular(22)),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: teal ? AppColors.teal700 : null,
                gradient: teal ? null : AppGradients.amberCta,
                borderRadius: BorderRadius.circular(AppRadius.tile),
                boxShadow: teal ? const [BoxShadow(color: Color(0x470A8371), offset: Offset(0, 8), blurRadius: 18)] : const [BoxShadow(color: Color(0x47E08D00), offset: Offset(0, 8), blurRadius: 18)],
              ),
              child: Icon(icon, size: 22, color: teal ? AppColors.surface : AppColors.ink900),
            ),
            const SizedBox(height: 12),
            Text(title, style: AppType.title.copyWith(fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(hint, style: AppType.meta.copyWith(fontWeight: FontWeight.w500, color: AppColors.ink700), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
          Positioned(top: 2, right: 0, child: Icon(PhosphorIconsBold.arrowUpRight, size: 18, color: teal ? AppColors.teal700 : AppColors.amber700)),
        ]),
      ),
    );
  }
}

/// Seven rounded columns, teal tints by size, the highlighted day amber with a
/// value pill above. Heights animate in (chartDraw) unless reduce motion.
class WeekColumns extends StatelessWidget {
  const WeekColumns({super.key, required this.values, required this.labels, required this.highlight, this.height = 92});

  final List<double> values;
  final List<String> labels;
  final int highlight;
  final double height;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<double>(0, (a, b) => b > a ? b : a);
    final reduce = context.reduceMotion;
    Color tint(double v) {
      if (max <= 0) return AppColors.teal100;
      final r = v / max;
      if (r > 0.8) return AppColors.teal300;
      if (r > 0.6) return AppColors.teal200;
      return AppColors.teal100;
    }

    final total = values.fold<double>(0, (a, b) => a + b);
    return Semantics(
      label: 'Sales per day: ${[for (var i = 0; i < values.length; i++) '${labels[i]} ${formatRupees(values[i])}'].join(', ')}. Total ${formatRupees(total)}',
      child: ExcludeSemantics(
        child: Column(children: [
          SizedBox(
            height: height + 22,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: reduce ? 1 : 0, end: 1),
              duration: reduce ? Duration.zero : AppMotion.chartDraw,
              curve: AppMotion.chartCurve,
              builder: (context, t, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < values.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      if (i == highlight && values[i] > 0)
                        Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.ink900, borderRadius: BorderRadius.circular(6)),
                          child: FittedBox(child: Text(compactRupees(values[i]), style: AppType.num(AppType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.surface)))),
                        ),
                      Container(
                        height: ((max <= 0 ? 0.0 : values[i] / max) * height * t).clamp(6.0, height),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: i == highlight ? null : tint(values[i]),
                          gradient: i == highlight ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [AppColors.amber400, AppColors.amber600]) : null,
                        ),
                      ),
                    ]),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: AppType.meta.copyWith(fontSize: 11, color: i == highlight ? AppColors.amber700 : AppColors.ink400, fontWeight: i == highlight ? FontWeight.w800 : FontWeight.w600),
                ),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// 64 dp teal track, 52 dp amber thumb. Drag past 85 % confirms; otherwise it
/// springs back. Screen readers get a button that asks for confirmation.
class SwipeToConfirm extends StatefulWidget {
  const SwipeToConfirm({super.key, required this.label, required this.onConfirmed, this.semanticAction = 'Confirm', this.confirmTitle = 'Are you sure?', this.enabled = true, this.thumbKey});

  final String label;
  final VoidCallback onConfirmed;
  final String semanticAction;
  final String confirmTitle;
  final bool enabled;
  final Key? thumbKey;

  @override
  State<SwipeToConfirm> createState() => _SwipeToConfirmState();
}

class _SwipeToConfirmState extends State<SwipeToConfirm> with SingleTickerProviderStateMixin {
  static const _track = 64.0, _thumb = 52.0, _pad = 6.0;
  double _x = 0;
  bool _done = false;
  bool _halfBuzzed = false;
  // Created in initState: a lazy `late final` would first be built in
  // dispose() (when the thumb never sprang back) and assert there.
  late final AnimationController _back;
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _back = AnimationController(vsync: this, duration: AppMotion.standard)..addListener(() => setState(() => _x = _from * (1 - Curves.easeOutBack.transform(_back.value))));
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  Future<void> _a11yConfirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(widget.confirmTitle),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(widget.semanticAction)),
        ],
      ),
    );
    if (ok == true) _confirm();
  }

  void _confirm() {
    HapticFeedback.mediumImpact();
    setState(() => _done = true);
    widget.onConfirmed();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.semanticAction,
      onTap: widget.enabled && !_done ? _a11yConfirm : null,
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, c) {
        final maxX = c.maxWidth - _thumb - _pad * 2;
        final progress = maxX <= 0 ? 0.0 : (_x / maxX).clamp(0.0, 1.0);
        return Container(
          height: _track,
          decoration: BoxDecoration(gradient: widget.enabled ? AppGradients.tealPanel : null, color: widget.enabled ? null : AppColors.lineSoft, borderRadius: BorderRadius.circular(22)),
          child: Stack(alignment: Alignment.centerLeft, children: [
            if (_done || progress > 0)
              Container(width: _x + _thumb + _pad * 2, decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(22))),
            Center(
              child: Opacity(
                opacity: (1 - progress * 1.4).clamp(0.0, 1.0),
                child: Padding(
                  // Clear of the thumb on the left; shrinks with an ellipsis.
                  padding: const EdgeInsets.only(left: _thumb + _pad * 2, right: 12),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.title.copyWith(color: widget.enabled ? AppColors.surface : AppColors.ink400))),
                    const SizedBox(width: 8),
                    Text('›››', style: AppType.title.copyWith(color: widget.enabled ? const Color(0x99FFFFFF) : AppColors.ink400)),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: _pad + (_done ? maxX : _x),
              child: GestureDetector(
                key: widget.thumbKey,
                onHorizontalDragUpdate: !widget.enabled || _done
                    ? null
                    : (d) {
                        setState(() => _x = (_x + d.delta.dx).clamp(0.0, maxX));
                        if (!_halfBuzzed && _x > maxX * 0.5) {
                          _halfBuzzed = true;
                          HapticFeedback.selectionClick();
                        }
                      },
                onHorizontalDragEnd: !widget.enabled || _done
                    ? null
                    : (_) {
                        _halfBuzzed = false;
                        if (_x >= maxX * 0.85) {
                          _confirm();
                        } else {
                          _from = _x;
                          _back.forward(from: 0);
                        }
                      },
                child: Container(
                  width: _thumb,
                  height: _thumb,
                  decoration: BoxDecoration(gradient: widget.enabled ? AppGradients.amberCta : null, color: widget.enabled ? null : AppColors.line, borderRadius: BorderRadius.circular(16)),
                  child: Icon(_done ? PhosphorIconsBold.check : PhosphorIconsBold.arrowRight, size: 22, color: AppColors.ink900),
                ),
              ),
            ),
          ]),
        );
      }),
    );
  }
}
