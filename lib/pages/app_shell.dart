// §5 navigation: icon-only bottom nav Home · Customers · History · Insights.
// Settings is the gear on Home; New order / New bill come from the Home tiles
// and the customer card, only for the modules the company has.
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/pages/history_tab.dart';
import 'package:ezbiz/pages/home.dart';
import 'package:ezbiz/pages/home_dashboard.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

enum ShellTab { home, customers, history, insights }

/// What the Customers tab starts when a customer is chosen from a Home tile.
enum PickMode { order, bill }

/// Lets tab content switch tabs (Home tiles → Customers, "See all" → History).
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.select, required this.pickMode, required super.child});

  final void Function(ShellTab tab, {PickMode? pick}) select;
  final ValueNotifier<PickMode?> pickMode;

  static ShellScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope oldWidget) => false;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = ShellTab.home});

  final ShellTab initialTab;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late ShellTab _tab = widget.initialTab;
  final _pickMode = ValueNotifier<PickMode?>(null);
  // Tabs are built the first time they are opened, then kept alive.
  late final Set<ShellTab> _built = {_tab};
  CompanyInfo _company = CompanyInfo.ordersOnly;

  @override
  void initState() {
    super.initState();
    CompanyInfo.load().then((c) {
      if (mounted) setState(() => _company = c);
    });
  }

  @override
  void dispose() {
    _pickMode.dispose();
    super.dispose();
  }

  void _select(ShellTab tab, {PickMode? pick}) {
    _pickMode.value = pick;
    setState(() {
      _tab = tab;
      _built.add(tab);
    });
  }

  Widget _page(ShellTab t) => switch (t) {
        ShellTab.home => const HomeDashboard(),
        ShellTab.customers => UserDataPage(pickMode: _pickMode),
        ShellTab.history => HistoryTab(showBills: _company.hasBills, showOrders: _company.hasOrders || !_company.hasBills),
        ShellTab.insights => const InsightsPlaceholder(),
      };

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return ShellScope(
      select: _select,
      pickMode: _pickMode,
      child: PopScope(
        canPop: _tab == ShellTab.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _select(ShellTab.home);
        },
        child: Scaffold(
          // Each tab page handles the keyboard itself; resizing here too would
          // take the keyboard's height off twice.
          resizeToAvoidBottomInset: false,
          backgroundColor: AppColors.ground,
          body: Stack(children: [
            Positioned.fill(
              child: IndexedStack(
                index: _tab.index,
                children: [
                  for (final t in ShellTab.values)
                    _built.contains(t)
                        ? _TabBody(child: _page(t))
                        : const SizedBox.shrink(),
                ],
              ),
            ),
            // The nav hides while the keyboard is up so it never covers a field.
            if (bottomInset == 0)
              Positioned(
                left: AppSpace.gutter,
                right: AppSpace.gutter,
                bottom: 20 + MediaQuery.paddingOf(context).bottom,
                child: BottomNav(items: BottomNav.defaultItems, index: _tab.index, onTap: (i) => _select(ShellTab.values[i])),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Leaves room at the bottom for the floating nav (64 dp + 20 dp + gap).
class _TabBody extends StatelessWidget {
  const _TabBody({required this.child});
  final Widget child;

  static const navSpace = 96.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom > 0;
    return MediaQuery(
      data: mq.copyWith(padding: mq.padding.copyWith(bottom: keyboard ? mq.padding.bottom : mq.padding.bottom + navSpace)),
      child: child,
    );
  }
}

/// Insights arrives in stage 5 (GET /insights); until then a calm placeholder.
class InsightsPlaceholder extends StatelessWidget {
  const InsightsPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        key: const Key('insights-placeholder'),
        padding: EdgeInsets.fromLTRB(AppSpace.gutter, 12, AppSpace.gutter, MediaQuery.paddingOf(context).bottom),
        children: [
          Text('Insights', style: AppType.h1),
          const SizedBox(height: 4),
          Text('Sales trends, best months and top items', style: AppType.body.copyWith(color: AppColors.ink500)),
          const SizedBox(height: 40),
          const EmptyState(
            image: 'assets/images/insights_empty.webp',
            icon: PhosphorIconsRegular.chartBar,
            title: 'Coming soon',
            body: 'Charts of your sales will appear here in the next update.',
          ),
        ],
      ),
    );
  }
}
