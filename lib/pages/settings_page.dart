// Settings (opened from the gear on Home). Stage 4 brings the full printer
// card and test-print grid (§6.14); this session: profile with Sign out, and
// rows to the existing printer, stock and new-customer screens.
import 'package:ezbiz/HomeWidgets/logout_dialog.dart';
import 'package:ezbiz/billing/company.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:ezbiz/pages/bill_settings_page.dart';
import 'package:ezbiz/pages/create_cus.dart';
import 'package:ezbiz/pages/stock.dart';
import 'package:ezbiz/ui/ui.dart';
import 'package:ezbiz/ui/design_gallery.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _user = '';
  String _compCode = '';
  CompanyInfo _company = CompanyInfo.ordersOnly;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final company = await CompanyInfo.load();
    if (!mounted) return;
    setState(() {
      _user = prefs.getString('user_name') ?? '';
      _compCode = prefs.getString('comp_code') ?? '';
      _company = company;
    });
  }

  String get _companyName {
    final n = asText(_company.raw['comp_name'] ?? _company.raw['name']).trim();
    return n.isEmpty ? _compCode : n;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
          children: [
            ScreenHeader(title: 'Settings', onBack: () => Navigator.maybePop(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 18, AppSpace.gutter, 0),
              child: AppCard(
                key: const Key('settings-profile'),
                radius: 22,
                child: Row(children: [
                  MonogramTile(_user.isEmpty ? '?' : _user, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_user, style: AppType.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text([if (_companyName.isNotEmpty) _companyName, if (_user.isNotEmpty) _user].join(' · '), style: AppType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  AppButton(
                    key: const Key('settings-sign-out'),
                    label: 'Sign out',
                    icon: PhosphorIconsRegular.signOut,
                    variant: AppButtonVariant.destructive,
                    size: AppButtonSize.md,
                    expand: false,
                    onPressed: () => showLogoutConfirmationDialog(context),
                  ),
                ]),
              ),
            ),
            if (_company.hasBills) ...[
              _section('PRINTER'),
              _row(
                key: const Key('settings-printer'),
                icon: PhosphorIconsRegular.printer,
                title: 'Printer and bill logo',
                hint: 'Receipt printer, paper width, logo, test prints',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillSettingsPage())),
              ),
            ],
            _section('CATALOGUE AND CUSTOMERS'),
            _row(
              key: const Key('settings-stock'),
              icon: PhosphorIconsRegular.package,
              title: 'Stock',
              hint: 'Stock and value of every item',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StockPage(compCode: _compCode, custType: 'R'))),
            ),
            const SizedBox(height: 10),
            _row(
              key: const Key('settings-new-customer'),
              icon: PhosphorIconsRegular.userPlus,
              title: 'New customer',
              hint: 'Add a customer to your list',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateCustomerPage())),
            ),
            // Debug builds only: every component in every state.
            if (kDebugMode) ...[
              _section('DEVELOPER'),
              _row(
                key: const Key('settings-design-gallery'),
                icon: PhosphorIconsRegular.palette,
                title: 'Design gallery',
                hint: 'Debug builds only',
                onTap: () => Navigator.pushNamed(context, DesignGalleryPage.routeName),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 24, AppSpace.gutter, 10),
        child: Text(t, style: AppType.overline),
      );

  Widget _row({Key? key, required IconData icon, required String title, required String hint, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
        child: AppCard(
          key: key,
          padding: const EdgeInsets.all(14),
          onTap: onTap,
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.teal50, borderRadius: BorderRadius.circular(AppRadius.tile)),
              child: Icon(icon, size: 22, color: AppColors.teal700),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppType.title),
                const SizedBox(height: 2),
                Text(hint, style: AppType.meta.copyWith(fontWeight: FontWeight.w500), maxLines: 2),
              ]),
            ),
            const Icon(PhosphorIconsRegular.caretRight, size: 18, color: AppColors.ink400),
          ]),
        ),
      );
}
