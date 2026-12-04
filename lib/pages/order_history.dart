// Order history (GET /order-reports): status chips, whole-range summary,
// rows grouped by day, infinite paging. Inside the History tab the tab's
// date pill sets from/to; on its own it keeps the From / To pickers.
import 'dart:async';
import 'dart:convert';
import 'package:ezbiz/pages/history_tab.dart';
import 'package:ezbiz/pages/order_detail.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ezbiz/helper/helper.dart';
import 'package:ezbiz/helper/responsive_page_size_mixin.dart';
import 'package:ezbiz/Consts/consts.dart';

class OrderHistoryPage extends StatefulWidget {
  const OrderHistoryPage({super.key, this.embedded = false, this.from, this.to});

  /// Shown inside the History tab: the tab draws the header and the dates.
  final bool embedded;

  /// Date range from the History tab (used when [embedded]); null = no limit.
  final DateTime? from;
  final DateTime? to;

  @override
  State<OrderHistoryPage> createState() => _OrderHistoryPageState();
}

class _OrderHistoryPageState extends State<OrderHistoryPage>
    with WidgetsBindingObserver, ResponsivePageSizeMixin<OrderHistoryPage> {
  @override
  double get pageCardHeight => 135;
  @override
  double get pageOverhead => 240;
  @override
  int get pageLimitMin => 5;
  @override
  int get pageLimitMax => 20;

  // Filters
  DateTime? _fromDate;
  DateTime? _toDate;
  String _status = "ALL"; // ALL | N | Y

  // Data
  List<Map<String, dynamic>> _orders = [];

  // Pagination
  int _page = 1;
  int _limit = 10;
  int _total = 0;
  int _totalPages = 1;
  bool _hasMore = true;

  // Subtotal
  double _subtotalTrxTotal = 0;
  double _subtotalTrxNet = 0;
  int _subtotalCount = 0;

  // Loading
  bool _isInitialLoading = true;
  bool _isPageLoading = false;

  // Scroll
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.embedded) {
      _fromDate = widget.from;
      _toDate = widget.to;
    }

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        _fetchNextPage();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _limit = computeInitialLimit();
      attachResponsivePageSize();
      _refresh();
    });
  }

  @override
  void didUpdateWidget(covariant OrderHistoryPage old) {
    super.didUpdateWidget(old);
    if (widget.embedded && (widget.from != old.from || widget.to != old.to)) {
      _fromDate = widget.from;
      _toDate = widget.to;
      _refresh();
    }
  }

  @override
  void onPageLimitChanged(int newLimit) {
    if (!mounted) return;
    setState(() => _limit = newLimit);
    _refresh();
  }

  @override
  void dispose() {
    detachResponsivePageSize();
    _scrollController.dispose();
    super.dispose();
  }

  /// Rows are shorter than they used to be, so a page may not fill the
  /// screen and no scroll ever reaches the end: apply the same "within
  /// 200 px of the end" rule once the frame is laid out.
  void _fillViewportSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loadError != null || !_scrollController.hasClients) return;
      final p = _scrollController.position;
      if (p.pixels >= p.maxScrollExtent - 200) _fetchNextPage();
    });
  }

  // -------- Helpers --------
  String _fmt(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return "${d.year}-$mm-$dd";
  }

  Uri _buildUri({required int page}) {
    final qp = <String, String>{
      "page": page.toString(),
      "limit": _limit.toString(),
    };

    if (_fromDate != null) qp["from"] = _fmt(_fromDate!);
    if (_toDate != null) qp["to"] = _fmt(_toDate!);

    if (_status == "N" || _status == "Y" || _status == "C") {
      qp["status"] = _status;
    }

    return Uri.parse("$baseUrl/order-reports").replace(queryParameters: qp);
  }

  // -------- Fetch --------
  // Every page-1 request gets a number; responses for an older request
  // (refresh or filter change while a page was loading) are dropped.
  int _requestSeq = 0;
  String? _loadError;

  Future<void> _refresh() async {
    setState(() {
      _isInitialLoading = true;
      _isPageLoading = false;
      _loadError = null;

      _orders = [];
      _page = 1;
      _total = 0;
      _totalPages = 1;
      _hasMore = true;

      _subtotalTrxTotal = 0;
      _subtotalTrxNet = 0;
      _subtotalCount = 0;
    });

    await _fetchPage(page: 1);

    if (mounted) {
      setState(() => _isInitialLoading = false);
      _fillViewportSoon();
    }
  }

  Future<void> _fetchNextPage() async {
    if (_isInitialLoading || _isPageLoading || !_hasMore) return;
    if (_page >= _totalPages) {
      setState(() => _hasMore = false);
      return;
    }
    await _fetchPage(page: _page + 1);
    if (mounted) _fillViewportSoon();
  }

  Future<void> _fetchPage({required int page}) async {
    final seq = page == 1 ? ++_requestSeq : _requestSeq;
    bool stale() => !mounted || seq != _requestSeq;
    try {
      setState(() => _isPageLoading = true);

      final headers = await authHeaders();
      final uri = _buildUri(page: page);

      final res = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
      if (stale()) return;

      if (res.statusCode == 200) {
        final Map<String, dynamic> jsonData = jsonDecode(res.body);
        if (kDebugMode) print("Data from orders $jsonData");
        final pagination =
            (jsonData["pagination"] as Map?)?.cast<String, dynamic>() ?? {};
        final subtotal =
            (jsonData["subtotal"] as Map?)?.cast<String, dynamic>() ?? {};

        final List<dynamic> data = (jsonData["data"] as List?) ?? [];

        final List<Map<String, dynamic>> newOrders =
            data.map((e) => Map<String, dynamic>.from(e as Map)).toList();

        setState(() {
          _page = asInt(pagination["page"], fallback: page);
          _total = asInt(pagination["total"], fallback: _total);
          _totalPages = asInt(pagination["totalPages"], fallback: _totalPages);

          _subtotalTrxTotal = asDouble(subtotal["trx_total"]);
          _subtotalTrxNet = asDouble(subtotal["trx_netamount"]);
          _subtotalCount = asInt(subtotal["count"]);

          _orders = [..._orders, ...newOrders];
          _loadError = null;

          _hasMore = _page < _totalPages;
        });
      } else if (res.statusCode == 401) {
        clearAuthAndNavigateToLogin();
        return;
      } else {
        setState(() => _loadError = 'Could not load orders (error ${res.statusCode}). Pull down to try again.');
      }
    } catch (e) {
      if (!stale()) {
        setState(() => _loadError = e is TimeoutException
            ? "Can't reach the server. Pull down to try again."
            : 'Could not load orders. Pull down to try again.');
      }
    } finally {
      if (!stale()) setState(() => _isPageLoading = false);
    }
  }

  // -------- UI actions --------
  Future<DateTime?> _pickDate({required DateTime initial, required DateTime first}) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: AppColors.teal700, onPrimary: Colors.white),
        ),
        child: child!,
      ),
    );
  }

  Future<void> _pickFromDate() async {
    final picked = await _pickDate(initial: _fromDate ?? DateTime.now(), first: DateTime(2000));
    if (picked == null) return;

    setState(() {
      _fromDate = picked;
      if (_toDate != null && _toDate!.isBefore(picked)) {
        _toDate = null;
      }
    });

    await _refresh();
  }

  Future<void> _pickToDate() async {
    final picked = await _pickDate(
      initial: _toDate ?? _fromDate ?? DateTime.now(),
      first: _fromDate ?? DateTime(2000),
    );
    if (picked == null) return;

    setState(() => _toDate = picked);
    await _refresh();
  }

  Future<void> _clearDates() async {
    setState(() {
      _fromDate = null;
      _toDate = null;
    });
    await _refresh();
  }

  Future<void> _setStatus(String v) async {
    setState(() => _status = v);
    await _refresh();
  }

  Future<void> _openOrder(String ordNo) async {
    final deletedOrUpdated = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OrderDetailPage(ordNo: int.tryParse(ordNo) ?? 0),
      ),
    );

    if (deletedOrUpdated == true) {
      await _refresh();
    }
  }

  // -------- Widgets --------
  static String _statusText(String s) {
    if (s == "Y") return "Billed";
    if (s == "N") return "Pending";
    if (s == "C") return "Cancelled";
    return s;
  }

  Widget _filters() {
    Widget gap() => const SizedBox(width: 8);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Row(children: [
            AppChip(label: "All", selected: _status == "ALL", onTap: () => _setStatus("ALL")),
            gap(),
            AppChip(label: "Pending", selected: _status == "N", onTap: () => _setStatus("N")),
            gap(),
            AppChip(label: "Billed", selected: _status == "Y", onTap: () => _setStatus("Y")),
            gap(),
            AppChip(label: "Cancelled", selected: _status == "C", onTap: () => _setStatus("C")),
          ]),
        ),
        if (!widget.embedded) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Row(children: [
              AppChip(
                label: _fromDate == null ? "From date" : "From ${_fmt(_fromDate!)}",
                selected: _fromDate != null,
                onTap: _pickFromDate,
              ),
              gap(),
              AppChip(
                label: _toDate == null ? "To date" : "To ${_fmt(_toDate!)}",
                selected: _toDate != null,
                onTap: _pickToDate,
              ),
              if (_fromDate != null || _toDate != null) ...[
                gap(),
                AppChip(label: "Clear dates", onTap: _clearDates),
              ],
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _summary() {
    return HistorySummaryCard(
      countLabel: '$_subtotalCount ${_subtotalCount == 1 ? 'order' : 'orders'}',
      mainLabel: 'Net amount',
      mainAmount: _subtotalTrxNet,
      secondLabel: 'Total amount',
      secondAmount: _subtotalTrxTotal,
    );
  }

  Widget _orderRow(int index) {
    final o = _orders[index];
    final ordNo = o["ord_no"]?.toString() ?? "-";
    final ordDate = o["ord_date"]?.toString() ?? "";
    final status = o["status_flag"]?.toString() ?? "-";
    final custName = (o["cust_name"] ?? "").toString().trim();
    final net = asDouble(o["trx_netamount"], fallback: double.nan);
    final time = historyTime(o["ord_time"]);
    final newDay = index == 0 || (_orders[index - 1]["ord_date"]?.toString() ?? "") != ordDate;
    final meta = [
      if (custName.isNotEmpty && custName != "-") custName,
      if (time.isNotEmpty) time,
    ].join(" · ");

    return HistoryListRow(
      title: "Order #$ordNo",
      meta: meta,
      amount: net.isNaN ? null : net,
      cancelled: status == "C",
      badges: [StatusBadge.forStatus(_statusText(status))],
      dayHeader: newDay ? historyDayLabel(ordDate) : null,
      onTap: () => _openOrder(ordNo),
    );
  }

  Widget _list(double bottomInset) {
    if (_isInitialLoading) {
      return const Padding(padding: EdgeInsets.only(top: 16), child: SkeletonList(count: 5, rowHeight: 72));
    }
    if (_orders.isEmpty) {
      return HistoryEmpty(
        title: _loadError ?? "No matching orders",
        body: _loadError != null
            ? "Your orders are safe; only the list failed to load"
            : widget.embedded
                ? "Change the status or dates to see results"
                : "Change the status or date filters to see results",
        error: _loadError != null,
        bottomPadding: bottomInset,
      );
    }
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(top: 4, bottom: 12 + bottomInset),
      itemCount: _orders.length + 1,
      itemBuilder: (context, index) {
        if (index == _orders.length) {
          return HistoryListFooter(
            loading: _isPageLoading,
            text: !_hasMore ? "No more orders · $_total in all" : null,
          );
        }
        return _orderRow(index);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final showSummary = !_isInitialLoading && (_loadError == null || _orders.isNotEmpty);
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: AppColors.ground,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back, color: AppColors.ink900),
                onPressed: () => Navigator.pop(context),
              ),
              title: Text("Order History", style: AppType.h2),
              actions: [
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh, color: AppColors.teal700),
                ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: AppColors.teal700,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _filters(),
            if (showSummary) _summary(),
            Expanded(child: _list(bottomInset)),
          ],
        ),
      ),
    );
  }
}
