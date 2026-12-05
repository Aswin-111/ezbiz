// §8 date filter: DateRange, presets, DateRangePill and the "Choose dates"
// sheet. Every calendar date is an IST date (the shop's calendar), held as a
// plain local `DateTime(y, m, d)`.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../helper/fin_year.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'app_button.dart';
import 'basics.dart';
import 'inputs.dart';
import 'shell.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// An inclusive range of calendar dates. [preset] is a [DatePreset] name when
/// the range came from a preset chip, otherwise null ("Custom").
@immutable
class DateRange {
  DateRange({required DateTime from, required DateTime to, this.preset})
      : from = _day(from.isAfter(to) ? to : from),
        to = _day(from.isAfter(to) ? from : to);

  final DateTime from;
  final DateTime to;
  final String? preset;

  /// Number of calendar days, both ends included.
  int get days => DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;

  DatePreset? get presetValue => DatePreset.values.where((p) => p.name == preset).firstOrNull;

  /// The preset's chip label, or "Custom".
  String get presetLabel {
    final p = presetValue;
    if (p == null) return 'Custom';
    // The FY label comes from the range itself so it never drifts from it.
    return p == DatePreset.finYear ? 'FY ${finYearLabelOfDate(from)}' : p.label(from);
  }

  DateRange copyWith({DateTime? from, DateTime? to, String? preset, bool clearPreset = false}) =>
      DateRange(from: from ?? this.from, to: to ?? this.to, preset: clearPreset ? null : (preset ?? this.preset));

  @override
  bool operator ==(Object other) => other is DateRange && other.from == from && other.to == to && other.preset == preset;

  @override
  int get hashCode => Object.hash(from, to, preset);

  @override
  String toString() => 'DateRange(${DateFormat('yyyy-MM-dd').format(from)} .. ${DateFormat('yyyy-MM-dd').format(to)}, $preset)';
}

enum DatePreset { today, yesterday, last7, last30, thisMonth, lastMonth, finYear }

extension DatePresetLabel on DatePreset {
  /// Chip label; the FY one depends on [now] ("FY 26-27").
  String label(DateTime now) => switch (this) {
        DatePreset.today => 'Today',
        DatePreset.yesterday => 'Yesterday',
        DatePreset.last7 => 'Last 7 days',
        DatePreset.last30 => 'Last 30 days',
        DatePreset.thisMonth => 'This month',
        DatePreset.lastMonth => 'Last month',
        DatePreset.finYear => 'FY ${finYearLabel(now)}',
      };
}

/// The range for preset [p] on the IST calendar day of [now]. Ranges that
/// run "so far" (this month, FY) end today, never in the future.
DateRange presetRange(DatePreset p, DateTime now) {
  final t = istDate(now);
  final (from, to) = switch (p) {
    DatePreset.today => (t, t),
    DatePreset.yesterday => (DateTime(t.year, t.month, t.day - 1), DateTime(t.year, t.month, t.day - 1)),
    DatePreset.last7 => (DateTime(t.year, t.month, t.day - 6), t),
    DatePreset.last30 => (DateTime(t.year, t.month, t.day - 29), t),
    DatePreset.thisMonth => (DateTime(t.year, t.month, 1), t),
    DatePreset.lastMonth => (DateTime(t.year, t.month - 1, 1), DateTime(t.year, t.month, 0)),
    DatePreset.finYear => (finYearRange(now).start, t),
  };
  return DateRange(from: from, to: to, preset: p.name);
}

/// "1 Dec – 4 Dec 2026"; the year is shown once when both ends share it,
/// a single day is "4 Dec 2026".
String formatDateRange(DateRange r) {
  final full = DateFormat('d MMM yyyy');
  if (r.from == r.to) return full.format(r.from);
  if (r.from.year == r.to.year) return '${DateFormat('d MMM').format(r.from)} – ${full.format(r.to)}';
  return '${full.format(r.from)} – ${full.format(r.to)}';
}

/// §8 pill: white card, amber calendar tile, range + preset name, "Change".
/// [compact] is the 40 dp version used on Insights.
class DateRangePill extends StatelessWidget {
  const DateRangePill({super.key, required this.range, required this.onTap, this.compact = false});

  final DateRange range;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = formatDateRange(range);
    final tile = compact ? 28.0 : 34.0;
    return Semantics(
      button: true,
      label: 'Dates: $text, ${range.presetLabel}. Change',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: compact ? 40 : 48,
          padding: EdgeInsets.only(left: compact ? 6 : 7, right: compact ? 5 : 7),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(compact ? 13 : AppRadius.button),
            border: Border.all(color: AppColors.lineSoft),
          ),
          child: Row(children: [
            Container(
              width: tile,
              height: tile,
              decoration: BoxDecoration(gradient: AppGradients.amberTile, borderRadius: BorderRadius.circular(compact ? 9 : 11)),
              child: Icon(PhosphorIconsRegular.calendarBlank, size: compact ? 16 : 18, color: AppColors.amber700),
            ),
            SizedBox(width: compact ? 8 : 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.num(AppType.title.copyWith(fontSize: compact ? 13 : 14, height: compact ? 16 / 13 : 18 / 14, fontWeight: FontWeight.w800)),
                ),
                Text(
                  range.presetLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.meta.copyWith(fontSize: compact ? 10.5 : 11, height: compact ? 13 / 10.5 : 14 / 11),
                ),
              ]),
            ),
            const SizedBox(width: 6),
            AppChip(label: 'Change', onTap: onTap, height: compact ? 28 : 32),
          ]),
        ),
      ),
    );
  }
}

/// Opens the §8 "Choose dates" sheet. Returns the chosen range, or null when
/// dismissed. [now] defaults to the clock (tests pass a fixed instant);
/// [applyLabel] replaces "Apply · N days" (e.g. "Show 42 bills · 4 days").
Future<DateRange?> showDateRangeSheet(
  BuildContext context, {
  required DateRange initial,
  DateTime? now,
  String Function(DateRange)? applyLabel,
}) {
  return showAppSheet<DateRange>(
    context,
    builder: (_) => DateRangeSheet(initial: initial, now: now ?? DateTime.now(), applyLabel: applyLabel),
  );
}

/// Longest range the sheet allows (1 year, leap year included).
const maxRangeDays = 366;

class DateRangeSheet extends StatefulWidget {
  const DateRangeSheet({super.key, required this.initial, required this.now, this.applyLabel});

  final DateRange initial;
  final DateTime now;
  final String Function(DateRange)? applyLabel;

  @override
  State<DateRangeSheet> createState() => _DateRangeSheetState();
}

class _DateRangeSheetState extends State<DateRangeSheet> {
  /// Months reachable by going back (20 years).
  static const _monthsBack = 240;

  late final DateTime _today = istDate(widget.now);
  late DateTime _from;
  late DateTime _to;
  DatePreset? _preset;
  bool _pickingEnd = false;
  late int _page;
  late final PageController _pages;

  int get _lastPage => _monthsBack;

  DateTime _monthOf(int page) => DateTime(_today.year, _today.month - (_lastPage - page), 1);

  int _pageOf(DateTime d) => (_lastPage - ((_today.year - d.year) * 12 + _today.month - d.month)).clamp(0, _lastPage);

  DateRange get _range => DateRange(from: _from, to: _to, preset: _preset?.name);

  bool get _tooLong => _range.days > maxRangeDays;

  @override
  void initState() {
    super.initState();
    _setRange(widget.initial.from, widget.initial.to, widget.initial.presetValue);
    _page = _pageOf(_to);
    _pages = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _setRange(DateTime from, DateTime to, DatePreset? preset) {
    _from = _day(from);
    _to = _day(to);
    _preset = preset;
    _pickingEnd = false;
  }

  void _goTo(int page) {
    page = page.clamp(0, _lastPage);
    if (page == _page || !_pages.hasClients) return;
    if (context.reduceMotion || (page - _page).abs() > 1) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(page, duration: AppMotion.emphasized, curve: AppMotion.emphasizedCurve);
    }
  }

  void _pickPreset(DatePreset p) {
    final r = presetRange(p, widget.now);
    setState(() => _setRange(r.from, r.to, p));
    _goTo(_pageOf(r.to));
  }

  void _reset() {
    setState(() => _setRange(widget.initial.from, widget.initial.to, widget.initial.presetValue));
    _goTo(_pageOf(_to));
  }

  void _pickDay(DateTime d) {
    setState(() {
      _preset = null;
      if (!_pickingEnd) {
        _from = d;
        _to = d;
        _pickingEnd = true;
      } else {
        if (d.isBefore(_from)) {
          _to = _from;
          _from = d;
        } else {
          _to = d;
        }
        _pickingEnd = false;
      }
    });
  }

  String _boxDate(DateTime d) {
    final sameYear = _from.year == _today.year && _to.year == _today.year;
    return DateFormat(sameYear ? 'EEE, d MMM' : 'd MMM yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final days = range.days;
    final label = widget.applyLabel?.call(range) ?? 'Apply · $days ${days == 1 ? 'day' : 'days'}';
    return Column(
      key: const Key('date-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: Semantics(header: true, child: Text('Choose dates', style: AppType.h2))),
          TextButton(
            key: const Key('date-reset'),
            onPressed: _reset,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.teal700,
              minimumSize: const Size(44, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              textStyle: AppType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            child: const Text('Reset'),
          ),
        ]),
        const SizedBox(height: 12),
        Flexible(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in DatePreset.values)
                  AppChip(
                    key: Key('date-preset-${p.name}'),
                    label: p.label(widget.now),
                    selected: _preset == p,
                    check: true,
                    onTap: () => _pickPreset(p),
                  ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _SummaryBox(key: const Key('date-from'), label: 'From', value: _boxDate(_from))),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(PhosphorIconsRegular.arrowRight, size: 18, color: AppColors.ink400),
                ),
                Expanded(child: _SummaryBox(key: const Key('date-to'), label: 'To', value: _boxDate(_to))),
              ]),
              const SizedBox(height: 14),
              _monthHeader(),
              const SizedBox(height: 10),
              Row(children: [
                for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(w, textAlign: TextAlign.center, style: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink400)),
                    ),
                  ),
              ]),
              const SizedBox(height: 6),
              SizedBox(
                height: _MonthGrid.height,
                child: PageView.builder(
                  controller: _pages,
                  itemCount: _lastPage + 1,
                  onPageChanged: (p) => setState(() => _page = p),
                  itemBuilder: (_, p) => _MonthGrid(
                    month: _monthOf(p),
                    today: _today,
                    from: _from,
                    to: _to,
                    onPick: _pickDay,
                  ),
                ),
              ),
              if (_tooLong)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    key: const Key('date-too-long'),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: AppColors.dangerBg, borderRadius: BorderRadius.circular(AppRadius.input)),
                    child: Text(
                      'Choose at most 1 year. This range is $days days.',
                      style: AppType.meta.copyWith(color: AppColors.dangerText, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        AppButton(
          key: const Key('date-apply'),
          label: label,
          onPressed: _tooLong ? null : () => Navigator.of(context).pop(range),
        ),
      ],
    );
  }

  Widget _monthHeader() {
    final prev = _page > 0;
    final next = _page < _lastPage;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(children: [
        _NavButton(key: const Key('date-prev-month'), icon: PhosphorIconsRegular.caretLeft, tooltip: 'Previous month', onPressed: prev ? () => _goTo(_page - 1) : null),
        Expanded(
          child: Text(
            DateFormat('MMMM yyyy').format(_monthOf(_page)),
            key: const Key('date-month'),
            textAlign: TextAlign.center,
            style: AppType.title.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        _NavButton(key: const Key('date-next-month'), icon: PhosphorIconsRegular.caretRight, tooltip: 'Next month', onPressed: next ? () => _goTo(_page + 1) : null),
      ]),
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.teal50,
          borderRadius: BorderRadius.circular(AppRadius.input),
          border: Border.all(color: AppColors.teal200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: AppType.overline.copyWith(letterSpacing: 0, color: AppColors.teal700)),
          const SizedBox(height: 1),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.num(AppType.title.copyWith(fontSize: 14, height: 18 / 14, fontWeight: FontWeight.w800))),
        ]),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(12);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: tooltip,
        child: Opacity(
          opacity: onPressed == null ? 0.4 : 1,
          child: Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(borderRadius: r, side: const BorderSide(color: AppColors.line)),
            child: InkWell(
              borderRadius: r,
              onTap: onPressed,
              child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 16, color: AppColors.ink900)),
            ),
          ),
        ),
      ),
    );
  }
}

/// One month: Monday-first, always 6 rows so the height never jumps.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.today, required this.from, required this.to, required this.onPick});

  static const cell = 40.0;
  static const gap = 4.0;
  static const height = cell * 6 + gap * 5;

  final DateTime month;
  final DateTime today;
  final DateTime from;
  final DateTime to;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final lead = DateTime(month.year, month.month, 1).weekday - 1;
    final count = DateTime(month.year, month.month + 1, 0).day;
    return Column(children: [
      for (var row = 0; row < 6; row++) ...[
        if (row > 0) const SizedBox(height: gap),
        SizedBox(
          height: cell,
          child: Row(children: [
            for (var col = 0; col < 7; col++)
              Expanded(child: _cell(row * 7 + col - lead + 1, count)),
          ]),
        ),
      ],
    ]);
  }

  Widget _cell(int n, int count) {
    if (n < 1 || n > count) return const SizedBox.shrink();
    final d = DateTime(month.year, month.month, n);
    return _DayCell(
      key: Key('date-day-${DateFormat('yyyy-MM-dd').format(d)}'),
      date: d,
      isToday: d == today,
      future: d.isAfter(today),
      isStart: d == from,
      isEnd: d == to,
      inRange: !d.isBefore(from) && !d.isAfter(to),
      onTap: () => onPick(d),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({super.key, required this.date, required this.isToday, required this.future, required this.isStart, required this.isEnd, required this.inRange, required this.onTap});

  final DateTime date;
  final bool isToday;
  final bool future;
  final bool isStart;
  final bool isEnd;
  final bool inRange;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final edge = isStart || isEnd;
    final single = isStart && isEnd;
    // Band: full across middle days, half on the start (right) / end (left).
    Widget band = const SizedBox.expand();
    if (inRange && !single) {
      band = Row(children: [
        Expanded(child: ColoredBox(color: isStart ? Colors.transparent : AppColors.teal100)),
        Expanded(child: ColoredBox(color: isEnd ? Colors.transparent : AppColors.teal100)),
      ]);
    }
    final textStyle = AppType.num(AppType.body.copyWith(
      fontSize: 14,
      height: 1,
      fontWeight: edge ? FontWeight.w800 : (inRange ? FontWeight.w700 : FontWeight.w600),
      color: future ? AppColors.ink400 : (edge ? AppColors.surface : (inRange ? AppColors.teal800 : AppColors.ink900)),
    ));
    Widget circle = Container(
      alignment: Alignment.center,
      decoration: edge ? const BoxDecoration(color: AppColors.teal700, shape: BoxShape.circle) : null,
      child: Text('${date.day}', style: textStyle),
    );
    if (isToday) {
      // 2 px amber ring with a white gap.
      circle = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.surface,
          border: Border.all(color: AppColors.amber500, width: 2),
        ),
        child: circle,
      );
    }
    return Semantics(
      button: true,
      enabled: !future,
      selected: edge,
      label: DateFormat('EEE, d MMMM yyyy').format(date) + (isToday ? ', today' : ''),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: future ? null : onTap,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: band),
          SizedBox.square(dimension: _MonthGrid.cell, child: circle),
        ]),
      ),
    );
  }
}
