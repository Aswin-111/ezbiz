// §6.7 item sheet: the item dialog's fields in the new layout. UI only — the
// page passes its own field builder (same formatters, zero-clearing and
// validation), its own recalculation callbacks (the existing money functions)
// and its own save/cancel/delete, so the values it produces are exactly the
// old dialog's. Every field keeps its label (tests find fields by label).
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

typedef ItemFieldBuilder = Widget Function(
  String label,
  TextEditingController controller, {
  bool enabled,
  bool autofocus,
  int maxLines,
  Function(String)? onChanged,
});

/// Opens [ItemSheet] as a modal bottom sheet (not dismissible by tapping
/// outside, like the old dialog).
Future<void> showItemSheet(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
    builder: builder,
  );
}

class ItemSheet extends StatefulWidget {
  const ItemSheet({
    super.key,
    required this.item,
    required this.controllers,
    required this.formKey,
    required this.field,
    required this.onRateInputs,
    required this.onQtyInputs,
    required this.onNetRate,
    required this.onSave,
    required this.onCancel,
    this.onDelete,
    this.inCart = false,
  });

  final Map<String, dynamic> item;
  final Map<String, TextEditingController> controllers;
  final GlobalKey<FormState> formKey;
  final ItemFieldBuilder field;
  /// Tax or Rate edited (page: _recalculateFromRate).
  final VoidCallback onRateInputs;
  /// Quantity or Discount edited (page: _recalculateSubtotal).
  final VoidCallback onQtyInputs;
  /// Net Rate edited (page: _recalculateFromNetRate).
  final VoidCallback onNetRate;
  final VoidCallback onSave;
  final VoidCallback onCancel;
  /// Remove the line (only for a line already in the cart).
  final VoidCallback? onDelete;
  final bool inCart;

  @override
  State<ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<ItemSheet> {
  Map<String, TextEditingController> get c => widget.controllers;

  void _changed(VoidCallback recalc) {
    recalc();
    setState(() {});
  }

  Widget _f(String label, String key, {bool enabled = true, bool autofocus = false, VoidCallback? recalc}) => widget.field(
        label,
        c[key]!,
        enabled: enabled,
        autofocus: autofocus,
        maxLines: 1,
        onChanged: recalc == null ? null : (_) => _changed(recalc),
      );

  String _text(String key) => c[key]?.text.trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final name = asText(widget.item['item_name'], fallback: 'Edit Item');
    final tax = _text('tax');
    final net = _text('netrate');
    final qty = _text('qty');
    final disc = double.tryParse(_text('discount')) ?? 0;
    final meta = AppType.num(AppType.meta);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 10),
        Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(3)))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MonogramTile(name, size: 48, radius: 15),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: AppType.h3.copyWith(fontWeight: FontWeight.w800), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  ['MRP ₹${_text('mrp')}', if (tax.isNotEmpty) 'GST ${_trim(tax)}%', if (_text('wholesale').isNotEmpty) 'WS ${_text('wholesale') == '—' ? '—' : '₹${_text('wholesale')}'}'].join(' · '),
                  style: meta,
                ),
              ]),
            ),
            IconButton(
              key: const Key('item-cancel'),
              tooltip: 'Close',
              style: IconButton.styleFrom(backgroundColor: AppColors.ground, fixedSize: const Size(36, 36), minimumSize: const Size(36, 36)),
              icon: const Icon(PhosphorIconsRegular.x, size: 18, color: AppColors.ink700),
              onPressed: widget.onCancel,
            ),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Form(
              key: widget.formKey,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Quantity first and widest: it is what the rep changes most.
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(color: AppColors.ground, borderRadius: BorderRadius.circular(AppRadius.card)),
                  child: Row(children: [
                    Expanded(flex: 3, child: _f('Quantity', 'qty', autofocus: true, recalc: widget.onQtyInputs)),
                    const SizedBox(width: 10),
                    Expanded(flex: 2, child: _f('Free', 'free')),
                  ]),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _f('Rate', 'rate', recalc: widget.onRateInputs)),
                  const SizedBox(width: 10),
                  Expanded(child: _f('Discount', 'discount', recalc: widget.onQtyInputs)),
                  const SizedBox(width: 10),
                  Expanded(child: _f('Tax', 'tax', recalc: widget.onRateInputs)),
                ]),
                const SizedBox(height: 8),
                Text(
                  net.isEmpty ? 'Rate before tax.' : 'Rate before tax. With ${_trim(tax)}% GST: ₹$net each.',
                  key: const Key('item-rate-help'),
                  style: AppType.meta.copyWith(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _f('Net Rate', 'netrate', recalc: widget.onNetRate)),
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: _f('Offer Remark', 'offer')),
                ]),
                const SizedBox(height: 14),
                // Read-only facts, kept as fields (same values as before).
                Row(children: [
                  Expanded(child: _f('Stock', 'stock', enabled: false)),
                  const SizedBox(width: 10),
                  Expanded(child: _f('MRP', 'mrp', enabled: false)),
                  const SizedBox(width: 10),
                  Expanded(child: _f('Wholesale', 'wholesale', enabled: false)),
                ]),
                const SizedBox(height: 14),
                // Breakdown: only values the page already computed.
                Container(
                  key: const Key('item-breakdown'),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(color: AppColors.rowHighlight, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.teal100)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (qty.isNotEmpty && net.isNotEmpty) Text('$qty × ₹$net', style: AppType.num(AppType.body.copyWith(fontWeight: FontWeight.w600))),
                    if (disc > 0) ...[
                      const SizedBox(height: 6),
                      Text('Discount ${_trim(_text('discount'))}%', style: AppType.num(AppType.body.copyWith(fontWeight: FontWeight.w600, color: AppColors.teal700))),
                    ],
                    const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: AppColors.teal100)),
                    // Line total = the dialog's read-only Subtotal field, as before.
                    Row(children: [
                      Expanded(child: Text('Line total', style: AppType.title.copyWith(fontSize: 14))),
                      SizedBox(width: 150, child: _f('Subtotal', 'subtotal', enabled: false)),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.paddingOf(context).bottom),
          child: Row(children: [
            if (widget.onDelete != null) ...[
              SquareIconButton(
                key: const Key('item-delete'),
                icon: PhosphorIconsRegular.trash,
                tooltip: 'Remove item',
                size: 56,
                background: AppColors.dangerBg,
                iconColor: AppColors.dangerText,
                bordered: false,
                onPressed: widget.onDelete,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: AppButton(key: const Key('item-save'), label: widget.inCart ? 'Update item' : 'Add to cart', onPressed: widget.onSave),
            ),
          ]),
        ),
      ]),
    );
  }

  static String _trim(String s) {
    final d = double.tryParse(s);
    if (d == null) return s;
    return d == d.roundToDouble() ? d.toInt().toString() : s;
  }
}
