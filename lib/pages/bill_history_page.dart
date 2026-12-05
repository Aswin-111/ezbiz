// Bill history (GET /bill-reports) and reprint (GET /bills/:id).
// Bills are read-only: no edit or delete anywhere.
import 'dart:convert';

import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/pages/history_tab.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';

/// Status labels for reps (billing_mode_spec.md).
String billStatusLabel(Object? status) => switch (asText(status).toUpperCase()) {
      'N' => 'Saved',
      'Y' => 'In billing software',
      'C' => 'Cancelled',
      _ => asText(status),
    };

/// Payment mode badge text ("Cash", "UPI", "Credit"), or null when unknown.
String? _payModeLabel(Object? mode) => switch (asText(mode).toUpperCase()) {
      'CASH' => 'Cash',
      'UPI' => 'UPI',
      'CREDIT' => 'Credit',
      '' => null,
      _ => asText(mode),
    };

class BillHistoryPage extends StatefulWidget {
  const BillHistoryPage({super.key, this.api, this.sharer, this.embedded = false, this.from, this.to});
  final ApiClient? api;
  /// Shown inside the History tab: the tab draws the header and the dates.
  final bool embedded;
  /// Date range from the History tab (used when [embedded]); null = no limit.
  final DateTime? from;
  final DateTime? to;
  final PdfSharer? sharer;

  @override
  State<BillHistoryPage> createState() => _BillHistoryPageState();
}

class _BillHistoryPageState extends State<BillHistoryPage> {
  late final ApiClient _api = widget.api ?? ApiClient.shared;
  final List<Map<String, dynamic>> _bills = [];
  DateTime? _from;
  DateTime? _to;
  int _page = 1;
  int _totalPages = 1;
  bool _loading = true;
  String? _error;
  int _seq = 0;

  // Whole-range totals from the server (cancelled bills excluded there).
  Map<String, dynamic>? _subtotal;

  @override
  void initState() {
    super.initState();
    if (widget.embedded) {
      _from = widget.from;
      _to = widget.to;
    }
    _load(page: 1);
  }

  @override
  void didUpdateWidget(covariant BillHistoryPage old) {
    super.didUpdateWidget(old);
    if (widget.embedded && (widget.from != old.from || widget.to != old.to)) {
      _from = widget.from;
      _to = widget.to;
      _load(page: 1);
    }
  }

  String _fmt(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load({required int page}) async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      if (page == 1) {
        _bills.clear();
        _error = null;
        _subtotal = null;
      }
    });
    try {
      final res = await _api.get('/bill-reports', query: {
        'page': '$page',
        'limit': '20',
        if (_from != null) 'from': _fmt(_from!),
        if (_to != null) 'to': _fmt(_to!),
      });
      if (seq != _seq || !mounted) return;
      if (res.statusCode == 401) return;
      if (res.statusCode != 200) {
        setState(() => _error = ApiClient.messageOf(res) ?? 'Could not load bills (error ${res.statusCode}).');
        return;
      }
      final body = jsonDecode(res.body);
      final data = body is Map && body['data'] is List ? body['data'] as List : const [];
      final pagination = body is Map && body['pagination'] is Map ? body['pagination'] as Map : const {};
      setState(() {
        _bills.addAll(data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
        _page = asInt(pagination['page'], fallback: page);
        _totalPages = asInt(pagination['totalPages'], fallback: 1);
        if (body is Map && body['subtotal'] is Map) _subtotal = Map<String, dynamic>.from(body['subtotal'] as Map);
      });
    } on ApiException {
      if (seq == _seq && mounted) setState(() => _error = kCantReachServer);
    } catch (e) {
      if (seq == _seq && mounted) setState(() => _error = 'Could not load bills. Please try again.');
    } finally {
      if (seq == _seq && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> b) async {
    try {
      final res = await _api.get('/bills/${asText(b['_id'])}');
      if (!mounted || res.statusCode == 401) return;
      if (res.statusCode != 200) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiClient.messageOf(res) ?? 'Could not open the bill.')));
        return;
      }
      final body = jsonDecode(res.body);
      final bill = body is Map && body['bill'] is Map ? Map<String, dynamic>.from(body['bill'] as Map) : <String, dynamic>{};
      final items = body is Map && body['items'] is List ? body['items'] as List : const [];
      await Navigator.push(context, MaterialPageRoute(builder: (_) => BillViewPage(bill: bill, items: items, sharer: widget.sharer)));
    } on ApiException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(kCantReachServer)));
    }
  }

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() => from ? _from = picked : _to = picked);
    _load(page: 1);
  }

  Widget _dateFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
      child: Row(children: [
        AppChip(label: _from == null ? 'From' : 'From ${_fmt(_from!)}', selected: _from != null, onTap: () => _pick(true)),
        const SizedBox(width: 8),
        AppChip(label: _to == null ? 'To' : 'To ${_fmt(_to!)}', selected: _to != null, onTap: () => _pick(false)),
        if (_from != null || _to != null) ...[
          const SizedBox(width: 8),
          AppChip(
            label: 'Clear',
            onTap: () {
              setState(() => _from = _to = null);
              _load(page: 1);
            },
          ),
        ],
      ]),
    );
  }

  Widget _summary(Map<String, dynamic> s) {
    final count = asInt(s['count']);
    return HistorySummaryCard(
      countLabel: '$count ${count == 1 ? 'bill' : 'bills'}',
      mainLabel: 'Bill total',
      mainAmount: asDouble(s['trx_total']),
      secondLabel: 'Received',
      secondAmount: asDouble(s['amount_received']),
    );
  }

  Widget _row(int i) {
    final b = _bills[i];
    final customer = b['customer'] is Map ? b['customer'] as Map : const {};
    final status = asText(b['status']).toUpperCase();
    final cancelled = status == 'C';
    final date = asText(b['bill_date']);
    final newDay = i == 0 || asText(_bills[i - 1]['bill_date']) != date;
    final time = historyTime(b['bill_time']);
    final meta = [
      if (asText(customer['name']).trim().isNotEmpty) asText(customer['name']).trim(),
      if (time.isNotEmpty) time,
    ].join(' · ');
    final pay = cancelled ? null : _payModeLabel(b['pay_mode']);
    return HistoryListRow(
      title: asText(b['bill_no'], fallback: '—'),
      meta: meta,
      amount: asDouble(b['trx_total']),
      cancelled: cancelled,
      dayHeader: newDay ? historyDayLabel(date) : null,
      badges: [
        StatusBadge(
          billStatusLabel(b['status']),
          tone: switch (status) { 'N' => BadgeTone.teal, 'C' => BadgeTone.danger, _ => BadgeTone.neutral },
        ),
        if (pay != null)
          StatusBadge(pay, tone: switch (pay) { 'Cash' => BadgeTone.teal, 'UPI' => BadgeTone.info, 'Credit' => BadgeTone.amber, _ => BadgeTone.neutral }),
      ],
      onTap: () => _open(b),
    );
  }

  Widget _list(double bottomInset) {
    if (_bills.isEmpty && _loading) {
      return const Padding(padding: EdgeInsets.only(top: 16), child: SkeletonList(count: 5, rowHeight: 72));
    }
    if (_bills.isEmpty) {
      return HistoryEmpty(
        title: _error ?? 'No bills yet',
        body: _error != null
            ? 'Your bills are safe; only the list failed to load. Pull down to try again.'
            : (_from != null || _to != null)
                ? 'No bills in these dates. Try other dates.'
                : 'Bills you save will show here.',
        error: _error != null,
        bottomPadding: bottomInset,
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(top: 4, bottom: 12 + bottomInset),
      itemCount: _bills.length + 1,
      itemBuilder: (context, i) {
        if (i == _bills.length) {
          if (_loading) return const HistoryListFooter(loading: true);
          if (_page < _totalPages) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(child: AppChip(label: 'Load more', onTap: () => _load(page: _page + 1))),
            );
          }
          return const HistoryListFooter();
        }
        return _row(i);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final s = _subtotal;
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: AppColors.ground,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              title: Text('Bills', style: AppType.h2),
            ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!widget.embedded) _dateFilters(),
        if (s != null) _summary(s),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(page: 1),
            color: AppColors.teal700,
            child: _list(bottomInset),
          ),
        ),
      ]),
    );
  }
}
