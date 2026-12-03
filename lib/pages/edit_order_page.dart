// lib/pages/user_details_page.dart
import 'dart:async';
import 'dart:convert';

import 'package:ezbiz/DetailWidgets/cart_item_card.dart';
import 'package:ezbiz/DetailWidgets/checkout_bar.dart';
import 'package:ezbiz/DetailWidgets/customer_bar.dart';
import 'package:ezbiz/DetailWidgets/customer_info_card.dart';
import 'package:ezbiz/DetailWidgets/item_searchbar.dart';
import 'package:ezbiz/DetailWidgets/shop_item.dart';
import 'package:ezbiz/helper/cart_formulas.dart';
import 'package:ezbiz/helper/money.dart';
import 'package:ezbiz/helper/responsive_page_size_mixin.dart';
import 'package:ezbiz/models/shop_details_response.dart';
import 'package:ezbiz/services/api_client.dart';
import 'package:ezbiz/widgets/list_loading.dart';
import 'package:flutter/foundation.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kEditSaveNetworkError =
    "Can't reach the server. Check your connection and tap Save again — your changes are still here.";
const kEditSaveGenericError =
    'Something went wrong saving the order — your changes are still here.';

/// Only a timeout / network failure is reported as a connectivity problem;
/// anything else (e.g. a bug building the payload) gets a generic message.
@visibleForTesting
String editSaveErrorMessage(Object error) =>
    error is ApiException ? kEditSaveNetworkError : kEditSaveGenericError;

class EditOrderPage extends StatefulWidget {
  final int ordNo;
  final Map<String, dynamic> orderData;

  /// Optional for tests; defaults to [ApiClient.shared].
  final ApiClient? api;

  const EditOrderPage({
    super.key,
    required this.ordNo,
    required this.orderData,
    this.api,
  });

  @override
  State<EditOrderPage> createState() => _EditOrderPageState();
}

class _EditOrderPageState extends State<EditOrderPage>
    with WidgetsBindingObserver, ResponsivePageSizeMixin<EditOrderPage> {
  late final ApiClient _api = widget.api ?? ApiClient.shared;

  @override
  double get pageCardHeight => 104;
  @override
  double get pageOverhead => 256;

  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  // Tall keyboards: the customer card collapses to a bar while searching.
  final _searchFocus = FocusNode();
  bool _customerExpanded = false;
  final _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _userDetails = [];
  List<Map<String, dynamic>> _filteredDetails = [];
  final List<Map<String, dynamic>> _addedItems = [];

  // Pagination state — _limit is computed from screen height after first frame
  int _page = 1;
  int _limit = 12;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  bool _isLoading = true;
  bool _showShopDetails = false;
  bool _isItemAlreadyAdded(Map<String, dynamic> item) {
    return _addedItems.any((e) => e['item_code'] == item['item_code']);
  }

  Future<void> _confirmSaveOrder() async {
    if (_addedItems.isEmpty) {
      _showErrorSnackBar('Add at least one item before saving');
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Save changes?'),
            content: const Text(
              'This will update the order and all its items.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save'),
              ),
            ],
          ),
    );

    if (ok == true) {
      await _updateOrder();
    }
  }

  Future<void> _updateOrder() async {
    setState(() => _isLoading = true);

    try {
      final payload = {
        "ord_date": widget.orderData["order"]["ord_date"],
        "ord_time": widget.orderData["order"]["ord_time"],
        "customer": {
          "code": _customer["code"],
          "name": _customer["name"],
          "phone": _customer["phone"],
          "address": _customer["address"],
          "area": _customer["area"],
        },
        "items":
            _addedItems.map((item) {
              return {
                "item_code": item["item_code"],
                "item_name": item["item_name"],
                "qty": item["qty"],
                "mrp": item["item_mrp"] ?? item["mrp"] ?? 0,
                "price":
                    item["item_price"] ??
                    item["item_price1"] ??
                    item["price"] ??
                    0,
                "tax": item["item_tax"] ?? item["tax"] ?? 0,
                "discount": item["item_disc"] ?? item["discount"] ?? 0,
                "cess": item["item_cess"] ?? item["cess"] ?? 0,
                "free": item["free"] ?? 0,
                "offer": item["offer"] ?? "",
                "item_uom": item["item_uom"] ?? "",
                "hsn_code": item["hsn_code"] ?? "",
              };
            }).toList(),
      };

      final response = await _api.put('/orders/${widget.ordNo}', body: payload);

      if (response.statusCode == 200) {
        final saved = _serverTotal(response.body);
        _showSuccessSnackBar(
          saved == null
              ? 'Order updated successfully!'
              : 'Order updated. Total ₹${saved.toStringAsFixed(2)}',
        );
        if (!mounted) return;
        Navigator.pop(context, true);
      } else if (response.statusCode == 401) {
        // ApiClient already cleared auth and is navigating to login.
      } else {
        // 400 (validation), 409 (already billed / being edited), 5xx:
        // show the server's message and keep the edits on screen.
        _showErrorSnackBar(_serverMessage(response.body) ??
            'Could not save the order (error ${response.statusCode}). Your changes are still here.');
      }
    } catch (e, st) {
      if (kDebugMode && e is! ApiException) {
        debugPrint('EditOrderPage save failed: $e $st');
      }
      _showErrorSnackBar(editSaveErrorMessage(e));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  double? _serverTotal(String body) {
    try {
      final decoded = jsonDecode(body);
      final order = decoded is Map ? decoded['order'] : null;
      final total = order is Map ? order['trx_total'] : null;
      return total is num ? total.toDouble() : null;
    } catch (_) {
      return null;
    }
  }

  String? _serverMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final m = decoded['message'] ?? decoded['msg'];
        if (m is String && m.trim().isNotEmpty) return m;
      }
    } catch (_) {}
    return null;
  }

  Map<String, dynamic> get _customer {
    final raw = widget.orderData["order"]?["customer"];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  final NumberFormat _moneyFormat = NumberFormat('#,##0.##');

  int _asInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is num) return value.toInt();

    final text = value.toString().trim();
    final asInt = int.tryParse(text);
    if (asInt != null) return asInt;

    final asDouble = double.tryParse(text);
    if (asDouble != null) return asDouble.toInt();

    return fallback;
  }

  double _asDouble(dynamic value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim()) ?? fallback;
  }

  String _formatMoney(num value) {
    return _moneyFormat.format(value);
  }

  bool _isZeroLike(String value) {
    final v = value.trim();
    return v == '0' || v == '0.0' || v == '0.00';
  }

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _showShopDetails = false;

    final items =
        (widget.orderData['items'] as List? ?? [])
            .map((e) => _mapOrderItemToEditable(Map<String, dynamic>.from(e)))
            .toList();

    _addedItems.addAll(items.cast<Map<String, dynamic>>());

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        _fetchNextPage();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Card ~92 px tall + 12 px bottom margin = 104 px per row.
      // Overhead: AppBar(56) + CustomerInfoCard(~100) + SearchBar(~60)
      //           + padding(~40) ≈ 256 px.
      _limit = computeInitialLimit();
      attachResponsivePageSize();
      _fetchPage(page: 1);
    });

    if (kDebugMode) {
      debugPrint("EDIT ORDER DATA: ${jsonEncode(widget.orderData)}");
    }
  }

  @override
  void onPageLimitChanged(int newLimit) {
    if (!mounted) return;
    setState(() => _limit = newLimit);
    _fetchPage(page: 1);
  }

  @override
  void dispose() {
    detachResponsivePageSize();
    _searchController.dispose();
    _searchFocus.dispose();
    _scrollController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  // ==================== API CALLS ====================

  Future<void> _fetchPage({required int page}) async {
    if (!mounted) return;
    if (page == 1) {
      setState(() => _isLoading = true);
    } else {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final compCode = prefs.getString('comp_code') ?? '';

      final body = <String, dynamic>{
        'comp_code': compCode,
        'page': page,
        'limit': _limit,
      };
      final searchTerm = _searchController.text.trim();
      if (searchTerm.isNotEmpty) body['search'] = searchTerm;

      final response = await _api.post('/shopdetails', body: body);

      if (response.statusCode == 401) return; // ApiClient sends to login

      if (response.statusCode != 200) {
        _showErrorSnackBar(
          "Failed to fetch details. Status: ${response.statusCode}",
        );
        return;
      }

      final parsed = ShopDetailsResponse.fromJson(json.decode(response.body));

      final normalized = parsed.data.map<Map<String, dynamic>>((item) {
        return {
          ...item,
          'item_qty': asDouble(item['item_qty']), // fractional stock (MTR, KG)
          'item_price1': _asDouble(item['item_price1']),
          'item_price2': _asDouble(item['item_price2']),
          'item_mrp': _asDouble(item['item_mrp']),
          'item_tax': _asDouble(item['item_tax']),
          'item_disc': _asDouble(item['item_disc']),
        };
      }).toList();

      if (!mounted) return;

      setState(() {
        _page = page;
        _hasMore = page < parsed.totalPages;
        if (page == 1) {
          _userDetails = normalized;
        } else {
          _userDetails = [..._userDetails, ...normalized];
        }
        _filteredDetails = List<Map<String, dynamic>>.from(_userDetails);
      });
    } catch (e) {
      if (mounted) _showErrorSnackBar("Error fetching data: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _fetchNextPage() async {
    if (!_hasMore || _isLoadingMore || _isLoading) return;
    await _fetchPage(page: _page + 1);
  }

  // ==================== HELPER METHODS ====================

  String get _custType => (_customer['type'] ?? '').toString();

  /// Rate the item dialog opens with: stored rate for order lines, cart
  /// pricing (net rate -> rate, wholesale price2) for catalogue items.
  double _getItemRate(Map<String, dynamic> item) {
    return editInitialRate(item, _custType);
  }

  double _calculateTotal() => fromPaise(cartTotalPaise(_addedItems));

  void _filterSearchResults(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      _fetchPage(page: 1);
    });
  }

  void _addItemToOrder(
    Map<String, dynamic> oldItem,
    Map<String, dynamic> newItem,
  ) {
    setState(() {
      final index = _addedItems.indexWhere(
        (element) => element['item_code'] == oldItem['item_code'],
      );
      if (index >= 0) {
        _addedItems[index] = newItem;
      } else {
        _addedItems.add(newItem);
      }
    });
  }

  void _deleteItem(Map<String, dynamic> item) {
    setState(() {
      _addedItems.removeWhere(
        (element) => element['item_code'] == item['item_code'],
      );
    });
    _showSuccessSnackBar('Item removed from cart');
  }

  // ========== CALCULATION METHODS (UNCHANGED) ==========

  /// Quantity / Discount changed: only the subtotal moves; Rate and Net Rate
  /// stay exactly as the rep sees them.
  void _recalculateSubtotal(Map<String, TextEditingController> controllers) {
    final rate = double.tryParse(controllers['rate']!.text) ?? 0.0;
    final tax = double.tryParse(controllers['tax']!.text) ?? 0.0;
    final discount = double.tryParse(controllers['discount']!.text) ?? 0.0;
    final quantity = double.tryParse(controllers['qty']!.text) ?? 1.0;
    controllers['subtotal']!.text =
        computeLine(qty: quantity, rate: rate, tax: tax, disc: discount)
            .total
            .toStringAsFixed(2);
  }

  void _recalculateFromRate(Map<String, TextEditingController> controllers) {
    final rate = double.tryParse(controllers['rate']!.text) ?? 0.0;
    final tax = double.tryParse(controllers['tax']!.text) ?? 0.0;
    final discount = double.tryParse(controllers['discount']!.text) ?? 0.0;
    final quantity = double.tryParse(controllers['qty']!.text) ?? 1.0;

    final netrate = rate + (rate * tax / 100);
    final subtotal =
        computeLine(qty: quantity, rate: rate, tax: tax, disc: discount).total;

    controllers['netrate']!.text = netrate.toStringAsFixed(2);
    controllers['subtotal']!.text = subtotal.toStringAsFixed(2);
  }

  void _recalculateFromNetRate(Map<String, TextEditingController> controllers) {
    final netrate = double.tryParse(controllers['netrate']!.text) ?? 0.0;
    final tax = double.tryParse(controllers['tax']!.text) ?? 0.0;
    final discount = double.tryParse(controllers['discount']!.text) ?? 0.0;
    final quantity = double.tryParse(controllers['qty']!.text) ?? 1.0;

    // The cart bills the 2-dp Rate, so the Subtotal shown uses that same
    // rounded rate through money.dart.
    final rate = double.parse((netrate / (1 + (tax / 100))).toStringAsFixed(2));
    final subtotal =
        computeLine(qty: quantity, rate: rate, tax: tax, disc: discount).total;

    controllers['rate']!.text = rate.toStringAsFixed(2);
    controllers['subtotal']!.text = subtotal.toStringAsFixed(2);
  }

  Map<String, TextEditingController> _createControllers(
    Map<String, dynamic> item,
  ) {
    final rate = _getItemRate(item);
    final tax = _asDouble(item['item_tax']);
    // Same as the cart dialog: a catalogue item opens with its price-list net
    // rate, a line with the net rate it was saved with.
    final netrate = item.containsKey('subtotal')
        ? asDouble(item['netrate'], fallback: rate + (rate * tax / 100))
        : catalogueNetRate(item, _custType);

    return {
      'stock': TextEditingController(text: _stockText(item)),
      'mrp': TextEditingController(
        text: _asDouble(item['item_mrp']).toStringAsFixed(2),
      ),
      'wholesale': TextEditingController(
        text: rateText(wholesaleFor(item, _userDetails)),
      ), // display only
      'tax': TextEditingController(
        text: _asDouble(item['item_tax']).toStringAsFixed(2),
      ),
      'rate': TextEditingController(text: rate.toStringAsFixed(2)),
      'netrate': TextEditingController(text: netrate.toStringAsFixed(2)),
      'qty': TextEditingController(
        text: item['qty'] != null ? _asDouble(item['qty']).toString() : '1',
      ),
      'free': TextEditingController(
        text: item['free'] != null ? _asDouble(item['free']).toString() : '',
      ),
      'discount': TextEditingController(
        text: _asDouble(
          item['discount'] ?? item['item_disc'],
        ).toStringAsFixed(2),
      ),
      'offer': TextEditingController(text: item['offer']?.toString() ?? ''),
      'subtotal': TextEditingController(
        text:
            item['subtotal'] != null
                ? _asDouble(item['subtotal']).toStringAsFixed(2)
                : '',
      ),
    };
  }

  /// Stock for the dialog: catalogue items carry it; a saved order line only
  /// has the ordered qty, so take the loaded catalogue's stock or show "—".
  String _stockText(Map<String, dynamic> item) {
    if (!item.containsKey('line_no')) return qtyText(item['item_qty']);
    final code = asText(item['item_code']);
    for (final c in _userDetails) {
      if (asText(c['item_code']) == code) return qtyText(c['item_qty']);
    }
    return '—';
  }

  Map<String, dynamic> _mapOrderItemToEditable(Map<String, dynamic> item) {
    final qty = asDouble(item['qty'], fallback: 1.0);
    final price = asDouble(item['price']);
    final tax = asDouble(item['tax']);
    final discount = asDouble(item['discount']);
    final mrp = asDouble(item['mrp']);

    final netrate = asDouble(item['netrate'], fallback: price + (price * tax / 100));
    final subtotal =
        computeLine(qty: qty, rate: price, tax: tax, disc: discount).total;

    return {
      'line_no': item['line_no'],
      'item_code': item['item_code'],
      'item_name': item['item_name'],
      'item_uom': item['item_uom'] ?? '',
      'hsn_code': item['hsn_code'] ?? '',
      'item_qty': qty,
      'item_price1': price,
      'item_mrp': mrp,
      'item_tax': tax,
      'item_disc': discount,
      'qty': qty,
      'free': asDouble(item['free']),
      'offer': item['offer']?.toString() ?? '',
      'netrate': netrate,
      'subtotal': subtotal,
      'price': price,
      'tax': tax,
      'discount': discount,
      'mrp': mrp,
      'cess': item['cess'] ?? 0,
    };
  }

  Map<String, dynamic> _collectUpdatedItem(
    Map<String, dynamic> item,
    Map<String, TextEditingController> controllers,
  ) {
    final rate = double.tryParse(controllers['rate']!.text) ?? 0.0;
    final tax = double.tryParse(controllers['tax']!.text) ?? 0.0;
    final discount = double.tryParse(controllers['discount']!.text) ?? 0.0;
    final quantity = double.tryParse(controllers['qty']!.text) ?? 1.0;
    final netrate = rate + (rate * tax / 100);
    final subtotal =
        computeLine(qty: quantity, rate: rate, tax: tax, disc: discount).total;

    // The wholesale rate rides along for re-opening (display only; the PUT
    // body below maps named fields and never sends it).
    return withWholesale({
      'item_code': item['item_code'],
      'item_name': item['item_name'],
      'item_uom': item['item_uom'],
      'hsn_code': item['hsn_code'],
      'item_qty': _asInt(controllers['stock']!.text),
      'item_price1': rate,
      'item_mrp': _asDouble(controllers['mrp']!.text),
      'item_tax': tax,
      'item_disc': discount,
      'qty': _asDouble(controllers['qty']!.text, fallback: 1.0),
      'free': _asDouble(controllers['free']!.text),
      'offer': controllers['offer']!.text,
      'netrate':
          double.tryParse(controllers['netrate']!.text.trim()) ?? netrate,
      'subtotal': subtotal,
      // Cess is never charged but is passed to the billing program: a saved
      // line keeps its stored cess; a newly added item sends none, exactly
      // like a new order (create never sends item_cess).
      'cess': item.containsKey('line_no') ? (item['cess'] ?? 0) : 0,
    }, wholesaleFor(item, _userDetails));
  }

  // ==================== SNACKBAR METHODS ====================

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF4CAF50),
        behavior: SnackBarBehavior.floating,

        // 🔥 THIS FIXES THE OVERLAP
        margin: const EdgeInsets.fromLTRB(16, 100, 16, 0),

        duration: const Duration(milliseconds: 900),

        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: const Color(0xFFE57373),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 100, 16, 0),
        duration: const Duration(milliseconds: 1200),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
  // ==================== UI BUILDERS ====================

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      // child: Scaffold(
      //   backgroundColor: const Color(0xFFF8F9FE),
      //   appBar: _buildAppBar(),
      //   body: _buildBody(),
      // ),
      child: WillPopScope(
        onWillPop: _onWillPop,
        child: Scaffold(
          backgroundColor: const Color(0xFFF8F9FE),
          appBar: _buildAppBar(),
          body: _buildBody(),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      elevation: 0,
      backgroundColor: Colors.white,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios, color: Colors.black),
        // onPressed: () => Navigator.pop(context),
        onPressed: () async {
          final canPop = await _onWillPop();
          if (canPop && mounted) Navigator.pop(context);
        },
      ),
      title: Text(
        _customer['name']?.toString().isNotEmpty == true
            ? _customer['name'].toString()
            : 'Edit Order',
        style: const TextStyle(
          color: Colors.black,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        if (_addedItems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_addedItems.length} items',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBody() {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0 && _searchFocus.hasFocus;
    if (!typing && _customerExpanded) _customerExpanded = false;
    final custName = (_customer['name'] ?? '').toString();
    return Column(
      children: [
        if (typing && !_customerExpanded)
          CustomerBar(name: custName, onTap: () => setState(() => _customerExpanded = true))
        else
          CustomerInfoCard(
            custName: custName,
            custAddress: (_customer['address'] ?? '').toString(),
            custPhone: (_customer['phone'] ?? '').toString(),
            custType: (_customer['type'] ?? '').toString(),
          ),

        if (_showShopDetails) ...[
          ItemSearchBar(
            focusNode: _searchFocus,
            controller: _searchController,
            onTap: () {},
            onChanged: _filterSearchResults,
            onClear: () {
              _searchController.clear();
              _filterSearchResults('');
            },
          ),
          SizedBox(height: typing ? 6 : 12),
        ],

        Expanded(
          child: _isLoading
              ? const ListLoading()
              : _showShopDetails ? _buildShopDetailsView() : _buildCartView(),
        ),

        if (!_isLoading && !_showShopDetails && _addedItems.isNotEmpty)
          CheckoutBar(
            total: _calculateTotal(),
            title: 'Save Order',
            onPressed: _confirmSaveOrder,
          ),
      ],
    );
  }

  Widget _buildShopDetailsView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Add Items',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _showShopDetails = false),
                child: const Text('Back to Cart'),
              ),
            ],
          ),
        ),
        Expanded(child: _buildItemList()),
      ],
    );
  }

  Widget _buildItemList() {
    if (_filteredDetails.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'No items found',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    final itemCount = _filteredDetails.length + (_isLoadingMore ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index >= _filteredDetails.length) {
          return const PageLoadingIndicator();
        }
        final item = _filteredDetails[index];
        final rate = catalogueNetRate(item, _custType);
        final uom = (item['item_uom'] ?? '').toString();

        // Billing mode: stock minus bills not yet in the billing software.
        final stock = asDouble(item['display_stock'] ?? item['item_qty']);

        return ShopItemCard(
          item: item,
          rate: rate,
          wholesale: wholesaleRate(item),
          stock: stock,
          uom: uom,
          onAdd: () {
            if (_isItemAlreadyAdded(item)) {
              _showSuccessSnackBar(
                "This product is already added. Go to cart and edit the quantity.",
              );
              setState(() => _showShopDetails = false);
              return;
            }
            _showItemDialog(item);
          },
        );
      },
    );
  }

  Widget _buildCartView() {
    if (_addedItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 80,
              color: Colors.grey[300],
            ),
            const SizedBox(height: 16),
            Text(
              'No items in this order',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap below to add items',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => setState(() => _showShopDetails = true),
              icon: const Icon(Icons.add),
              label: const Text('Add Items'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Your Cart',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showShopDetails = true),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Items'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF6C63FF),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _addedItems.length,
            itemBuilder: (context, index) {
              final item = _addedItems[index];
              return CartItemCard(
                item: item,
                onEdit: () => _showItemDialog(item),
                onDelete: () => _confirmDeleteItem(item),
              );
            },
          ),
        ),
      ],
    );
  }
  // ==================== DIALOG METHODS (UNCHANGED INSIDE) ====================

  void _showItemDialog(Map<String, dynamic> item) {
    final controllers = _createControllers(item);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (dialogContext) => Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 40,
            ),
            child: StatefulBuilder(
              builder:
                  (context, setDialogState) => Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.75,
                      maxWidth: 500,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 5,
                          ),
                          decoration: const BoxDecoration(
                            color: Color(0xFFF8F9FE),
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(20),
                              topRight: Radius.circular(20),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item['item_name'] ?? "Edit Item",
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                icon: Icon(
                                  Icons.close,
                                  color: Colors.grey[600],
                                  size: 24,
                                ),
                                padding: const EdgeInsets.all(5),
                                constraints: const BoxConstraints(),
                                onPressed: () => Navigator.pop(dialogContext),
                              ),
                            ],
                          ),
                        ),

                        // Content
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                children: [
                                  // Stock + MRP (2 in row)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildDialogField(
                                          'Stock',
                                          controllers['stock']!,
                                          enabled: false,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _buildDialogField(
                                          'MRP',
                                          controllers['mrp']!,
                                          enabled: false,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      // Read-only wholesale rate (item_price2); never used for money.
                                      Expanded(
                                        child: _buildDialogField(
                                          'Wholesale',
                                          controllers['wholesale']!,
                                          enabled: false,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),

                                  // Tax + Discount + Quantity (3 in row)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildDialogField(
                                          'Tax',
                                          controllers['tax']!,
                                          onChanged: (_) {
                                            _recalculateFromRate(controllers);
                                            setDialogState(() {});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _buildDialogField(
                                          'Discount',
                                          controllers['discount']!,
                                          onChanged: (_) {
                                            _recalculateSubtotal(controllers);
                                            setDialogState(() {});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _buildDialogField(
                                          'Quantity',
                                          controllers['qty']!,
                                          autofocus: true,
                                          onChanged: (_) {
                                            _recalculateSubtotal(controllers);
                                            setDialogState(() {});
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),

                                  // Rate + Net Rate + Free (3 in row)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildDialogField(
                                          'Rate',
                                          controllers['rate']!,
                                          onChanged: (_) {
                                            _recalculateFromRate(controllers);
                                            setDialogState(() {});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _buildDialogField(
                                          'Net Rate',
                                          controllers['netrate']!,
                                          onChanged: (_) {
                                            _recalculateFromNetRate(
                                              controllers,
                                            );
                                            setDialogState(() {});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _buildDialogField(
                                          'Free',
                                          controllers['free']!,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),

                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: _buildDialogField(
                                          'Offer Remark',
                                          controllers['offer']!,
                                          maxLines: 1,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        flex: 1,
                                        child: _buildDialogField(
                                          'Subtotal',
                                          controllers['subtotal']!,
                                          enabled: false,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Actions
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              top: BorderSide(
                                color: Colors.grey[200]!,
                                width: 1,
                              ),
                            ),
                            borderRadius: const BorderRadius.only(
                              bottomLeft: Radius.circular(20),
                              bottomRight: Radius.circular(20),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    backgroundColor: Colors.grey[100],
                                  ),
                                  onPressed: () => Navigator.pop(dialogContext),
                                  child: Text(
                                    'Cancel',
                                    style: TextStyle(
                                      color: Colors.grey[700],
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF6C63FF),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    elevation: 0,
                                  ),
                                  onPressed: () {
                                    if (_formKey.currentState!.validate()) {
                                      final updatedItem = _collectUpdatedItem(
                                        item,
                                        controllers,
                                      );
                                      // _addItemToOrder(
                                      //     item, updatedItem);
                                      // Navigator.pop(dialogContext);
                                      // _showSuccessSnackBar(
                                      //     'Item added to cart!');
                                      _addItemToOrder(item, updatedItem);
                                      setState(
                                        () => _showShopDetails = false,
                                      ); // ✅ go to cart after add
                                      Navigator.pop(dialogContext);
                                      _showSuccessSnackBar(
                                        'Item added to cart!',
                                      );
                                    }
                                  },
                                  child: const Text(
                                    'Add',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ),
          ),
    );
  }

  Future<bool> _onWillPop() async {
    final hasUnsavedData =
        _addedItems.isNotEmpty || _searchController.text.trim().isNotEmpty;

    if (!hasUnsavedData) return true;

    final shouldLeave = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white, // keeps it clean on Material 3
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            title: const Text(
              "Discard changes?",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
            content: Text(
              "You have items in the cart. If you go back now, your data will be lost.",
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: Colors.grey[700],
                fontWeight: FontWeight.w500,
              ),
            ),
            actions: [
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.grey[100],
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(
                        "Stay",
                        style: TextStyle(
                          color: Colors.grey[700],
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(
                          0xFF6C63FF,
                        ), // match app theme
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text(
                        "Go Back",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
    );

    return shouldLeave ?? false;
  }

  Widget _buildDialogField(
    String label,
    TextEditingController controller, {
    bool enabled = true,
    bool autofocus = false,
    int maxLines = 1,
    Function(String)? onChanged,
  }) {
    final isOffer = label.toLowerCase() == 'offer remark';
    final isNumericField = !isOffer;

    return TextFormField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      keyboardType:
          isOffer
              ? TextInputType.multiline
              : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters:
          isNumericField
              ? [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))]
              : null,
      style: TextStyle(
        fontSize: 15,
        color: enabled ? Colors.black87 : Colors.grey[600],
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          fontSize: 14,
          color: Colors.grey[600],
          fontWeight: FontWeight.w500,
        ),
        filled: true,
        fillColor: enabled ? Colors.grey[50] : Colors.grey[200],
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF6C63FF), width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[300]!),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
      onTap: () {
        if (enabled && isNumericField && _isZeroLike(controller.text)) {
          controller.clear();
        }
      },
      onChanged: onChanged,
      validator: (value) {
        if (label.toLowerCase() == 'quantity' &&
            (value == null || value.trim().isEmpty)) {
          return 'Required';
        }
        return null;
      },
    );
  }

  Future<void> _confirmDeleteItem(Map<String, dynamic> item) async {
    return showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text('Remove Item'),
            content: Text('Remove ${item['item_name']} from cart?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  _deleteItem(item);
                  Navigator.pop(context);
                },
                child: const Text(
                  'Remove',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
    );
  }
}
