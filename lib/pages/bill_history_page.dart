// Bill history (GET /bill-reports) and reprint (GET /bills/:id).
// Bills are read-only: no edit or delete anywhere.
import 'dart:convert';

import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:flutter/material.dart';

/// Status labels for reps (billing_mode_spec.md).
String billStatusLabel(Object? status) => switch (asText(status).toUpperCase()) {
      'N' => 'Saved',
      'Y' => 'In billing software',
      'C' => 'Cancelled',
      _ => asText(status),
    };

class BillHistoryPage extends StatefulWidget {
  const BillHistoryPage({super.key, this.api, this.sharer, this.embedded = false});
  final ApiClient? api;
  /// Shown inside the History tab: the tab draws the header.
  final bool embedded;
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

  @override
  void initState() {
    super.initState();
    _load(page: 1);
  }

  String _fmt(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load({required int page}) async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      if (page == 1) {
        _bills.clear();
        _error = null;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded ? null : AppBar(title: const Text('Bills')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(spacing: 8, children: [
            OutlinedButton(onPressed: () => _pick(true), child: Text(_from == null ? 'From' : 'From ${_fmt(_from!)}')),
            OutlinedButton(onPressed: () => _pick(false), child: Text(_to == null ? 'To' : 'To ${_fmt(_to!)}')),
            if (_from != null || _to != null)
              TextButton(
                onPressed: () {
                  setState(() => _from = _to = null);
                  _load(page: 1);
                },
                child: const Text('Clear'),
              ),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(page: 1),
            child: _bills.isEmpty && !_loading
                ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                    const SizedBox(height: 80),
                    Center(child: Text(_error ?? 'No bills yet', textAlign: TextAlign.center)),
                  ])
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _bills.length + 1,
                    itemBuilder: (context, i) {
                      if (i == _bills.length) {
                        if (_loading) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                        if (_page < _totalPages) {
                          return TextButton(onPressed: () => _load(page: _page + 1), child: const Text('Load more'));
                        }
                        return const SizedBox(height: 24);
                      }
                      final b = _bills[i];
                      final customer = b['customer'] is Map ? b['customer'] as Map : const {};
                      final cancelled = asText(b['status']).toUpperCase() == 'C';
                      return ListTile(
                        title: Text(asText(b['bill_no'], fallback: '—')),
                        subtitle: Text('${asText(b['bill_date'])}  ${asText(customer['name'])}'),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('₹${asDouble(b['trx_total']).toStringAsFixed(2)}',
                                style: TextStyle(fontWeight: FontWeight.bold, decoration: cancelled ? TextDecoration.lineThrough : null)),
                            Text(billStatusLabel(b['status']),
                                style: TextStyle(fontSize: 12, color: cancelled ? Colors.red : Colors.black54)),
                          ],
                        ),
                        onTap: () => _open(b),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}
