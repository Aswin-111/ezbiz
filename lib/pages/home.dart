// lib/pages/user_data_page.dart
import 'dart:convert';
import 'package:ezbiz/Consts/consts.dart';
import 'package:ezbiz/HomeWidgets/customer_list.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ezbiz/helper/helper.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/helper/responsive_page_size_mixin.dart';
import 'package:ezbiz/widgets/list_loading.dart';
import 'dart:async';
import 'package:ezbiz/pages/app_shell.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class UserDataPage extends StatefulWidget {
  const UserDataPage({super.key, this.pickMode});

  /// Set by a Home tile: tapping a customer starts that flow directly.
  final ValueNotifier<PickMode?>? pickMode;

  @override
  _UserDataPageState createState() => _UserDataPageState();
}

class _UserDataPageState extends State<UserDataPage>
    with WidgetsBindingObserver, ResponsivePageSizeMixin<UserDataPage> {
  @override
  double get pageCardHeight => 105;
  @override
  double get pageOverhead => 310;

  List<dynamic> _users = [];
  List<String> _areas = [];
  List<String> _allAreas = [];
  String? _selectedArea = "All";
  String _searchName = '';
  String? _compCode;
  int _page = 1;
  // Responsive page size: computed from screen height after first frame.
  // Card ~105 px (90 px card + 15 px margin). Overhead: SafeArea(~24)
  // + UserHeader(~160) + AreaDropdown(~70) + "All Customers" row(~56) ≈ 310 px.
  int _limit = 10; // fallback; overridden in initState post-frame callback
  bool _isInitialLoading = true;
  bool _isPageLoading = false;
  bool _hasMore = true;
  Timer? _searchDebounce;
  String _norm(dynamic v) => (v ?? '').toString().trim().toLowerCase();
  // Every request gets a number; a response for an older one (search typed
  // or refresh pulled while a page was loading) is dropped.
  int _requestSeq = 0;
  int? _serverTotal;
  String? _loadError;

  int get _filteredResultsCount => _serverTotal ?? _users.length;

  // Billing mode: the company's modules decide which buttons Home shows.
  CompanyInfo _company = CompanyInfo.ordersOnly;
  bool _billMode = false;
  final _noPick = ValueNotifier<PickMode?>(null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _limit = computeInitialLimit();
      attachResponsivePageSize();
      _loadCompCodeAndFetchData();
    });
  }

  @override
  void onPageLimitChanged(int newLimit) {
    if (!mounted) return;
    setState(() => _limit = newLimit);
    _refreshAndFetchFirstPage();
  }

  Future<void> _loadCompCodeAndFetchData() async {
    final company = await CompanyInfo.load();
    if (mounted) {
      setState(() {
        _company = company;
        _billMode = !company.hasOrders && company.hasBills;
      });
    }
    final prefs = await SharedPreferences.getInstance();
    _compCode = prefs.getString('comp_code');

    if (_compCode == null || _compCode!.isEmpty) {
      print("Error: comp_code not found in SharedPreferences");
      setState(() => _isInitialLoading = false);
      return;
    }

    await _refreshAndFetchFirstPage();
  }

  //   Future<void> _fetchData() async {
  //   try {
  //     final headers = await _getAuthHeaders();

  //     final response = await http.get(
  //       Uri.parse('$baseUrl/allcust'),
  //       headers: headers,
  //     );

  //     if (response.statusCode == 200) {
  //       final jsonData = json.decode(response.body);
  //       setState(() {
  //         _users = jsonData['users'];
  //         _areas = ["All", ...List<String>.from(jsonData['areas'])];
  //         _isLoading = false;
  //       });
  //     } else {
  //       print('Failed to load data: ${response.statusCode}');
  //       setState(() => _isLoading = false);
  //     }
  //   } catch (e) {
  //     print('Error fetching data: $e');
  //     setState(() => _isLoading = false);
  //   }
  // }

  Future<void> _refreshAndFetchFirstPage() async {
    setState(() {
      _page = 1;
      _hasMore = true;
      _users = [];
      _serverTotal = null;
      _loadError = null;
      _isInitialLoading = true;
      _isPageLoading = false; // a page still in flight is now stale
    });

    await _fetchPage(page: 1);

    if (mounted) {
      setState(() => _isInitialLoading = false);
    }
  }

  Future<void> _fetchNextPage() async {
    if (_isPageLoading || !_hasMore || _isInitialLoading) return;
    await _fetchPage(page: _page + 1);
  }

  Future<void> _fetchPage({required int page}) async {
    final seq = page == 1 ? ++_requestSeq : _requestSeq;
    bool stale() => !mounted || seq != _requestSeq;
    try {
      setState(() => _isPageLoading = true);

      final headers = await authHeaders();

      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': _limit.toString(),
      };

      final isAllSelected =
          (_selectedArea ?? "All").trim().toLowerCase() == "all";

      // ✅ send area only when not "All"
      if (!isAllSelected) {
        queryParams['area'] = (_selectedArea ?? "").trim();
      }
      if (_searchName.trim().isNotEmpty) {
        queryParams['name'] = _searchName.trim();
      }
      final uri = Uri.parse(
        '$baseUrl/allcust',
      ).replace(queryParameters: queryParams);

      if (kDebugMode) print("Fetching: $uri");

      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
      if (stale()) return;

      if (response.statusCode == 200) {
        final jsonData = json.decode(response.body);

        final List<dynamic> newUsers =
            (jsonData['users'] as List<dynamic>?) ?? [];

        if (page == 1) {
          final List<dynamic> apiAreas =
              (jsonData['areas'] as List<dynamic>?) ?? [];

          final fetchedAreas = [
            "All",
            ...apiAreas
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toSet(),
          ];

          // ✅ store the full list only from unfiltered response
          if (isAllSelected && fetchedAreas.length > 1) {
            _allAreas = List<String>.from(fetchedAreas);
          }

          // ✅ always keep dropdown showing full area list
          _areas =
              _allAreas.isNotEmpty
                  ? List<String>.from(_allAreas)
                  : fetchedAreas;
        }

        setState(() {
          _page = page;
          _users = [..._users, ...newUsers];
          _loadError = null;
          if (jsonData is Map && jsonData['total'] != null) {
            _serverTotal = asInt(jsonData['total'], fallback: _users.length);
          }

          if (newUsers.length < _limit) {
            _hasMore = false;
          }
        });
      } else if (response.statusCode == 401) {
        clearAuthAndNavigateToLogin();
        return;
      } else if (response.statusCode == 404) {
        if (page == 1) {
          setState(() {
            _users = [];
            _hasMore = false;
          });
        } else {
          setState(() {
            _hasMore = false;
          });
        }
      } else {
        throw Exception("Failed to load data: ${response.statusCode}");
      }
    } catch (e) {
      if (kDebugMode) print("Error fetching page $page: $e");
      if (!stale()) {
        setState(() {
          _loadError =
              e is TimeoutException
                  ? "Can't reach the server. Check your connection and try again."
                  : 'Could not load customers. Please try again.';
        });
      }
    } finally {
      if (!stale()) setState(() => _isPageLoading = false);
    }
  }

  @override
  void dispose() {
    detachResponsivePageSize();
    _searchDebounce?.cancel();
    super.dispose();
  }

  /// Area filter as a sheet (the chips row only shows what fits).
  Future<void> _openFilter() async {
    final picked = await showAppSheet<String>(
      context,
      builder:
          (c) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Area', style: AppType.h2),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in (_allAreas.isEmpty ? _areas : _allAreas))
                        AppChip(
                          label: a == 'All' ? 'All areas' : a,
                          selected: (_selectedArea ?? 'All') == a,
                          check: true,
                          onTap: () => Navigator.pop(c, a),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
    );
    if (picked != null && picked != _selectedArea) {
      setState(() => _selectedArea = picked);
      await _refreshAndFetchFirstPage();
    }
  }

  String get _companyName {
    final n = asText(_company.raw['comp_name'] ?? _company.raw['name']).trim();
    return n.isEmpty ? (_compCode ?? '') : n;
  }

  Widget _pickBanner(PickMode mode) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, 0),
    child: Container(
      key: const Key('pick-banner'),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: mode == PickMode.bill ? AppColors.amber50 : AppColors.teal50,
        borderRadius: BorderRadius.circular(AppRadius.input),
      ),
      child: Row(
        children: [
          Icon(
            mode == PickMode.bill
                ? PhosphorIconsRegular.receipt
                : PhosphorIconsRegular.shoppingCartSimple,
            size: 18,
            color:
                mode == PickMode.bill ? AppColors.amber700 : AppColors.teal700,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mode == PickMode.bill
                  ? 'Tap a customer to start a bill'
                  : 'Tap a customer to start an order',
              style: AppType.meta.copyWith(color: AppColors.ink900),
            ),
          ),
          IconButton(
            tooltip: 'Cancel',
            icon: const Icon(PhosphorIconsRegular.x, size: 18),
            onPressed: () => widget.pickMode?.value = null,
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final areas = _allAreas.isEmpty ? _areas : _allAreas;
    // While typing, the title and area chips step aside (still in the tree,
    // so the search field keeps its focus) and the list gets the room.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ScreenUtilInit(
      designSize: Size(375, 812),
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header, search and chips are always in the tree so the keyboard
              // cursor is never dropped when a refresh begins.
              Offstage(
                offstage: typing,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    12,
                    AppSpace.gutter,
                    0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_companyName.isNotEmpty)
                              Text(
                                _companyName,
                                style: AppType.meta.copyWith(fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            Text('Customers', style: AppType.h1),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.teal100,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '$_filteredResultsCount',
                          key: const Key('customer-count'),
                          semanticsLabel: '$_filteredResultsCount customers',
                          style: AppType.num(
                            AppType.meta.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.teal800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  typing ? 8 : 16,
                  AppSpace.gutter,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: AppSearchField(
                        fieldKey: const Key('customer-search'),
                        hint: 'Search name, area or phone',
                        onChanged: (value) {
                          setState(() => _searchName = value);
                          _searchDebounce?.cancel();
                          _searchDebounce = Timer(
                            const Duration(milliseconds: 400),
                            _refreshAndFetchFirstPage,
                          );
                        },
                        onClear: () {
                          _searchDebounce?.cancel();
                          setState(() => _searchName = '');
                          _refreshAndFetchFirstPage();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    SquareIconButton(
                      icon: PhosphorIconsRegular.slidersHorizontal,
                      tooltip: 'Filter by area',
                      size: 52,
                      background: AppColors.teal800,
                      iconColor: AppColors.surface,
                      bordered: false,
                      onPressed: _openFilter,
                    ),
                  ],
                ),
              ),
              Offstage(
                offstage: typing,
                child: SizedBox(
                  height: 50,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      14,
                      AppSpace.gutter,
                      0,
                    ),
                    itemCount: areas.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder:
                        (_, i) => AppChip(
                          label: areas[i] == 'All' ? 'All areas' : areas[i],
                          selected: (_selectedArea ?? 'All') == areas[i],
                          height: 36,
                          onTap: () async {
                            setState(() => _selectedArea = areas[i]);
                            await _refreshAndFetchFirstPage();
                          },
                        ),
                  ),
                ),
              ),
              if (widget.pickMode != null)
                ValueListenableBuilder<PickMode?>(
                  valueListenable: widget.pickMode!,
                  builder:
                      (_, mode, __) =>
                          mode == null
                              ? const SizedBox.shrink()
                              : _pickBanner(mode),
                ),
              SizedBox(height: typing ? 8 : 14),
              // Only the list area reacts to loading state.
              Expanded(
                child:
                    _isInitialLoading
                        ? const ListLoading()
                        : _loadError != null && _users.isEmpty
                        ? Center(
                          child: EmptyState(
                            image: AppArt.offline,
                            anim: AppArt.offlineAnim,
                            icon: PhosphorIconsRegular.cloudSlash,
                            title: "Couldn't load customers",
                            body: _loadError!,
                            actionLabel: 'Try again',
                            onAction: _refreshAndFetchFirstPage,
                          ),
                        )
                        : Stack(
                          children: [
                            RefreshIndicator(
                              onRefresh: _refreshAndFetchFirstPage,
                              child: NotificationListener<ScrollNotification>(
                                onNotification: (notification) {
                                  if (notification.metrics.pixels >=
                                      notification.metrics.maxScrollExtent -
                                          200) {
                                    _fetchNextPage();
                                  }
                                  return false;
                                },
                                child: ValueListenableBuilder<PickMode?>(
                                  valueListenable: widget.pickMode ?? _noPick,
                                  builder:
                                      (_, mode, __) => CustomerList(
                                        users: _users,
                                        searchName: '',
                                        selectedArea: 'All',
                                        billMode: _billMode,
                                        company: _company,
                                        pickMode: mode,
                                        onPicked:
                                            () => widget.pickMode?.value = null,
                                      ),
                                ),
                              ),
                            ),
                            // No customers (none yet, or none match): IMG-11.
                            if (_users.isEmpty && !_isPageLoading)
                              Center(
                                child: SingleChildScrollView(
                                  child: EmptyState(
                                    key: const Key('no-customers'),
                                    image: AppArt.noCustomers,
                                    icon: PhosphorIconsRegular.storefront,
                                    title: _searchName.trim().isEmpty && (_selectedArea ?? 'All') == 'All' ? 'No customers yet' : 'No customers match',
                                    body: _searchName.trim().isEmpty && (_selectedArea ?? 'All') == 'All'
                                        ? 'Customers from your company will show here.'
                                        : 'Try another name, area or phone.',
                                    imageSize: 120,
                                  ),
                                ),
                              ),
                            if (_isPageLoading)
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    bottom:
                                        16 +
                                        MediaQuery.paddingOf(context).bottom,
                                  ),
                                  child: const PageLoadingIndicator(),
                                ),
                              ),
                          ],
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
