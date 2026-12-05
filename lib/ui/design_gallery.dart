// Debug-only "Design gallery" (design_spec.md §4): every component of the
// redesign in every state, with a reduce-motion switch. Not exported from
// ui.dart; the route is wired in main.dart behind kDebugMode.
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'ui.dart';

class DesignGalleryPage extends StatefulWidget {
  const DesignGalleryPage({super.key});

  static const routeName = '/design-gallery';

  @override
  State<DesignGalleryPage> createState() => _DesignGalleryPageState();
}

class _DesignGalleryPageState extends State<DesignGalleryPage> {
  bool _reduceMotion = false;
  int _tabLight = 0;
  int _tabDark = 1;
  int _chip = 0;
  num _qtySmall = 2;
  num _qtyBig = 3;
  num _addA = 0;
  num _addB = 2;
  int _nav = 0;
  int _swipeKey = 0;

  static const _colors = <String, Color>{
    'teal900': AppColors.teal900,
    'teal800': AppColors.teal800,
    'teal700': AppColors.teal700,
    'teal600': AppColors.teal600,
    'teal500': AppColors.teal500,
    'teal400': AppColors.teal400,
    'teal300': AppColors.teal300,
    'teal200': AppColors.teal200,
    'teal100': AppColors.teal100,
    'teal50': AppColors.teal50,
    'amber700': AppColors.amber700,
    'amber600': AppColors.amber600,
    'amber500': AppColors.amber500,
    'amber400': AppColors.amber400,
    'amber200': AppColors.amber200,
    'amber100': AppColors.amber100,
    'amber50': AppColors.amber50,
    'ink900': AppColors.ink900,
    'ink700': AppColors.ink700,
    'ink500': AppColors.ink500,
    'ink400': AppColors.ink400,
    'logoGrey': AppColors.logoGrey,
    'line': AppColors.line,
    'lineSoft': AppColors.lineSoft,
    'ground': AppColors.ground,
    'surface': AppColors.surface,
    'surfaceAlt': AppColors.surfaceAlt,
    'dangerText': AppColors.dangerText,
    'dangerBorder': AppColors.dangerBorder,
    'dangerBg': AppColors.dangerBg,
    'infoText': AppColors.infoText,
    'infoBg': AppColors.infoBg,
    'warningText': AppColors.warningText,
    'warningBg': AppColors.warningBg,
  };

  static final _types = <String, TextStyle>{
    'moneyHero 40/46': AppType.moneyHero,
    'h1 26/32': AppType.h1,
    'h2 20/26': AppType.h2,
    'h3 17/22': AppType.h3,
    'title 15/20': AppType.title,
    'body 14/21': AppType.body,
    'meta 12/16': AppType.meta,
    'label 12/16': AppType.label,
    'OVERLINE 11/14': AppType.overline,
    'button lg 16/20': AppType.buttonLg.copyWith(color: AppColors.ink900),
    'button md 14/18': AppType.buttonMd.copyWith(color: AppColors.ink900),
  };

  static const _names = ['DOLO 650', '3 PLY SURGICAL MASK', 'SUGAR', 'RICE', 'CASH', '2020', 'Paracetamol tablets', 'ഉപ്പ് പൊടി'];

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(disableAnimations: _reduceMotion || mq.disableAnimations),
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            ScreenHeader(
              overline: 'Debug',
              title: 'Design gallery',
              onBack: Navigator.of(context).canPop() ? () => Navigator.of(context).maybePop() : null,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 4),
              child: Row(children: [
                Expanded(child: Text('Reduce motion', style: AppType.title)),
                Switch(key: const Key('gallery-reduce-motion'), value: _reduceMotion, onChanged: (v) => setState(() => _reduceMotion = v)),
              ]),
            ),
            Expanded(
              child: ListView(
                key: const Key('gallery-list'),
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 8, AppSpace.gutter, 40),
                children: _sections(context),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context) => [
        _Section('Colours', Wrap(spacing: 8, runSpacing: 8, children: [for (final e in _colors.entries) _Swatch(e.key, e.value)])),
        _Section('Type scale', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in _types.entries) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(e.key, style: e.value)),
        ])),
        _Section('AmountText', Wrap(spacing: 20, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: const [
          AmountText(214890.5, size: 40),
          AmountText(1234.05, size: 18),
          AmountText(-1500.5, size: 18, color: AppColors.dangerText),
          AmountText(482000, compact: true, size: 22),
          AmountText(31400, compact: true, size: 22),
          AmountText(12500000, compact: true, size: 22),
          AmountText(-31400, compact: true, size: 22),
          AmountText(999.99, showPaise: false, size: 18),
        ])),
        _Section('AppButton', Column(children: [
          for (final size in AppButtonSize.values)
            for (final v in AppButtonVariant.values) ...[
              Row(children: [
                Expanded(child: AppButton(label: '${v.name} ${size.name}', variant: v, size: size, icon: PhosphorIconsRegular.check, onPressed: () {})),
                const SizedBox(width: 8),
                Expanded(child: AppButton(label: 'Disabled', variant: v, size: size, onPressed: null)),
                const SizedBox(width: 8),
                Expanded(child: AppButton(label: 'Loading', variant: v, size: size, loading: true, onPressed: () {})),
              ]),
              const SizedBox(height: 8),
            ],
          AppButton(label: 'Save bill', trailing: '₹2,14,890.50', trailingIcon: PhosphorIconsBold.arrowRight, onPressed: () {}),
          const SizedBox(height: 8),
          AppButton(label: 'Save bill', size: AppButtonSize.md, variant: AppButtonVariant.accent, trailing: '₹200.01', onPressed: () {}),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: AppButton(label: 'Retry', expand: false, size: AppButtonSize.md, variant: AppButtonVariant.secondary, onPressed: () {})),
        ])),
        _Section('SquareIconButton', Row(children: [
          SquareIconButton(icon: PhosphorIconsRegular.caretLeft, tooltip: 'Back', onPressed: () {}),
          const SizedBox(width: 10),
          SquareIconButton(icon: PhosphorIconsRegular.bell, tooltip: 'Notifications', badge: true, onPressed: () {}),
          const SizedBox(width: 10),
          SquareIconButton(icon: PhosphorIconsRegular.gear, tooltip: 'Settings', onPressed: null),
        ])),
        const _Section('AppSearchField', AppSearchField(hint: 'Search 2,181 items')),
        _Section('AppTextField', Column(children: const [
          AppTextField(label: 'Customer name', hint: 'Tap to focus'),
          SizedBox(height: 12),
          AppTextField(label: 'Phone', hint: '10 digits', optional: true, prefixIcon: PhosphorIconsRegular.phone),
          SizedBox(height: 12),
          AppTextField(label: 'Phone', error: 'Enter 10 digits'),
          SizedBox(height: 12),
          AppTextField(label: 'Rate', hint: '0.00', prefixText: '₹', keyboardType: TextInputType.number),
          SizedBox(height: 12),
          AppTextField(label: 'Discount', hint: '0', suffixText: '%', keyboardType: TextInputType.number),
          SizedBox(height: 12),
          AppTextField(label: 'Disabled', hint: 'Not editable', enabled: false),
        ])),
        _Section('AppChip', Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, l) in const ['Today', 'Yesterday', 'This week', 'This month'].indexed)
            AppChip(label: l, selected: _chip == i, check: true, onTap: () => setState(() => _chip = i)),
          const AppChip(label: 'Filters', count: 3),
          const AppChip(label: 'Credit', selected: true, count: 12),
        ])),
        _Section('StatusBadge', Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in const ['Pending', 'Billed', 'Cash', 'Credit', 'Retail', 'UPI', 'Cancelled', 'Draft']) StatusBadge.forStatus(s),
          const StatusBadge('Retail', tone: BadgeTone.amber, square: true),
          const StatusBadge('Wholesale', tone: BadgeTone.teal, square: true),
        ])),
        const _Section('StockPill', Wrap(spacing: 8, children: [StockPill(-35), StockPill(0), StockPill(120)])),
        _Section('SegmentedTabs', Column(children: [
          SegmentedTabs(labels: const ['Day', 'Week', 'Month'], index: _tabLight, onChanged: (i) => setState(() => _tabLight = i)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(gradient: AppGradients.tealPanel, borderRadius: BorderRadius.circular(AppRadius.card)),
            child: SegmentedTabs(labels: const ['Bills', 'Items', 'Customers'], index: _tabDark, dark: true, onChanged: (i) => setState(() => _tabDark = i)),
          ),
        ])),
        _Section('QtyStepper', Row(children: [
          QtyStepper(qty: _qtySmall, onMinus: _qtySmall > 0 ? () => setState(() => _qtySmall--) : null, onPlus: () => setState(() => _qtySmall++)),
          const Spacer(),
          QtyStepper(qty: _qtyBig, big: true, onMinus: _qtyBig > 0 ? () => setState(() => _qtyBig--) : null, onPlus: () => setState(() => _qtyBig++)),
        ])),
        _Section('AddButton', Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          AddButton(qty: _addA, itemName: 'DOLO 650', onAdd: () => setState(() => _addA = 1), onMinus: () => setState(() => _addA--), onPlus: () => setState(() => _addA++)),
          AddButton(qty: _addB, itemName: 'SUGAR', onAdd: () => setState(() => _addB = 1), onMinus: () => setState(() => _addB--), onPlus: () => setState(() => _addB++)),
        ])),
        _Section('CartBar', Column(children: [
          CartBar(lines: (_addA + _addB).toInt(), units: _addA + _addB, total: _addA * 32.5 + _addB * 46, onAction: () => showAppSnackbar(context, 'Review tapped')),
          const SizedBox(height: 10),
          const CartBar(lines: 1, units: 1, total: 10, onAction: null, actionLabel: 'Save', enabled: false),
        ])),
        _Section('BottomNav', BottomNav(items: BottomNav.defaultItems, index: _nav, onTap: (i) => setState(() => _nav = i))),
        const _Section('TodayCard', TodayCard(
          amount: 214890.5,
          dateLabel: 'Wed, 4 Dec',
          trendPercent: 12.4,
          stats: [
            TodayStat(label: 'Bills', value: '38'),
            TodayStat(label: 'Collected', value: '₹1.9L', dot: true),
            TodayStat(label: 'Due', value: '₹24.9k'),
          ],
        )),
        _Section('QuickTile', Row(children: [
          Expanded(child: QuickTile(title: 'New bill', hint: 'Start a sale', icon: PhosphorIconsRegular.plus, tone: QuickTileTone.amber, onTap: () {})),
          const SizedBox(width: 10),
          Expanded(child: QuickTile(title: 'Customers', hint: '214 saved', icon: PhosphorIconsRegular.users, onTap: () {})),
        ])),
        const _Section('WeekColumns', WeekColumns(values: [12000, 8000, 0, 45000, 30000, 25000, 61000], labels: ['M', 'T', 'W', 'T', 'F', 'S', 'S'], highlight: 6)),
        _Section('SwipeToConfirm', Column(children: [
          SwipeToConfirm(
            key: ValueKey(_swipeKey),
            label: 'Swipe to save',
            semanticAction: 'Save bill',
            confirmTitle: 'Save this bill?',
            onConfirmed: () => showAppSnackbar(context, 'Bill saved', icon: PhosphorIconsRegular.checkCircle),
          ),
          const SizedBox(height: 8),
          const SwipeToConfirm(label: 'Disabled', enabled: false, onConfirmed: _noop),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => setState(() => _swipeKey++), child: const Text('Reset swipe'))),
        ])),
        const _Section('EmptyState', AppCard(
          child: EmptyState(title: 'No bills yet', body: 'Bills you save show up here.', icon: PhosphorIconsRegular.receipt, actionLabel: 'New bill', onAction: _noop),
        )),
        const _Section('SkeletonList', SkeletonList(count: 3, padding: EdgeInsets.zero)),
        _Section('Snackbar and sheet', Row(children: [
          Expanded(
            child: AppButton(
              label: 'Snackbar',
              size: AppButtonSize.md,
              variant: AppButtonVariant.secondary,
              onPressed: () => showAppSnackbar(context, 'Bill saved', icon: PhosphorIconsRegular.checkCircle),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(
              label: 'Sheet',
              size: AppButtonSize.md,
              variant: AppButtonVariant.secondary,
              onPressed: () => showAppSheet<void>(
                context,
                builder: (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Bottom sheet', style: AppType.h2),
                  const SizedBox(height: 6),
                  Text('Radius 28 top, 40×5 grabber, 20 dp sides.', style: AppType.body),
                  const SizedBox(height: 18),
                  AppButton(label: 'Close', onPressed: () => Navigator.pop(c)),
                ]),
              ),
            ),
          ),
        ])),
        const _Section('SectionHeader', SectionHeader('Recent bills', action: 'See all', onAction: _noop)),
        _Section('MonogramTile', Wrap(spacing: 10, runSpacing: 10, children: [
          for (final n in _names)
            Column(mainAxisSize: MainAxisSize.min, children: [
              MonogramTile(n),
              const SizedBox(height: 4),
              SizedBox(width: 64, child: Text(n, style: AppType.meta.copyWith(fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center)),
            ]),
        ])),
        const _Section('BrandLogo', Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          BrandLogo(size: 32),
          SizedBox(width: 12),
          BrandLogo(size: 48),
          SizedBox(width: 12),
          BrandLogo(size: 96),
        ])),
      ];
}

void _noop() {}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sectionGap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title.toUpperCase(), style: AppType.overline),
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color);

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final hex = '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return SizedBox(
      width: 96,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(height: 40, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line))),
        const SizedBox(height: 4),
        Text(name, style: AppType.meta.copyWith(fontSize: 11, color: AppColors.ink900)),
        Text(hex, style: AppType.num(AppType.meta.copyWith(fontSize: 10))),
      ]),
    );
  }
}
