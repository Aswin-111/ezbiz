// GET /insights (design_spec.md §7): server-side totals, daily series, last
// 6 months, top items and payment mix for an IST date range. Amounts are
// integer paise. Older servers don't have the route (404): callers get null
// and fall back to what they did before.
import 'dart:async';
import 'dart:convert';

import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/ui/date_range.dart';
import 'package:intl/intl.dart';

int _paise(Object? v) => asDouble(v).round();

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

DateTime? _date(String s) {
  try {
    return s.isEmpty ? null : DateFormat('yyyy-MM-dd').parseStrict(s);
  } catch (_) {
    return null;
  }
}

/// `range` / `previous`: inclusive IST dates as sent (yyyy-MM-dd).
class InsightsPeriod {
  const InsightsPeriod({this.from = '', this.to = '', this.days = 0});

  factory InsightsPeriod.fromJson(Object? json) {
    final m = _map(json);
    return InsightsPeriod(from: asText(m['from']), to: asText(m['to']), days: asInt(m['days']));
  }

  final String from;
  final String to;
  final int days;

  DateTime? get fromDate => _date(from);
  DateTime? get toDate => _date(to);
}

/// `totals` / `previous_totals`.
class InsightsTotals {
  const InsightsTotals({
    this.salesPaise = 0,
    this.ordersPaise = 0,
    this.ordersCount = 0,
    this.billsPaise = 0,
    this.billsCount = 0,
    this.collectedPaise = 0,
    this.avgBillPaise = 0,
  });

  factory InsightsTotals.fromJson(Object? json) {
    final m = _map(json);
    final orders = _paise(m['orders_paise']);
    final bills = _paise(m['bills_paise']);
    final billsCount = asInt(m['bills_count']);
    return InsightsTotals(
      salesPaise: m.containsKey('sales_paise') ? _paise(m['sales_paise']) : orders + bills,
      ordersPaise: orders,
      ordersCount: asInt(m['orders_count']),
      billsPaise: bills,
      billsCount: billsCount,
      collectedPaise: _paise(m['collected_paise']),
      avgBillPaise: m.containsKey('avg_bill_paise') ? _paise(m['avg_bill_paise']) : (billsCount == 0 ? 0 : (bills / billsCount).round()),
    );
  }

  static const zero = InsightsTotals();

  final int salesPaise;
  final int ordersPaise;
  final int ordersCount;
  final int billsPaise;
  final int billsCount;
  final int collectedPaise;
  final int avgBillPaise;

  bool get isZero => salesPaise == 0 && ordersPaise == 0 && ordersCount == 0 && billsPaise == 0 && billsCount == 0 && collectedPaise == 0;
}

/// One entry of `daily` / `previous_daily`.
class InsightsDay {
  const InsightsDay({required this.date, this.salesPaise = 0, this.ordersPaise = 0, this.billsPaise = 0, this.ordersCount = 0, this.billsCount = 0, this.collectedPaise = 0});

  factory InsightsDay.fromJson(Map<String, dynamic> m) {
    final orders = _paise(m['orders_paise']);
    final bills = _paise(m['bills_paise']);
    return InsightsDay(
      date: asText(m['date']),
      salesPaise: m.containsKey('sales_paise') ? _paise(m['sales_paise']) : orders + bills,
      ordersPaise: orders,
      billsPaise: bills,
      ordersCount: asInt(m['orders_count']),
      billsCount: asInt(m['bills_count']),
      collectedPaise: _paise(m['collected_paise']),
    );
  }

  /// yyyy-MM-dd (IST calendar date).
  final String date;
  final int salesPaise;
  final int ordersPaise;
  final int billsPaise;
  final int ordersCount;
  final int billsCount;
  final int collectedPaise;

  DateTime? get day => _date(date);
}

/// One entry of `months` ("2026-07").
class InsightsMonth {
  const InsightsMonth({required this.month, this.salesPaise = 0, this.ordersPaise = 0, this.billsPaise = 0, this.mtd = false});

  factory InsightsMonth.fromJson(Map<String, dynamic> m) {
    final orders = _paise(m['orders_paise']);
    final bills = _paise(m['bills_paise']);
    return InsightsMonth(
      month: asText(m['month']),
      salesPaise: m.containsKey('sales_paise') ? _paise(m['sales_paise']) : orders + bills,
      ordersPaise: orders,
      billsPaise: bills,
      mtd: m['mtd'] == true || asText(m['mtd']).toLowerCase() == 'true',
    );
  }

  final String month;
  final int salesPaise;
  final int ordersPaise;
  final int billsPaise;
  final bool mtd;

  /// First day of the month, or null when [month] is not "yyyy-MM".
  DateTime? get start {
    final p = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(month);
    if (p == null) return null;
    final m = int.parse(p.group(2)!);
    return m < 1 || m > 12 ? null : DateTime(int.parse(p.group(1)!), m);
  }
}

/// One entry of `top_items`.
class InsightsItem {
  const InsightsItem({this.itemCode = '', this.itemName = '', this.valuePaise = 0, this.qty = 0});

  factory InsightsItem.fromJson(Map<String, dynamic> m) => InsightsItem(
        itemCode: asText(m['item_code']),
        itemName: asText(m['item_name']),
        valuePaise: _paise(m['value_paise']),
        qty: asDouble(m['qty']),
      );

  final String itemCode;
  final String itemName;
  final int valuePaise;
  final double qty;

  /// The name, or the code when the name is missing.
  String get label => itemName.isNotEmpty ? itemName : itemCode;
}

/// `payment_mix` (bills in the range).
class PaymentMix {
  const PaymentMix({this.cashPaise = 0, this.upiPaise = 0, this.creditPaise = 0, this.cashCount = 0, this.upiCount = 0, this.creditCount = 0});

  factory PaymentMix.fromJson(Object? json) {
    final m = _map(json);
    return PaymentMix(
      cashPaise: _paise(m['cash_paise']),
      upiPaise: _paise(m['upi_paise']),
      creditPaise: _paise(m['credit_paise']),
      cashCount: asInt(m['cash_count']),
      upiCount: asInt(m['upi_count']),
      creditCount: asInt(m['credit_count']),
    );
  }

  final int cashPaise;
  final int upiPaise;
  final int creditPaise;
  final int cashCount;
  final int upiCount;
  final int creditCount;
}

/// The whole `GET /insights` response. Missing fields read as zero / empty.
class Insights {
  const Insights({
    this.range = const InsightsPeriod(),
    this.previous = const InsightsPeriod(),
    this.totals = InsightsTotals.zero,
    this.previousTotals = InsightsTotals.zero,
    this.daily = const [],
    this.previousDaily = const [],
    this.months = const [],
    this.topItems = const [],
    this.paymentMix = const PaymentMix(),
  });

  factory Insights.fromJson(Object? json) {
    final m = _map(json);
    return Insights(
      range: InsightsPeriod.fromJson(m['range']),
      previous: InsightsPeriod.fromJson(m['previous']),
      totals: InsightsTotals.fromJson(m['totals']),
      previousTotals: InsightsTotals.fromJson(m['previous_totals']),
      daily: _list(m['daily']).map(InsightsDay.fromJson).toList(),
      previousDaily: _list(m['previous_daily']).map(InsightsDay.fromJson).toList(),
      months: _list(m['months']).map(InsightsMonth.fromJson).toList(),
      topItems: _list(m['top_items']).map(InsightsItem.fromJson).toList(),
      paymentMix: PaymentMix.fromJson(m['payment_mix']),
    );
  }

  final InsightsPeriod range;
  final InsightsPeriod previous;
  final InsightsTotals totals;
  final InsightsTotals previousTotals;
  final List<InsightsDay> daily;
  final List<InsightsDay> previousDaily;
  final List<InsightsMonth> months;
  final List<InsightsItem> topItems;
  final PaymentMix paymentMix;

  /// No orders or bills at all in the range.
  bool get isEmpty => totals.isZero;
}

/// `from` / `to` query values of [range] (IST calendar dates, inclusive).
Map<String, String> insightsQuery(DateRange range) {
  final f = DateFormat('yyyy-MM-dd');
  return {'from': f.format(range.from), 'to': f.format(range.to)};
}

/// Fetches `/insights` for [range]. Returns null on 404 (older server), any
/// other non-200 status, a body that isn't the insights shape, a timeout or a
/// network error. Never throws.
Future<Insights?> fetchInsights(ApiClient api, {required DateRange range, Duration timeout = const Duration(seconds: 20)}) async {
  try {
    final res = await api.get('/insights', query: insightsQuery(range)).timeout(timeout);
    if (res.statusCode != 200) return null;
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map || (body['totals'] is! Map && body['daily'] is! List)) return null;
    return Insights.fromJson(body);
  } catch (_) {
    return null;
  }
}
