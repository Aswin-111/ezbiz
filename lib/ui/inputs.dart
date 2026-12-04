// §4 AppSearchField, AppTextField, AppChip, StatusBadge, StockPill,
// SegmentedTabs.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'format.dart';

/// 52 dp white search box, radius 16, leading search icon, clear button when
/// there is text, placeholder with the count ("Search 2,181 items").
class AppSearchField extends StatefulWidget {
  const AppSearchField({super.key, this.controller, this.focusNode, this.hint = 'Search', this.onChanged, this.onSubmitted, this.onClear, this.fieldKey, this.autofocus = false});

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final Key? fieldKey;
  final bool autofocus;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late final TextEditingController _c = widget.controller ?? TextEditingController();

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    if (widget.controller == null) _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: AppColors.line),
        boxShadow: const [BoxShadow(color: Color(0x0A16201D), offset: Offset(0, 1), blurRadius: 2)],
      ),
      padding: const EdgeInsets.only(left: 14, right: 4),
      child: Row(children: [
        const Icon(PhosphorIconsRegular.magnifyingGlass, size: 20, color: AppColors.ink500),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            key: widget.fieldKey,
            controller: _c,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            textInputAction: TextInputAction.search,
            style: AppType.body.copyWith(color: AppColors.ink900),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: AppType.body.copyWith(color: AppColors.ink400),
              filled: false,
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
        if (_c.text.isNotEmpty)
          IconButton(
            tooltip: 'Clear search',
            icon: const Icon(PhosphorIconsRegular.x, size: 18, color: AppColors.ink500),
            onPressed: () {
              _c.clear();
              widget.onChanged?.call('');
              widget.onClear?.call();
            },
          ),
      ]),
    );
  }
}

/// Label above (12/700), 50–52 dp field, surfaceAlt fill and line border;
/// focused: white fill, 2 px teal border and a soft ring; error: 2 px danger
/// border and message below.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.hint,
    this.error,
    this.prefixText,
    this.suffixText,
    this.prefixIcon,
    this.suffix,
    this.keyboardType,
    this.inputFormatters,
    this.obscureText = false,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.fieldKey,
    this.optional = false,
    this.enabled = true,
    this.height = 52,
    this.autofillHints,
  });

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final String? error;
  final String? prefixText;
  final String? suffixText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final Key? fieldKey;
  final bool optional;
  final bool enabled;
  final double height;
  final Iterable<String>? autofillHints;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late final FocusNode _f = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _f.removeListener(_changed);
    if (widget.focusNode == null) _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _f.hasFocus;
    final hasError = widget.error != null && widget.error!.isNotEmpty;
    final labelColor = hasError ? AppColors.dangerText : (focused ? AppColors.teal700 : AppColors.ink700);
    final borderColor = hasError ? AppColors.dangerBorder : (focused ? AppColors.teal600 : AppColors.line);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text.rich(
        TextSpan(children: [
          TextSpan(text: widget.label),
          if (widget.optional) TextSpan(text: ' (optional)', style: AppType.label.copyWith(fontWeight: FontWeight.w500, color: AppColors.ink400)),
        ]),
        style: AppType.label.copyWith(color: labelColor),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 6),
      AnimatedContainer(
        duration: AppMotion.standard,
        curve: AppMotion.standardCurve,
        height: widget.height,
        padding: EdgeInsets.symmetric(horizontal: (focused || hasError) ? 11 : 12),
        decoration: BoxDecoration(
          color: (focused || hasError) ? AppColors.surface : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadius.input),
          border: Border.all(color: borderColor, width: (focused || hasError) ? 2 : 1),
          boxShadow: focused && !hasError ? const [BoxShadow(color: Color(0x1F0BAE98), spreadRadius: 4)] : null,
        ),
        child: Row(children: [
          if (widget.prefixIcon != null) ...[Icon(widget.prefixIcon, size: 20, color: focused ? AppColors.teal700 : AppColors.ink400), const SizedBox(width: 10)],
          if (widget.prefixText != null) ...[Text(widget.prefixText!, style: AppType.body.copyWith(fontWeight: FontWeight.w600, color: AppColors.ink400)), const SizedBox(width: 4)],
          Expanded(
            child: TextField(
              key: widget.fieldKey,
              controller: widget.controller,
              focusNode: _f,
              enabled: widget.enabled,
              obscureText: widget.obscureText,
              keyboardType: widget.keyboardType,
              inputFormatters: widget.inputFormatters,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              textInputAction: widget.textInputAction,
              autofillHints: widget.autofillHints,
              style: AppType.title.copyWith(fontWeight: FontWeight.w600, fontFeatures: AppType.tabular),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: AppType.body.copyWith(color: AppColors.ink400),
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (widget.suffixText != null) Text(widget.suffixText!, style: AppType.body.copyWith(fontWeight: FontWeight.w700, color: focused ? AppColors.teal700 : AppColors.ink400)),
          if (widget.suffix != null) widget.suffix!,
        ]),
      ),
      if (hasError) ...[
        const SizedBox(height: 6),
        Text(widget.error!, style: AppType.meta.copyWith(color: AppColors.dangerText)),
      ],
    ]);
  }
}

/// 34–36 dp pill. Selected: teal fill, white text (+ amber check for presets).
class AppChip extends StatelessWidget {
  const AppChip({super.key, required this.label, this.selected = false, this.onTap, this.count, this.check = false, this.height = 34});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final int? count;
  final bool check;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.teal700 : AppColors.surface,
        shape: StadiumBorder(side: selected ? BorderSide.none : const BorderSide(color: AppColors.line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: height,
            padding: EdgeInsets.symmetric(horizontal: count != null ? 12 : 14),
            // No alignment here: in a Wrap it would stretch the chip full width.
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (check && selected) ...[const Icon(PhosphorIconsBold.check, size: 14, color: AppColors.amber400), const SizedBox(width: 6)],
              Text(label, style: AppType.meta.copyWith(fontSize: 13, fontWeight: selected ? FontWeight.w700 : FontWeight.w600, color: selected ? AppColors.surface : AppColors.ink700)),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.amber500, borderRadius: BorderRadius.circular(9)),
                  child: Text('$count', style: AppType.num(AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.ink900))),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

enum BadgeTone { teal, amber, info, danger, neutral }

/// 22–24 dp pill, 11/700. The word always carries the meaning, not only colour.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, this.tone = BadgeTone.teal, this.square = false});

  /// Picks the tone from a status / payment word (§4).
  factory StatusBadge.forStatus(String status, {Key? key}) {
    final s = status.toLowerCase();
    final tone = switch (s) {
      'credit' || 'retail' => BadgeTone.amber,
      'upi' => BadgeTone.info,
      'cancelled' || 'canceled' => BadgeTone.danger,
      'pending' || 'billed' || 'cash' || 'saved' || 'completed' => BadgeTone.teal,
      _ => BadgeTone.neutral,
    };
    final label = status.isEmpty ? status : status[0].toUpperCase() + status.substring(1).toLowerCase();
    return StatusBadge(label, key: key, tone: tone);
  }

  final String label;
  final BadgeTone tone;
  /// Square-cornered uppercase tag (price level "RETAIL").
  final bool square;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      BadgeTone.teal => (AppColors.teal100, AppColors.teal800),
      BadgeTone.amber => (AppColors.amber100, AppColors.amber700),
      BadgeTone.info => (AppColors.infoBg, AppColors.infoText),
      BadgeTone.danger => (AppColors.dangerBg, AppColors.dangerText),
      BadgeTone.neutral => (AppColors.lineSoft, AppColors.ink700),
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: square ? 6 : 8, vertical: square ? 2 : 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(square ? 6 : AppRadius.pill)),
      child: Text(
        square ? label.toUpperCase() : label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppType.meta.copyWith(fontSize: square ? 10 : 11, fontWeight: square ? FontWeight.w800 : FontWeight.w700, letterSpacing: square ? 0.4 : 0, color: fg),
      ),
    );
  }
}

/// Negative → "Stock −35" (danger); zero → "Out of stock"; positive → "120 in stock".
class StockPill extends StatelessWidget {
  const StockPill(this.stock, {super.key});

  final num stock;

  static String textFor(num stock) {
    if (stock < 0) return 'Stock −${formatQty(-stock)}';
    if (stock == 0) return 'Out of stock';
    return '${formatQty(stock)} in stock';
  }

  @override
  Widget build(BuildContext context) {
    return StatusBadge(textFor(stock), tone: stock > 0 ? BadgeTone.teal : BadgeTone.danger);
  }
}

/// Track with a sliding white thumb (220 ms). [dark] for use on teal cards.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({super.key, required this.labels, required this.index, required this.onChanged, this.dark = false, this.height = 44, this.keys});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final bool dark;
  final double height;
  final List<Key>? keys;

  @override
  Widget build(BuildContext context) {
    final dur = context.reduceMotion ? Duration.zero : AppMotion.standard;
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: dark ? const Color(0x2E000000) : AppColors.segmentTrack, borderRadius: BorderRadius.circular(AppRadius.input)),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / labels.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: dur,
            curve: AppMotion.standardCurve,
            left: w * index,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [BoxShadow(color: Color(0x1416201D), offset: Offset(0, 2), blurRadius: 8)],
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: GestureDetector(
                    key: keys != null ? keys![i] : null,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Center(
                      child: Text(
                        labels[i],
                        style: AppType.meta.copyWith(
                          fontSize: 13,
                          fontWeight: i == index ? FontWeight.w800 : FontWeight.w700,
                          color: i == index ? AppColors.ink900 : (dark ? const Color(0xE6FFFFFF) : AppColors.ink500),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}
