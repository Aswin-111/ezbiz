// §6.16 order detail: header "Order #N" + status badge, customer card (no
// "N/A" rows), item lines as in cart review (§6.8), SUMMARY card with the
// totals the server sends, and Delete / Edit in a bottom bar. Display only:
// every number shown comes straight from GET /orders/:no.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:ezbiz/HomeWidgets/customer_list.dart' show isBlankValue;
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:ezbiz/widgets/list_loading.dart';
import 'package:ezbiz/pages/edit_order_page.dart';

class OrderDetailPage extends StatefulWidget {
  final int ordNo;

  /// Optional for tests; defaults to [ApiClient.shared].
  final ApiClient? api;

  const OrderDetailPage({super.key, required this.ordNo, this.api});

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  bool _isLoading = true;
  Map<String, dynamic>? _orderData;
  String? _errorMessage;
  bool _isEditMode = false;
  bool _isSaving = false;
  List<Map<String, dynamic>> _editableItems = [];
  late final ApiClient _api = widget.api ?? ApiClient.shared;

  String get _orderStatus =>
      (_orderData?["order"]?["status"] ?? "").toString().toUpperCase();

  /// Billed or cancelled orders are owned by the billing software: no
  /// edit/delete until the operator moves them back to pending.
  bool get _isBilled =>
      _orderStatus == "BILLED" || _orderStatus == "CANCELLED";

  String get _lockedTooltip => _orderStatus == "CANCELLED"
      ? "Cancelled in the billing software"
      : "Already billed";
  @override
  void initState() {
    super.initState();
    _fetchOrderDetails();
  }

  void _showTopSnack(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? AppColors.dangerBorder : AppColors.teal700,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 80, 16, 0),
        duration: const Duration(milliseconds: 1200),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _saveOrderEdits() async {
    try {
      setState(() => _isSaving = true);

      final customer = _orderData!["order"]?["customer"];

      final payload = {
        "ord_date": _orderData!["order"]?["ord_date"],
        "ord_time": _orderData!["order"]?["ord_time"],
        "status_flag": _orderData!["order"]?["status"] == "BILLED" ? "Y" : "N",
        "customer": {
          "code": customer["code"],
          "name": customer["name"],
          "phone": customer["phone"],
          "address": customer["address"],
          "area": customer["area"],
        },
        "items":
            _editableItems.map((item) {
              return {
                "item_code": item["item_code"],
                "item_name": item["item_name"],
                "qty": item["qty"],
                "mrp": item["mrp"],
                "price": item["price"],
                "tax": item["tax"],
                "discount": item["discount"],
                "cess": item["cess"] ?? 0,
              };
            }).toList(),
      };

      final response = await _api.put("/orders/${widget.ordNo}", body: payload);

      if (response.statusCode == 200) {
        if (!mounted) return;
        setState(() => _isEditMode = false);
        await _fetchOrderDetails();
        _showTopSnack("Order updated successfully");
      } else {
        _showTopSnack("Failed to update order");
      }
    } catch (e) {
      _showTopSnack("Error: $e");
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteOrder() async {
    try {
      final response = await _api.delete("/orders/${widget.ordNo}");

      if (response.statusCode == 200) {
        if (!mounted) return;
        Navigator.pop(context, {
          "deleted": true,
          "message": "Order deleted successfully",
        });
      } else if (response.statusCode == 401) {
        return; // ApiClient sends to login
      } else {
        if (kDebugMode) debugPrint("error when deleting : ${response.body}");
        _showTopSnack(
          ApiClient.messageOf(response) ?? "Failed to delete order",
        );
      }
    } on ApiException {
      _showTopSnack(kCantReachServer);
    } catch (e) {
      if (kDebugMode) debugPrint("error when deleting : $e");
      _showTopSnack("Error: $e");
    }
  }

  // Kept for the in-page edit mode (editing now opens EditOrderPage).
  // ignore: unused_element
  Future<void> _confirmSaveEdits() async {
    if (_editableItems.isEmpty) {
      _showTopSnack("Add at least one item before saving", isError: true);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text("Save changes?"),
            content: const Text(
              "This will update the order and all its items.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text("Save"),
              ),
            ],
          ),
    );

    if (ok == true) {
      await _saveOrderEdits();
    }
  }

  Future<void> _confirmDeleteOrder() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text("Delete order?"),
            content: const Text(
              "This will permanently remove the order and all items.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.dangerText),
                onPressed: () => Navigator.pop(context, true),
                child: const Text("Delete"),
              ),
            ],
          ),
    );

    if (ok == true) {
      await _deleteOrder();
    }
  }

  void _addNewItem() {
    setState(() {
      _editableItems.add({
        "line_no": _editableItems.length + 1,
        "item_code": "",
        "item_name": "",
        "qty": 1,
        "mrp": 0,
        "price": 0,
        "tax": 0,
        "discount": 0,
        "cess": 0,
        "total": 0,
      });
    });
  }

  void _removeItemAt(int index) {
    setState(() {
      _editableItems.removeAt(index);
      for (int i = 0; i < _editableItems.length; i++) {
        _editableItems[i]["line_no"] = i + 1;
      }
    });
  }

  Future<void> _fetchOrderDetails() async {
    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      final response = await _api.get("/orders/${widget.ordNo}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _orderData = data;
          _editableItems = List<Map<String, dynamic>>.from(
            ((data["items"] as List?) ?? const []).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          _isLoading = false;
        });
      } else if (response.statusCode == 401) {
        return; // ApiClient sends to login
      } else {
        setState(() {
          _errorMessage = "Failed to load order details";
          _isLoading = false;
        });
      }
    } on ApiException {
      if (!mounted) return;
      setState(() {
        _errorMessage = kCantReachServer;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = "Error: $e";
        _isLoading = false;
      });
    }
  }


  String _statusText(String status) {
    if (status.toUpperCase() == "BILLED" || status == "Y") return "Billed";
    if (status.toUpperCase() == "PENDING" || status == "N") return "Pending";
    if (status.toUpperCase() == "CANCELLED" || status == "C") return "Cancelled";
    return status;
  }

  BadgeTone _statusTone(String status) {
    if (status.toUpperCase() == "BILLED" || status == "Y") return BadgeTone.teal;
    if (status.toUpperCase() == "PENDING" || status == "N") return BadgeTone.teal;
    if (status.toUpperCase() == "CANCELLED" || status == "C") return BadgeTone.danger;
    return BadgeTone.neutral;
  }

  /// A rupee value from the response: a number goes through [AmountText]
  /// (₹1.50); missing is ₹0.00 for summary fields, "—" when [dashIfMissing];
  /// a non-numeric value is shown as it came ("₹abc").
  Widget _money(
    Object? value, {
    bool dashIfMissing = false,
    double size = 14,
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.ink900,
  }) {
    final raw = value?.toString().trim() ?? '';
    if (raw.isEmpty && dashIfMissing) {
      return Text('—', style: AppType.title.copyWith(fontSize: size, color: color));
    }
    final n = num.tryParse(raw.isEmpty ? '0' : raw);
    if (n == null) {
      return Text('₹$raw', style: AppType.num(AppType.title.copyWith(fontSize: size, fontWeight: weight, color: color)));
    }
    return AmountText(n, size: size, weight: weight, color: color);
  }

  Widget _buildHeader() {
    final order = _orderData?["order"];
    final rawStatus = (order?["status"] ?? "").toString();
    final when = [order?["ord_date"], order?["ord_time"]]
        .map((v) => asText(v))
        .where((v) => v.isNotEmpty)
        .join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 0),
      child: Row(
        children: [
          SquareIconButton(
            icon: PhosphorIconsRegular.caretLeft,
            tooltip: 'Back',
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Order #${widget.ordNo}",
                  style: AppType.num(AppType.h2.copyWith(fontSize: 18)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (when.isNotEmpty)
                  Text(
                    when,
                    style: AppType.num(AppType.meta),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (_orderData != null && rawStatus.isNotEmpty) ...[
            const SizedBox(width: 8),
            StatusBadge(_statusText(rawStatus), tone: _statusTone(rawStatus)),
          ],
          if (!_isLoading) ...[
            const SizedBox(width: 8),
            SquareIconButton(
              icon: PhosphorIconsRegular.arrowClockwise,
              tooltip: 'Refresh',
              iconColor: AppColors.teal700,
              onPressed: _fetchOrderDetails,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(PhosphorIconsRegular.warningCircle, size: 56, color: AppColors.dangerText),
            const SizedBox(height: 16),
            Text(
              _errorMessage ?? "Something went wrong",
              textAlign: TextAlign.center,
              style: AppType.h3,
            ),
            const SizedBox(height: 20),
            AppButton(
              label: "Retry",
              icon: PhosphorIconsRegular.arrowClockwise,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.md,
              expand: false,
              onPressed: _fetchOrderDetails,
            ),
          ],
        ),
      ),
    );
  }

  /// Monogram, name, "area · phone" (missing parts hidden, never "N/A"),
  /// address when it adds something, customer code as a small tag.
  Widget? _buildCustomerCard() {
    final c = _orderData?["order"]?["customer"];
    if (c is! Map) return null;
    String clean(Object? v) => isBlankValue(v) ? '' : asText(v);
    final name = clean(c["name"]);
    final code = clean(c["code"]);
    final phone = clean(c["phone"]);
    final area = clean(c["area"]);
    final address = clean(c["address"]);
    if ([name, code, phone, area, address].every((v) => v.isEmpty)) return null;
    final meta = [if (area.isNotEmpty) area, if (phone.isNotEmpty) phone].join(' · ');
    final showAddress = address.isNotEmpty && address.toLowerCase() != area.toLowerCase();

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonogramTile(name.isEmpty ? '?' : name, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? '—' : name,
                  style: AppType.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(meta, style: AppType.num(AppType.meta), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
                if (showAddress) ...[
                  const SizedBox(height: 2),
                  Text(address, style: AppType.meta, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
          if (code.isNotEmpty) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: StatusBadge(code, tone: BadgeTone.neutral, square: true),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String text, {required Color bg, required Color fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: AppType.num(AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: fg)),
      ),
    );
  }

  /// One line as in cart review: tile, name, "qty × rate", discount and GST
  /// chips, line total.
  Widget _buildItemRow(Map<String, dynamic> item) {
    final itemName = item["item_name"]?.toString() ?? "Unknown Item";
    final qty = qtyText(item["qty"]);
    final price = formatRupees(asDouble(item["price"]));
    final tax = asDouble(item["tax"]);
    final discount = asDouble(item["discount"]);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          MonogramTile(itemName.trim().isEmpty ? '?' : itemName, size: 42, radius: 13),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  itemName,
                  style: AppType.title.copyWith(fontSize: 14),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text("$qty × $price", style: AppType.num(AppType.meta)),
                    if (discount > 0)
                      _chip("${qtyText(discount)}% OFF", bg: AppColors.teal100, fg: AppColors.teal800),
                    if (tax > 0)
                      _chip("GST ${qtyText(tax)}%", bg: AppColors.lineSoft, fg: AppColors.ink700),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (_isEditMode)
            IconButton(
              tooltip: "Remove",
              onPressed: () {
                final index = _editableItems.indexOf(item);
                if (index != -1) {
                  _removeItemAt(index);
                }
              },
              icon: const Icon(PhosphorIconsRegular.trash, color: AppColors.dangerText),
            )
          else
            _money(item["total"], size: 15, weight: FontWeight.w800),
        ],
      ),
    );
  }

  Widget _buildItems() {
    final n = _editableItems.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text("Items", style: AppType.title)),
            Text("$n ${n == 1 ? 'item' : 'items'}", style: AppType.num(AppType.meta)),
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          radius: 22,
          child: n == 0
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text("No items on this order", style: AppType.meta),
                )
              : Column(
                  children: [
                    for (var i = 0; i < n; i++) ...[
                      if (i > 0) const Divider(height: 1, thickness: 1, color: AppColors.lineSoft),
                      _buildItemRow(_editableItems[i]),
                    ],
                  ],
                ),
        ),
        if (_isEditMode) ...[
          const SizedBox(height: 12),
          AppButton(
            label: "Add New Item",
            icon: PhosphorIconsRegular.plus,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.md,
            onPressed: _addNewItem,
          ),
        ],
      ],
    );
  }

  Widget _summaryRow(String label, Widget value) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppType.body.copyWith(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 12),
          value,
        ],
      ),
    );
  }

  /// SUMMARY: the computed_summary fields (rupees, two decimals) and the
  /// order totals, dashed rule, Net amount big.
  Widget _buildSummaryCard(Map<String, dynamic> summary, Map totals) {
    final totalQty = summary["total_qty"]?.toString() ?? "0";
    final valueStyle = AppType.num(AppType.title.copyWith(fontSize: 14));

    return AppCard(
      padding: const EdgeInsets.all(18),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("SUMMARY", style: AppType.overline),
          _summaryRow("Total items", Text(totalQty, style: valueStyle)),
          _summaryRow("Subtotal", _money(summary["subtotal"])),
          // Rupee amounts from computed_summary, not percentages.
          _summaryRow("Tax", _money(summary["tax"])),
          _summaryRow("Discount", _money(summary["discount"], color: AppColors.teal700)),
          _summaryRow("Total amount", _money(totals["trx_total"], dashIfMissing: true)),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: _DashedRule(),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text("Net amount", style: AppType.title)),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: _money(
                    totals["trx_netamount"],
                    dashIfMissing: true,
                    size: 28,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    final editTip = _isBilled ? _lockedTooltip : "Edit";
    final deleteTip = _isBilled ? _lockedTooltip : "Delete";
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [BoxShadow(color: Color(0x1416201D), offset: Offset(0, -10), blurRadius: 30)],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 14, AppSpace.gutter, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isBilled) ...[
                Row(
                  children: [
                    const Icon(PhosphorIconsRegular.lockSimple, size: 16, color: AppColors.ink500),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_lockedTooltip, style: AppType.meta)),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: deleteTip,
                      child: AppButton(
                        key: const Key('order-delete'),
                        label: "Delete",
                        icon: PhosphorIconsRegular.trash,
                        variant: AppButtonVariant.destructive,
                        size: AppButtonSize.md,
                        semanticLabel: deleteTip,
                        onPressed: _isBilled ? null : _confirmDeleteOrder,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Tooltip(
                      message: editTip,
                      child: AppButton(
                        key: const Key('order-edit'),
                        label: "Edit order",
                        icon: PhosphorIconsRegular.pencilSimple,
                        size: AppButtonSize.md,
                        semanticLabel: editTip,
                        onPressed: _isBilled
                            ? null
                            : () async {
                                if (_orderData == null) return;

                                final updated = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EditOrderPage(
                                      ordNo: widget.ordNo,
                                      orderData: _orderData!,
                                    ),
                                  ),
                                );

                                if (updated == true) {
                                  _fetchOrderDetails();
                                }
                              },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final customerCard = _buildCustomerCard();
    return RefreshIndicator(
      onRefresh: _fetchOrderDetails,
      color: AppColors.teal700,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 16, AppSpace.gutter, 24),
        children: [
          if (customerCard != null) ...[customerCard, const SizedBox(height: 20)],
          _buildItems(),
          const SizedBox(height: 16),
          _buildSummaryCard(
            Map<String, dynamic>.from(
              (_orderData!["computed_summary"] as Map?) ?? const {},
            ),
            (_orderData!["order"]?["totals"] as Map?) ?? const {},
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      bottomNavigationBar: _isLoading ? null : _buildBottomBar(),
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: _isLoading
                      ? const ListLoading()
                      : _errorMessage != null
                          ? _buildErrorState()
                          : _buildContent(),
                ),
              ],
            ),
          ),
          if (_isSaving)
            Container(
              color: AppColors.surface.withValues(alpha: 0.75),
              child: const Center(
                child: CircularProgressIndicator(color: AppColors.teal700),
              ),
            ),
        ],
      ),
    );
  }
}

/// 1 px dashed hairline (6 on, 4 off) in the line colour.
class _DashedRule extends StatelessWidget {
  const _DashedRule();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter()),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 10) {
      final end = (x + 6).clamp(0, size.width).toDouble();
      canvas.drawLine(Offset(x, 0.5), Offset(end, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) => false;
}
