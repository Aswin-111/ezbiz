// lib/pages/user_details_page.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'package:ezbiz/services/order_submitter.dart';
import 'package:ezbiz/billing/bill_submitter.dart';
import 'package:ezbiz/billing/payment.dart';
import 'package:ezbiz/billing/payment_sheet.dart';
import 'package:ezbiz/pages/bill_view_page.dart';
import 'package:ezbiz/widgets/list_loading.dart';
import 'package:flutter/foundation.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezbiz/pages/order_pdf.dart';
import 'package:intl/intl.dart';

/// Shown before a bill is saved (owner requirement).
const kBillConfirmText = "Bills can't be edited after saving. Save this bill?";

class UserDetailsPage extends StatefulWidget {
  final Map<String, dynamic> userData;
  final String compCode;
  final String custType;

  /// Optional for tests; defaults to [ApiClient.shared].
  final ApiClient? api;

  /// New Bill instead of New Order (billing mode): same catalogue, cart,
  /// pricing and dialogs; only the final step saves a bill.
  final bool billMode;

  const UserDetailsPage({
    super.key,
    required this.userData,
    required this.compCode,
    required this.custType,
    this.api,
    this.billMode = false,
  });

  @override
  State<UserDetailsPage> createState() => _UserDetailsPageState();
}

class _UserDetailsPageState extends State<UserDetailsPage>
    with WidgetsBindingObserver, ResponsivePageSizeMixin<UserDetailsPage> {
  @override
  double get pageCardHeight => 104;
  @override
  double get pageOverhead => 286;

  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  // Tall keyboards: while the search field has focus and the keyboard is
  // open, the customer card collapses to a one-line bar (tap to expand).
  final _searchFocus = FocusNode();
  bool _customerExpanded = false;
  final _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _userDetails = [];
  List<Map<String, dynamic>> _filteredDetails = [];
  final List<Map<String, dynamic>> _addedItems = [];

  // Pagination state — _limit is computed from screen height after first frame
  int _page = 1;
  int _limit = 12; // fallback; overridden in initState post-frame callback
  bool _hasMore = true;
  bool _isLoadingMore = false;

  bool _isFetchingItems = true;
  bool _isGeneratingBill = false;
  late final ApiClient _api = widget.api ?? ApiClient.shared;
  late final OrderSubmitter _submitter = OrderSubmitter(_api);
  late final BillSubmitter _billSubmitter = BillSubmitter(_api);
  PaymentChoice? _pendingPayment; // reused by Retry with the same client_bill_id
  ScaffoldMessengerState? _messenger;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _retrySnackBar;
  bool _showShopDetails = false;
  bool _isItemAlreadyAdded(Map<String, dynamic> item) {
    return _addedItems.any((e) => e['item_code'] == item['item_code']);
  }

  final NumberFormat _moneyFormat = NumberFormat('#,##0.##');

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
    _showShopDetails = true;
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        _fetchNextPage();
      }
    });
    // Compute responsive limit after the first frame so MediaQuery is available,
    // then kick off the initial fetch with the correct page size.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Card ~92 px tall + 12 px bottom margin = 104 px per row.
      // Overhead: AppBar(56) + CustomerInfoCard(~100) + SearchBar(~60)
      //           + "Available Items" header row(~50) + padding(~20) ≈ 286 px.
      _limit = computeInitialLimit();
      attachResponsivePageSize();
      _fetchPage(page: 1);
      // Order drafts (saved on 401) never restore into a bill.
      if (!widget.billMode) _offerDraftRestore();
    });
  }

  String get _custCode => (widget.userData['cust_code'] ?? '').toString();

  /// If a previous submit hit 401, offer to restore that cart for this
  /// customer. The draft is cleared after restore or decline.
  Future<void> _offerDraftRestore() async {
    final draft = await CartDraft.loadFor(_custCode);
    if (draft == null || !mounted) return;
    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Restore unsent order?'),
            content: Text(
              'You have an unsent order with ${draft.lines.length} item(s) '
              'for this customer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Discard'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Restore'),
              ),
            ],
          ),
    );
    await CartDraft.clear();
    if (restore == true && mounted) {
      setState(() {
        _addedItems
          ..clear()
          ..addAll(draft.lines);
        _showShopDetails = false;
      });
      _submitter.restoreClientOrderId(draft.clientOrderId);
    }
  }

  @override
  void onPageLimitChanged(int newLimit) {
    if (!mounted) return;
    setState(() => _limit = newLimit);
    _fetchPage(page: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Saved for dispose(), where looking up ancestors is not allowed.
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    // The Retry SnackBar lives on the root messenger; don't leave it
    // behind for a cart that is gone.
    if (_retrySnackBar != null) _messenger?.hideCurrentSnackBar();
    _retrySnackBar = null;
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
      setState(() => _isFetchingItems = true);
    } else {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    }

    try {
      final body = <String, dynamic>{
        'comp_code': widget.compCode,
        'page': page,
        'limit': _limit,
      };
      final searchTerm = _searchController.text.trim();
      if (searchTerm.isNotEmpty) body['search'] = searchTerm;

      final response = await _api.post('/shopdetails', body: body);

      if (kDebugMode) {
        debugPrint('SHOP DETAILS STATUS: ${response.statusCode}');
      }

      if (response.statusCode == 401) return; // ApiClient sends to login

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to fetch items. Status: ${response.statusCode}',
        );
      }

      final parsed = ShopDetailsResponse.fromJson(jsonDecode(response.body));

      final normalized = parsed.data.map<Map<String, dynamic>>((item) {
        return {
          ...item,
          'item_code': (item['item_code'] ?? '').toString(),
          'item_name': (item['item_name'] ?? '').toString(),
          'item_uom': (item['item_uom'] ?? '').toString(),
          'item_qty': asDouble(item['item_qty']), // fractional stock (MTR, KG)
          'item_price1': _asDouble(item['item_price1']),
          'item_price2': _asDouble(item['item_price2']),
          'item_price3': _asDouble(item['item_price3']),
          'item_price4': _asDouble(item['item_price4']),
          'item_price5': _asDouble(item['item_price5']),
          'item_mrp': _asDouble(item['item_mrp']),
          'item_tax': _asDouble(item['item_tax']),
          'item_disc': _asDouble(item['item_disc']),
          'item_cess': _asDouble(item['item_cess']),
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

      if (page == 1 && normalized.isEmpty) {
        _showErrorSnackBar('No items found.');
      }
    } catch (error, stackTrace) {
      debugPrint('SHOP DETAILS ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) _showErrorSnackBar('Error fetching items: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isFetchingItems = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _fetchNextPage() async {
    if (!_hasMore || _isLoadingMore || _isFetchingItems) return;
    await _fetchPage(page: _page + 1);
  }

  Future<void> _placeOrderAndGetPdf() async {
    // Retry SnackBar callbacks can fire after the page was popped.
    if (!mounted || _isGeneratingBill) return;
    if (_addedItems.isEmpty) {
      _showErrorSnackBar('Add at least one item');
      return;
    }

    setState(() {
      _isGeneratingBill = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getString('user_id');
      final prefsCompCode = prefs.getString('comp_code');

      final customer = {
        'code': _custCode,
        'name': (widget.userData['cust_name'] ?? '').toString(),
        'phone': (widget.userData['cust_phone'] ?? '').toString(),
        'address': (widget.userData['cust_address'] ?? '').toString(),
        'area': (widget.userData['cust_area'] ?? '').toString(),
        'type': (widget.userData['cust_type'] ?? widget.custType).toString(),
      };
      final requestBody = {
        'comp_code': widget.compCode,
        'user_id': userId,
        'customer': customer,
        'order_details': orderDetailsPayload(_addedItems),
      };

      final result = await _submitter.submit(
        requestBody,
        before401:
            (id) => CartDraft(
              custCode: _custCode,
              compCode: prefsCompCode,
              userId: userId,
              customer: customer,
              lines: List<Map<String, dynamic>>.from(_addedItems),
              clientOrderId: id,
            ).save(),
      );

      switch (result.status) {
        case OrderSubmitStatus.success:
          final pdfBytes = _parsePdfBytes(result.response!);
          final file = await _savePdfToFile(pdfBytes);
          if (!mounted) return;
          setState(() {
            _addedItems.clear();
          });
          // Only now is the order done; a failure above keeps the key so a
          // retry is idempotent.
          _submitter.markCompleted();
          _showSuccessSnackBar('Order submitted successfully!');
          _navigateToPdfPreview(file);
        case OrderSubmitStatus.retryable:
          if (mounted) _showRetrySnackBar(result.message ?? kCantReachServer);
        case OrderSubmitStatus.rejected:
          if (mounted) _showErrorSnackBar(result.message ?? 'Order rejected');
        case OrderSubmitStatus.busy:
        case OrderSubmitStatus.unauthorized:
          break;
      }
    } catch (error) {
      if (mounted) {
        _showErrorSnackBar('Error submitting order: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingBill = false;
        });
      }
    }
  }

  // ==================== BILL (billing mode) ====================

  /// Old balance as the server will compute it: display_balance when sent,
  /// else the synced balance.
  int get _oldBalancePaise => toPaise(
    asDouble(widget.userData['display_balance'] ?? widget.userData['old_bal']),
  );

  Future<void> _saveBill() async {
    if (!mounted || _isGeneratingBill || _billSubmitter.isSending) return;
    if (_addedItems.isEmpty) {
      _showErrorSnackBar('Add at least one item');
      return;
    }
    // A retry reuses the payment already chosen (and the same client_bill_id).
    var payment = _pendingPayment;
    if (payment == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder:
            (ctx) => AlertDialog(
              title: const Text('Save bill?'),
              content: const Text(kBillConfirmText),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save'),
                ),
              ],
            ),
      );
      if (ok != true || !mounted) return;
      payment = await showPaymentSheet(
        context,
        totalPaise: cartTotalPaise(_addedItems),
        oldBalancePaise: _oldBalancePaise,
      );
      if (payment == null || !mounted) return;
      _pendingPayment = payment;
    }
    await _submitBill(payment);
  }

  Future<void> _submitBill(PaymentChoice payment) async {
    setState(() => _isGeneratingBill = true);
    try {
      final customer = {
        'code': _custCode,
        'name': asText(widget.userData['cust_name']),
        'phone': asText(widget.userData['cust_phone']),
        'address': asText(widget.userData['cust_address']),
        'area': asText(widget.userData['cust_area']),
        'type': asText(widget.userData['cust_type'], fallback: widget.custType),
      };
      final result = await _billSubmitter.submit({
        'customer': customer,
        'order_details': orderDetailsPayload(_addedItems),
        'payment': {
          'mode': payment.mode.code,
          'amount_received': fromPaise(payment.receivedPaise),
        },
      });
      if (!mounted) return;
      switch (result.status) {
        case BillSubmitStatus.success:
          final decoded = jsonDecode(result.response!.body);
          final data = decoded is Map ? decoded : const {};
          final bill = data['bill'] is Map ? Map<String, dynamic>.from(data['bill'] as Map) : <String, dynamic>{};
          final items = data['items'] is List ? data['items'] as List : const [];
          // Only now is the bill done: clear the cart and forget the key.
          setState(() => _addedItems.clear());
          _billSubmitter.markCompleted();
          _pendingPayment = null;
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => BillViewPage(bill: bill, items: items, justSaved: true)),
          );
        case BillSubmitStatus.retryable:
          _showRetrySnackBar(result.message ?? kCantReachServer, onRetry: _saveBill);
        case BillSubmitStatus.rejected:
          _pendingPayment = null; // the next Save asks again
          _showErrorSnackBar(result.message ?? 'Bill not saved');
        case BillSubmitStatus.busy:
        case BillSubmitStatus.unauthorized:
          break;
      }
    } catch (error) {
      if (mounted) _showErrorSnackBar('Error saving bill: $error');
    } finally {
      if (mounted) setState(() => _isGeneratingBill = false);
    }
  }

  void _showRetrySnackBar(String message, {VoidCallback? onRetry}) {
    final messenger = ScaffoldMessenger.of(context);
    // Make the Retry SnackBar the current one so dispose can hide it.
    messenger.clearSnackBars();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade400,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Retry',
          textColor: Colors.white,
          onPressed: () {
            if (mounted) (onRetry ?? _placeOrderAndGetPdf)();
          },
        ),
      ),
    );
    _retrySnackBar = controller;
    controller.closed.whenComplete(() {
      if (identical(_retrySnackBar, controller)) _retrySnackBar = null;
    });
  }

  // ==================== HELPER METHODS ====================

  Uint8List _parsePdfBytes(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final keys =
            decoded.keys.toList()
              ..sort((a, b) => int.parse(a).compareTo(int.parse(b)));
        final pdfBytes = Uint8List(keys.length);
        for (int i = 0; i < keys.length; i++) {
          pdfBytes[i] = (decoded[keys[i]] as num).toInt();
        }
        return pdfBytes;
      } else if (decoded is List) {
        return Uint8List.fromList(
          decoded.map<int>((e) => (e as num).toInt()).toList(),
        );
      }
    } catch (_) {}
    return response.bodyBytes;
  }

  Future<File> _savePdfToFile(Uint8List pdfBytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/order_bill.pdf');
    await file.writeAsBytes(pdfBytes);
    return file;
  }

  void _navigateToPdfPreview(File file) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PdfPreviewScreen(pdfFile: file)),
    );
  }

  double _getItemNetRate(Map<String, dynamic> item) {
    final p1 = _asDouble(item['item_price1']);
    final p2 = _asDouble(item['item_price2']);

    if (widget.custType == 'W') {
      return p2 > 0 ? p2 : p1;
    }
    return p1;
  }

  double _calculateTotal() => fromPaise(cartTotalPaise(_addedItems));

  void _filterSearchResults(String query) {
    // Immediate client-side filter over already-loaded items for instant feedback.
    setState(() {
      if (query.isEmpty) {
        _filteredDetails = List.from(_userDetails);
      } else {
        final q = query.toLowerCase().trim();
        _filteredDetails = _userDetails.where((item) {
          final code = (item['item_code'] ?? '').toString().toLowerCase();
          final name = (item['item_name'] ?? '').toString().toLowerCase();
          return code.contains(q) || name.contains(q);
        }).toList();
      }
    });

    // Debounced server-side search so we fetch all pages for this query.
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _page = 1;
        _hasMore = true;
        _userDetails = [];
        _filteredDetails = [];
      });
      _fetchPage(page: 1);
    });
  }

  void _addItemToOrder(
    Map<String, dynamic> oldItem,
    Map<String, dynamic> newItem,
  ) {
    _submitter.cartChanged();
    _billSubmitter.cartChanged();
    _pendingPayment = null;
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
    _submitter.cartChanged();
    _billSubmitter.cartChanged();
    _pendingPayment = null;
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
    // Pure logic in cart_formulas.dart (unit-tested). A line already in the
    // cart re-opens with its saved rate; a catalogue item is priced from the
    // tax-inclusive price list.
    final texts = {
      ...cartDialogTexts(item, widget.custType),
      'wholesale': rateText(wholesaleFor(item, _userDetails)), // display only
    };
    return texts.map(
      (key, value) => MapEntry(key, TextEditingController(text: value)),
    );
  }

  Map<String, dynamic> _collectUpdatedItem(
    Map<String, dynamic> item,
    Map<String, TextEditingController> controllers,
  ) {
    // The wholesale rate rides along for re-opening (display only).
    return withWholesale(
      collectCartLine(item, controllers.map((key, c) => MapEntry(key, c.text))),
      wholesaleFor(item, _userDetails),
    );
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
          body: Stack(
            children: [
              _buildBody(),
              if (_isGeneratingBill) _buildGeneratingBillLoader(),
            ],
          ),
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
        widget.billMode
            ? 'New Bill · ${asText(widget.userData['cust_name'], fallback: 'Customer')}'
            : asText(widget.userData['cust_name'], fallback: 'Customer Details'),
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
    // CustomerInfoCard and ItemSearchBar are always in the tree so the
    // keyboard cursor is never dropped when a new page-1 fetch begins.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final typing = keyboardOpen && _searchFocus.hasFocus;
    // Back to the full card once the keyboard closes.
    if (!typing && _customerExpanded) _customerExpanded = false;
    final custName = asText(widget.userData['cust_name']);
    return Column(
      children: [
        if (typing && !_customerExpanded)
          CustomerBar(name: custName, onTap: () => setState(() => _customerExpanded = true))
        else
          CustomerInfoCard(
            custName: custName,
            custAddress: asText(widget.userData['cust_address']),
            custPhone: asText(widget.userData['cust_phone']),
            custType: widget.custType,
          ),
        ItemSearchBar(
          focusNode: _searchFocus,
          controller: _searchController,
          onTap: () => setState(() => _showShopDetails = true),
          onChanged: _filterSearchResults,
          onClear: () {
            _searchController.clear();
            _searchDebounce?.cancel();
            setState(() {
              _page = 1;
              _hasMore = true;
              _userDetails = [];
              _filteredDetails = [];
            });
            _fetchPage(page: 1);
          },
        ),
        SizedBox(height: typing ? 6 : 12),
        Expanded(
          child: _showShopDetails ? _buildShopDetailsView() : _buildCartView(),
        ),
        if (!_showShopDetails && _addedItems.isNotEmpty)
          CheckoutBar(
            total: _calculateTotal(),
            title: widget.billMode ? 'Save Bill' : 'Generate Bill',
            onPressed:
                _isGeneratingBill
                    ? null
                    : (widget.billMode ? _saveBill : _placeOrderAndGetPdf),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Available Items',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _showShopDetails = false),
              ),
            ],
          ),
        ),
        Expanded(child: _buildItemList()),
      ],
    );
  }

  Widget _buildItemList() {
    // Show spinner in the list area only — search bar stays mounted above.
    if (_isFetchingItems) return const ListLoading();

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

    // Extra slot at the end for the next-page spinner.
    final itemCount = _filteredDetails.length + (_isLoadingMore ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index == _filteredDetails.length) {
          return const PageLoadingIndicator();
        }

        final item = _filteredDetails[index];
        final rate = _getItemNetRate(item);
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
      // Scrolls when the space left is shorter than the message (keyboard
      // open, small screens, large text) instead of overflowing.
      return Center(
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 80,
              color: Colors.grey[300],
            ),
            const SizedBox(height: 16),
            Text(
              'Your cart is empty',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap the search bar to add items',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            'Your Cart',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.grey[800],
            ),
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

Widget _buildGeneratingBillLoader() {
  return Container(
    color: Colors.white.withOpacity(0.95),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 20),

          const CircularProgressIndicator(
            color: Color(0xFF6C63FF),
            strokeWidth: 3,
          ),

          const SizedBox(height: 24),

          const Text(
            "Generating Bill...",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF6C63FF),
            ),
          ),

          const SizedBox(height: 8),

          Text(
            "Please wait while we prepare your invoice",
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
        ],
      ),
    ),
  );
}
