// WCAG 2.x contrast (1.4.3, level AA) for every text-colour / background pair
// the app actually draws. Relative luminance uses sRGB linearisation; any
// translucent colour (text or overlay) is first composited over the real
// background it sits on. Text is "large" at >= 24 px, or >= 18.66 px and bold
// (w700+), worked out from the TextStyle the widget really uses; large text
// needs 3.0, everything else 4.5. Gradients are checked at every stop.
//
// Exempt (WCAG 1.4.3 "incidental" text, so not listed as pairs):
// - Disabled controls: lineSoft fill + ink400 text (Elevated/Filled/Outlined/
//   Text buttons, AppButton, SwipeToConfirm), the bill-settings card button
//   with no onTap (0xB3FFFFFF on tealPanel), disabled printer test tiles
//   (ink400 on surface), future (unselectable) days in the date-range sheet
//   (ink400), disabled fields in userdetail / edit order (ink500 on ground),
//   CartBar action when disabled (ink900 on 0x33FFFFFF over tealPanel).
// - Pure decoration: the "›››" swipe hint (0x99FFFFFF on tealPanel).
// - Debug-only DesignGalleryPage swatch labels (route exists in debug only).
// - Dead code not reachable from the app: welcome.dart, app_drawer.dart,
//   area_dropdown.dart, area_filter_pills.dart, cust_type.dart,
//   user_header.dart; order_pdf.dart prints on paper, not screen.
import 'dart:math' as math;

import 'package:ezbiz/theme/tokens.dart';
import 'package:ezbiz/ui/basics.dart' show AmountText;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

double _lin(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double luminance(Color c) => 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

/// [top] alpha-composited over an opaque [bottom] (source-over, sRGB).
Color over(Color top, Color bottom) {
  assert(bottom.a == 1.0, 'composite over an opaque background');
  final a = top.a;
  return Color.from(alpha: 1, red: top.r * a + bottom.r * (1 - a), green: top.g * a + bottom.g * (1 - a), blue: top.b * a + bottom.b * (1 - a));
}

/// WCAG ratio; a translucent [fg] is composited over [bg] first.
double contrast(Color fg, Color bg) {
  final f = luminance(over(fg, bg)), b = luminance(bg);
  return (math.max(f, b) + 0.05) / (math.min(f, b) + 0.05);
}

String hex(Color c) => (c.toARGB32() & (c.a == 1 ? 0xFFFFFF : 0xFFFFFFFF)).toRadixString(16).toUpperCase().padLeft(c.a == 1 ? 6 : 8, '0');

class Pair {
  Pair(this.name, this.fg, this.bg, this.style);

  final String name;
  final Color fg;
  final Color bg;
  final TextStyle style;

  double get size => style.fontSize ?? 14;
  FontWeight get weight => style.fontWeight ?? FontWeight.w400;
  bool get large => size >= 24 || (size >= 18.66 && weight.value >= 700);
  double get min => large ? 3.0 : 4.5;
  double get ratio => contrast(fg, bg);
  bool get passes => ratio >= min;
}

/// One pair per gradient stop; [overlay] (translucent) is composited over
/// each stop first.
List<Pair> stops(String name, Color fg, List<Color> colors, TextStyle style, {Color? overlay}) {
  final labels = colors.length == 2 ? ['top', 'bottom'] : [for (var i = 0; i < colors.length; i++) 'stop$i'];
  return [
    for (var i = 0; i < colors.length; i++) Pair('$name @${labels[i]}', fg, overlay == null ? colors[i] : over(overlay, colors[i]), style),
  ];
}

// Styles exactly as the widgets build them.
final _meta = AppType.meta;
final _meta9 = AppType.meta.copyWith(fontSize: 9);
final _meta9b = AppType.meta.copyWith(fontSize: 9, fontWeight: FontWeight.w700);
final _meta10b = AppType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w700);
final _meta10x = AppType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800);
final _meta11 = AppType.meta.copyWith(fontSize: 11);
final _meta11b = AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700);
final _meta11x = AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800);
final _metaB = AppType.meta.copyWith(fontWeight: FontWeight.w700);
final _meta13 = AppType.meta.copyWith(fontSize: 13);
final _meta13b = AppType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700);
final _meta13x = AppType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w800);
final _body = AppType.body;
final _body14x = AppType.body.copyWith(fontWeight: FontWeight.w800);
final _title = AppType.title;
final _titleX = AppType.title.copyWith(fontWeight: FontWeight.w800);
final _btn = AppType.buttonMd;
TextStyle _amt(double size) => TextStyle(fontSize: size, fontWeight: FontWeight.w800);
TextStyle _sym(double size) => TextStyle(fontSize: size * 0.55, fontWeight: FontWeight.w800); // ₹ and .paise
TextStyle _mono(double size) => TextStyle(fontSize: size * 0.32, fontWeight: FontWeight.w800);

const _white = AppColors.surface;

/// Every pair asserted.
final List<Pair> pairs = [..._used, ..._fixed];

final List<Pair> _used = [
  // ---- Theme defaults (app_theme.dart) ----
  Pair('Body ink700 on surface (cards, dialogs)', AppColors.ink700, AppColors.surface, _body),
  Pair('Body ink700 on ground', AppColors.ink700, AppColors.ground, _body),
  Pair('Title ink900 on surface', AppColors.ink900, AppColors.surface, _title),
  Pair('AppBar/page h2 ink900 on ground', AppColors.ink900, AppColors.ground, AppType.h2),
  Pair('Meta ink500 on surface (list subtitles, hints)', AppColors.ink500, AppColors.surface, _meta),
  Pair('Meta ink500 on ground (day headers, greeting)', AppColors.ink500, AppColors.ground, _meta),
  Pair('Overline ink500 on ground (section titles)', AppColors.ink500, AppColors.ground, AppType.overline),
  Pair('Overline ink500 on surface (cards)', AppColors.ink500, AppColors.surface, AppType.overline),
  Pair('Popup menu ink900 on surface', AppColors.ink900, AppColors.surface, _body),
  Pair('Input label ink500 inside fill surfaceAlt', AppColors.ink500, AppColors.surfaceAlt, _body),
  Pair('Floating label teal700 on surfaceAlt', AppColors.teal700, AppColors.surfaceAlt, AppType.label),
  Pair('Input text ink900 on surfaceAlt', AppColors.ink900, AppColors.surfaceAlt, _title),
  Pair('Placeholder ink400 on input fill surfaceAlt', AppColors.ink400, AppColors.surfaceAlt, _body),
  Pair('Placeholder ink400 on surface (search, focused field)', AppColors.ink400, AppColors.surface, _body),
  Pair('Field error dangerText on surface', AppColors.dangerText, AppColors.surface, _meta),
  Pair('Field error dangerText on ground', AppColors.dangerText, AppColors.ground, _meta),
  Pair('Snackbar text white on ink900', _white, AppColors.ink900, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Snackbar action amber400 on ink900', AppColors.amber400, AppColors.ink900, _btn),
  Pair('Tooltip white on ink900', _white, AppColors.ink900, _meta),
  Pair('Badge theme ink900 on amber500', AppColors.ink900, AppColors.amber500, _meta11x),
  Pair('Elevated/Filled button white on teal700', _white, AppColors.teal700, _btn),
  Pair('FAB / date-picker header white on teal700', _white, AppColors.teal700, AppType.h2),
  Pair('Outlined/Text button teal700 on surface', AppColors.teal700, AppColors.surface, _btn),
  Pair('Text button teal700 on ground', AppColors.teal700, AppColors.ground, _btn),
  Pair('Chip theme ink700 on surface', AppColors.ink700, AppColors.surface, _meta13),
  Pair('Chip theme selected white on teal700', _white, AppColors.teal700, _meta13),
  Pair('Date picker range ink900 on teal100', AppColors.ink900, AppColors.teal100, _body),
  Pair('Tab selected teal700 on ground', AppColors.teal700, AppColors.ground, _btn),
  Pair('Tab unselected ink500 on ground', AppColors.ink500, AppColors.ground, _btn),

  // ---- AppButton (md is the smaller size; lg 16 px is not large either) ----
  ...stops('AppButton primary white on primaryButton', _white, AppGradients.primaryButton.colors, _btn),
  ...stops('AppButton accent ink900 on amberCta', AppColors.ink900, AppGradients.amberCta.colors, _btn),
  Pair('AppButton secondary teal700 on surface', AppColors.teal700, AppColors.surface, _btn),
  Pair('AppButton destructive dangerText on dangerBg', AppColors.dangerText, AppColors.dangerBg, _btn),
  Pair('AppButton ghost teal700 on ground', AppColors.teal700, AppColors.ground, _btn),

  // ---- AppTextField / AppSearchField ----
  Pair('Field label ink700 on surface', AppColors.ink700, AppColors.surface, AppType.label),
  Pair('Field label ink700 on ground', AppColors.ink700, AppColors.ground, AppType.label),
  Pair('Field label focused teal700 on surface', AppColors.teal700, AppColors.surface, AppType.label),
  Pair('Field label error dangerText on ground', AppColors.dangerText, AppColors.ground, AppType.label),
  Pair('"(optional)" ink400 on surface', AppColors.ink400, AppColors.surface, AppType.label.copyWith(fontWeight: FontWeight.w500)),
  Pair('"(optional)" ink400 on ground', AppColors.ink400, AppColors.ground, AppType.label.copyWith(fontWeight: FontWeight.w500)),
  Pair('Prefix text ₹ ink400 on surfaceAlt', AppColors.ink400, AppColors.surfaceAlt, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Suffix text ink400 on surfaceAlt', AppColors.ink400, AppColors.surfaceAlt, _body.copyWith(fontWeight: FontWeight.w700)),
  Pair('Suffix text focused teal700 on surface', AppColors.teal700, AppColors.surface, _body.copyWith(fontWeight: FontWeight.w700)),
  Pair('Search text ink900 on surface', AppColors.ink900, AppColors.surface, _body),

  // ---- AppChip ----
  Pair('AppChip selected white on teal700', _white, AppColors.teal700, _meta13b),
  Pair('AppChip unselected ink700 on surface', AppColors.ink700, AppColors.surface, _meta13),
  Pair('AppChip count ink900 on amber500', AppColors.ink900, AppColors.amber500, _meta11x),

  // ---- StatusBadge / StockPill / order_detail chips ----
  Pair('Badge teal800 on teal100', AppColors.teal800, AppColors.teal100, _meta11b),
  Pair('Badge amber700 on amber100', AppColors.amber700, AppColors.amber100, _meta11b),
  Pair('Badge infoText on infoBg', AppColors.infoText, AppColors.infoBg, _meta11b),
  Pair('Badge dangerText on dangerBg', AppColors.dangerText, AppColors.dangerBg, _meta11b),
  Pair('Badge neutral ink700 on lineSoft', AppColors.ink700, AppColors.lineSoft, _meta11b),
  Pair('Square tag WHOLESALE amber700 on amber100', AppColors.amber700, AppColors.amber100, _meta10x),
  Pair('Square tag code ink700 on lineSoft', AppColors.ink700, AppColors.lineSoft, _meta10x),
  Pair('% OFF chip teal800 on teal100', AppColors.teal800, AppColors.teal100, _meta11x),
  Pair('Customers count pill teal800 on teal100', AppColors.teal800, AppColors.teal100, _metaB),

  // ---- SegmentedTabs ----
  Pair('Segmented selected ink900 on white thumb', AppColors.ink900, AppColors.surface, _meta13x),
  Pair('Segmented unselected ink500 on segmentTrack', AppColors.ink500, AppColors.segmentTrack, _meta13b),
  ...stops('Segmented dark unselected 0xE6FFFFFF on 0x2E000000 over tealPanel', const Color(0xE6FFFFFF), [for (final c in AppGradients.tealPanel.colors) over(const Color(0x2E000000), c)], _meta13b),

  // ---- InfoBanner, pick-mode banner, customer bar ----
  Pair('InfoBanner teal800 on teal50', AppColors.teal800, AppColors.teal50, _meta),
  Pair('InfoBanner warning amberNoteText on amber50', AppColors.amberNoteText, AppColors.amber50, _meta),
  Pair('InfoBanner action teal700 on teal50', AppColors.teal700, AppColors.teal50, _btn),
  Pair('InfoBanner action teal700 on amber50', AppColors.teal700, AppColors.amber50, _btn),
  Pair('Pick-mode banner ink900 on teal50', AppColors.ink900, AppColors.teal50, _meta),
  Pair('Pick-mode banner ink900 on amber50', AppColors.ink900, AppColors.amber50, _meta),
  Pair('Customer bar teal900 on teal50', AppColors.teal900, AppColors.teal50, _title.copyWith(fontSize: 14)),
  Pair('Printer note infoText on infoBg', AppColors.infoText, AppColors.infoBg, _meta.copyWith(fontWeight: FontWeight.w500)),
  Pair('Date error dangerText on dangerBg', AppColors.dangerText, AppColors.dangerBg, _metaB),

  // ---- Headers, empty states, sections ----
  Pair('SectionHeader title ink900 on surface', AppColors.ink900, AppColors.surface, _titleX),
  Pair('SectionHeader link teal700 on surface', AppColors.teal700, AppColors.surface, _meta13b),
  Pair('SectionHeader link teal700 on ground', AppColors.teal700, AppColors.ground, _meta13b),
  Pair('EmptyState title ink900 on ground', AppColors.ink900, AppColors.ground, AppType.h3),
  Pair('EmptyState body ink500 on ground', AppColors.ink500, AppColors.ground, _body),
  Pair('EmptyState body ink500 on surface (sheets)', AppColors.ink500, AppColors.surface, _body),
  Pair('Bill settings section trailing ink400 on ground', AppColors.ink400, AppColors.ground, _meta11),
  Pair('Port helper ink400 on surface', AppColors.ink400, AppColors.surface, _meta.copyWith(fontWeight: FontWeight.w500)),
  Pair('Printer test tile label ink900 on surface', AppColors.ink900, AppColors.surface, _meta11b),

  // ---- TodayCard (Home) ----
  ...stops('Today overline white on todayCard', _white, AppGradients.todayCard.colors, AppType.overline),
  ...stops('Today stat label white on todayCard', _white, AppGradients.todayCard.colors, _meta11),
  ...stops('Today stat value white on todayCard', _white, AppGradients.todayCard.colors, AppType.h3.copyWith(fontSize: 18, fontWeight: FontWeight.w800)),
  ...stops('Today amount white on todayCard', _white, AppGradients.todayCard.colors, _amt(40)),
  ...stops('Today paise 0xB8FFFFFF on todayCard (22 px bold)', const Color(0xB8FFFFFF), AppGradients.todayCard.colors, _sym(40)),

  // ---- QuickTile ----
  ...stops('QuickTile title ink900 on tealTile', AppColors.ink900, AppGradients.tealTile.colors, _titleX),
  ...stops('QuickTile hint ink700 on tealTile', AppColors.ink700, AppGradients.tealTile.colors, _meta.copyWith(fontWeight: FontWeight.w500)),
  ...stops('QuickTile title ink900 on amberTile', AppColors.ink900, AppGradients.amberTile.colors, _titleX),
  ...stops('QuickTile hint ink700 on amberTile', AppColors.ink700, AppGradients.amberTile.colors, _meta.copyWith(fontWeight: FontWeight.w500)),

  // ---- Week card (Home) ----
  Pair('Week amount ink900 on surface', AppColors.ink900, AppColors.surface, _amt(20)),
  Pair('Week trend up teal800 on surface', AppColors.teal800, AppColors.surface, _metaB),
  Pair('Week trend down dangerText on surface', AppColors.dangerText, AppColors.surface, _metaB),
  Pair('Week value pill white on ink900', _white, AppColors.ink900, _meta10x),
  Pair('Week day label ink400 on surface', AppColors.ink400, AppColors.surface, _meta11),
  Pair('Week day label highlight amber700 on surface', AppColors.amber700, AppColors.surface, _meta11x),

  // ---- Charts / KpiTile (Insights) ----
  Pair('Chart axis ink400 on surface', AppColors.ink400, AppColors.surface, _meta9),
  Pair('Chart tooltip value white on ink900', _white, AppColors.ink900, _meta11x),
  Pair('Chart tooltip date white@70% on ink900', _white.withValues(alpha: 0.7), AppColors.ink900, _meta9),
  Pair('Bar tooltip white on ink900', _white, AppColors.ink900, _meta10x),
  Pair('MTD bar label teal700 on teal100', AppColors.teal700, AppColors.teal100, _meta9b),
  Pair('MTD bar label teal700 on surface', AppColors.teal700, AppColors.surface, _meta9b),
  Pair('Bar label ink400 on surface', AppColors.ink400, AppColors.surface, _meta10b),
  Pair('Bar label best amber700 on surface', AppColors.amber700, AppColors.surface, _meta10b),
  Pair('Top items ink900 on surface', AppColors.ink900, AppColors.surface, AppType.label),
  ...stops('KPI highlight label white@90% on teal gradient', _white.withValues(alpha: 0.9), [AppColors.teal700, AppColors.teal800], _meta11),
  ...stops('KPI highlight value white on teal gradient', _white, [AppColors.teal700, AppColors.teal800], AppType.h3.copyWith(fontSize: 17, fontWeight: FontWeight.w800)),
  ...stops('KPI highlight change white on teal gradient', _white, [AppColors.teal700, AppColors.teal800], _meta11b),
  Pair('KPI label ink500 on surface', AppColors.ink500, AppColors.surface, _meta11),
  Pair('KPI change up teal700 on surface', AppColors.teal700, AppColors.surface, _meta11b),
  Pair('KPI change down dangerText on surface', AppColors.dangerText, AppColors.surface, _meta11b),

  // ---- Date range sheet ----
  Pair('Weekday header ink400 on surface', AppColors.ink400, AppColors.surface, _meta11b),
  Pair('Day ink900 on surface', AppColors.ink900, AppColors.surface, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Range edge day white on teal700', _white, AppColors.teal700, _body14x),
  Pair('In-range day teal800 on teal100', AppColors.teal800, AppColors.teal100, _body.copyWith(fontWeight: FontWeight.w700)),
  Pair('Range label teal700 on teal50', AppColors.teal700, AppColors.teal50, AppType.overline),

  // ---- Commerce: stepper, cart bar, cart rows ----
  Pair('QtyStepper number white on teal800', _white, AppColors.teal800, _titleX),
  Pair('QtyStepper big number ink900 on surface', AppColors.ink900, AppColors.surface, AppType.h1.copyWith(fontSize: 28)),
  Pair('CartBar count ink900 on amber500', AppColors.ink900, AppColors.amber500, _meta10x),
  ...stops('CartBar units 0xE6FFFFFF on tealPanel', const Color(0xE6FFFFFF), AppGradients.tealPanel.colors, _meta),
  ...stops('CartBar total white on tealPanel', _white, AppGradients.tealPanel.colors, _amt(18)),
  ...stops('CartBar action ink900 on amberCta', AppColors.ink900, AppGradients.amberCta.colors, _btn.copyWith(fontSize: 15, fontWeight: FontWeight.w800)),
  Pair('In-cart row title ink900 on rowHighlight', AppColors.ink900, AppColors.rowHighlight, _title),
  Pair('In-cart row meta ink500 on rowHighlight', AppColors.ink500, AppColors.rowHighlight, _meta),
  Pair('Item sheet discount teal700 on rowHighlight', AppColors.teal700, AppColors.rowHighlight, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Cart summary rows ink700 on surface', AppColors.ink700, AppColors.surface, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Cart summary discount teal700 on surface', AppColors.teal700, AppColors.surface, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Item sheet body ink700 on ground panel', AppColors.ink700, AppColors.ground, _body),
  Pair('Customer balance amber700 on surface', AppColors.amber700, AppColors.surface, _amt(14)),
  Pair('Customer advance / "No dues" teal700 on surface', AppColors.teal700, AppColors.surface, _meta),
  Pair('Cancelled row ink400 on surface', AppColors.ink400, AppColors.surface, _title.copyWith(fontSize: 14)),

  // ---- MonogramTile (sizes 42-48 → 13-15 px, w800) ----
  ...stops('Monogram teal: white', _white, [AppColors.teal600, AppColors.teal800], _mono(42)),
  ...stops('Monogram amber: amber700', AppColors.amber700, [AppColors.amber100, AppColors.amber200], _mono(42)),
  ...stops('Monogram sand: ink700', AppColors.ink700, const [Color(0xFFEFECE4), Color(0xFFE1DCCF)], _mono(42)),
  ...stops('Monogram mint: teal800', AppColors.teal800, const [Color(0xFFDCF1E6), Color(0xFFB8E3CF)], _mono(42)),

  // ---- History hero (tealPanel) + rows ----
  ...stops('History count label white on tealPanel', _white, AppGradients.tealPanel.colors, _metaB),
  ...stops('History soft label 0xE6FFFFFF on tealPanel', const Color(0xE6FFFFFF), AppGradients.tealPanel.colors, _meta11),
  ...stops('History amount white on tealPanel', _white, AppGradients.tealPanel.colors, _amt(24)),
  ...stops('History 2nd amount ₹/paise 0xE6FFFFFF on tealPanel', const Color(0xE6FFFFFF), AppGradients.tealPanel.colors, _sym(13)),

  // ---- Bill settings printer card (tealPanel) ----
  ...stops('Printer card title white on tealPanel', _white, AppGradients.tealPanel.colors, _title.copyWith(fontSize: 16, fontWeight: FontWeight.w800)),
  ...stops('Printer card text 0xE6FFFFFF on tealPanel', const Color(0xE6FFFFFF), AppGradients.tealPanel.colors, _meta.copyWith(fontWeight: FontWeight.w500)),
  ...stops('Printer card "Forget printer" white on tealPanel', _white, AppGradients.tealPanel.colors, _metaB),
  ...stops('SwipeToConfirm label white on tealPanel', _white, AppGradients.tealPanel.colors, _title),

  // ---- Splash, bill view hero, device approval, login ----
  ...stops('Splash tagline ink500 on splash', AppColors.ink500, AppGradients.splash.colors, _body.copyWith(fontWeight: FontWeight.w600)),
  ...stops('Splash status ink500 on splash', AppColors.ink500, AppGradients.splash.colors, _meta),
  ...stops('Splash VERSION ink400 on splash', AppColors.ink400, AppGradients.splash.colors, AppType.overline),
  ...stops('Bill view h1 ink900 on lightHero', AppColors.ink900, AppGradients.lightHero.colors, AppType.h1),
  ...stops('Bill view meta ink500 on lightHero', AppColors.ink500, AppGradients.lightHero.colors, _body),
  Pair('Device step 1 white on teal700', _white, AppColors.teal700, _meta.copyWith(fontWeight: FontWeight.w800)),
  Pair('Device step 2 amber700 on surface', AppColors.amber700, AppColors.surface, _meta.copyWith(fontWeight: FontWeight.w800)),
  Pair('Device step 3 ink500 on lineSoft', AppColors.ink500, AppColors.lineSoft, _meta.copyWith(fontWeight: FontWeight.w800)),
  Pair('Device step label ink500 on ground', AppColors.ink500, AppColors.ground, _meta11b),
  Pair('Device ID ink900 on surface', AppColors.ink900, AppColors.surface, _body.copyWith(fontSize: 13)),

  // ---- Legacy screens with hard-coded colours that pass ----
  Pair('Legacy edit order heading grey800 on ground', const Color(0xFF424242), AppColors.ground, _title.copyWith(fontSize: 16, fontWeight: FontWeight.w600)),
  Pair('Legacy dialog title black87 on surface', const Color(0xDD000000), AppColors.surface, AppType.h3.copyWith(fontSize: 18)),
  Pair('Legacy dialog body grey700 on surface', const Color(0xFF616161), AppColors.surface, _body),
  Pair('Legacy dialog body/cancel grey600 on surface', const Color(0xFF757575), AppColors.surface, _body),
  Pair('Legacy "Stay"/"Cancel" grey700 on grey100', const Color(0xFF616161), const Color(0xFFF5F5F5), _btn.copyWith(fontSize: 16, fontWeight: FontWeight.w600)),
  Pair('Logout button white on 0xFFA8352F', _white, const Color(0xFFA8352F), _btn),
  Pair('Legacy snackbar/button white on 0xFF0A8371', _white, const Color(0xFF0A8371), _body.copyWith(fontSize: 15, fontWeight: FontWeight.w600)),
  Pair('Legacy error snackbar white on 0xFFC2413A', _white, const Color(0xFFC2413A), _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Add customer header white on 0xFF08705F', _white, const Color(0xFF08705F), const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
  Pair('Add customer button white on 0xFF08705F', _white, const Color(0xFF08705F), const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
  Pair('Add customer field label 0xFF333333 on surface', const Color(0xFF333333), AppColors.surface, const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
];

/// Pairs that used to fail on translucency or hard-coded Material colours and
/// were fixed in widget code; asserted so they cannot regress.
final List<Pair> _fixed = [
  // AmountText defaults (basics.dart symbolFor / paiseFor): solid softer inks.
  Pair('AmountText ₹ default ink700 on surface', AmountText.symbolFor(AppColors.ink900), AppColors.surface, _sym(14)),
  Pair('AmountText ₹ default ink700 on ground', AmountText.symbolFor(AppColors.ink900), AppColors.ground, _sym(14)),
  Pair('AmountText .paise default ink500 on surface', AmountText.paiseFor(AppColors.ink900), AppColors.surface, _sym(14)),
  Pair('AmountText .paise default ink500 on ground', AmountText.paiseFor(AppColors.ink900), AppColors.ground, _sym(14)),
  Pair('AmountText .paise default ink500 on rowHighlight', AmountText.paiseFor(AppColors.ink900), AppColors.rowHighlight, _sym(14)),
  Pair('AmountText ₹/.paise amber700 on surface (customer dues)', AmountText.paiseFor(AppColors.amber700), AppColors.surface, _sym(14)),
  Pair('AmountText ₹/.paise teal700 on surface (customer advance)', AmountText.paiseFor(AppColors.teal700), AppColors.surface, _sym(14)),
  Pair('AmountText ₹/.paise ink400 on surface (cancelled row)', AmountText.paiseFor(AppColors.ink400), AppColors.surface, _sym(15)),
  Pair('AmountText ₹/.paise dangerText on surface', AmountText.paiseFor(AppColors.dangerText), AppColors.surface, _sym(18)),
  Pair('Payment sheet amount amber700 on ground', AppColors.amber700, AppColors.ground, AppType.h3.copyWith(fontWeight: FontWeight.w800)),
  // CartBar total (white AmountText defaults) on tealPanel.
  ...stops('CartBar ₹ 0xF2FFFFFF on tealPanel', AmountText.symbolFor(_white), AppGradients.tealPanel.colors, _sym(18)),
  ...stops('CartBar .paise 0xE6FFFFFF on tealPanel', AmountText.paiseFor(_white), AppGradients.tealPanel.colors, _sym(18)),
  // TodayCard: ₹ amber200 (was amber400), chips on a dark tint (was 0x29FFFFFF).
  ...stops('Today ₹ amber200 on todayCard (22 px bold)', AppColors.amber200, AppGradients.todayCard.colors, _sym(40)),
  ...stops('Today date/trend chip white on 0x24000000 over todayCard', _white, AppGradients.todayCard.colors, _metaB, overlay: const Color(0x24000000)),
  // History hero: ₹ amber100 (was amber400), paise 0xE6FFFFFF (was 0xB8).
  ...stops('History ₹ amber100 on tealPanel (13 px)', AppColors.amber100, AppGradients.tealPanel.colors, _sym(24)),
  ...stops('History .paise 0xE6FFFFFF on tealPanel (13 px)', const Color(0xE6FFFFFF), AppGradients.tealPanel.colors, _sym(24)),
  // Dark tints instead of white tints under white text.
  ...stops('AppButton amount pill white on 0x24000000 over primaryButton', _white, AppGradients.primaryButton.colors, _btn.copyWith(fontWeight: FontWeight.w800), overlay: const Color(0x24000000)),
  ...stops('Printer card button white on 0x1F000000 over tealPanel', _white, AppGradients.tealPanel.colors, _metaB, overlay: const Color(0x1F000000)),
  // Legacy screens moved to tokens.
  Pair('Edit order "No items found" ink500 on ground', AppColors.ink500, AppColors.ground, const TextStyle(fontSize: 16)),
  Pair('Edit order "No items in this order" ink500 on ground', AppColors.ink500, AppColors.ground, const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
  Pair('Edit order "Tap below to add items" ink500 on ground', AppColors.ink500, AppColors.ground, const TextStyle(fontSize: 14)),
  Pair('Edit order remove-dialog "Cancel" ink500 on surface', AppColors.ink500, AppColors.surface, _btn),
  Pair('Delete/Remove button white on dangerText', _white, AppColors.dangerText, _btn),
  Pair('Add customer hint ink400 on 0xFFF5F5F5', AppColors.ink400, const Color(0xFFF5F5F5), const TextStyle(fontSize: 15)),
  Pair('Add customer success snackbar white on teal700', _white, AppColors.teal700, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Add customer error snackbar white on dangerText', _white, AppColors.dangerText, _body.copyWith(fontWeight: FontWeight.w600)),
  // Payment sheet + bill preview (lib/billing).
  Pair('Payment rows ink700 on ground', AppColors.ink700, AppColors.ground, _body.copyWith(fontWeight: FontWeight.w600)),
  Pair('Payment ₹ prefix ink400 on surfaceAlt', AppColors.ink400, AppColors.surfaceAlt, AppType.h3),
  Pair('Payment lock note amberNoteText on surface', AppColors.amberNoteText, AppColors.surface, _meta),
  ...stops('Payment mode selected white on tealPanel', _white, AppGradients.tealPanel.colors, _title.copyWith(fontSize: 14)),
  Pair('Payment mode unselected ink900 on surface', AppColors.ink900, AppColors.surface, _title.copyWith(fontSize: 14)),
  Pair('Bill preview black87 on white paper', const Color(0xDD000000), const Color(0xFFFFFFFF), const TextStyle(fontSize: 12)),
];

String _row(Pair p) {
  final s = p.size.toStringAsFixed(p.size % 1 == 0 ? 0 : 1);
  return '${(p.passes ? 'ok' : 'FAIL').padRight(5)} ${p.ratio.toStringAsFixed(2).padLeft(5)} / ${p.min.toStringAsFixed(1)}  '
      '${hex(p.fg).padRight(8)} on ${hex(p.bg)}  ${'$s px w${p.weight.value}${p.large ? ' L' : ''}'.padRight(14)} ${p.name}';
}

void main() {
  test('contrast maths matches WCAG reference values', () {
    expect(contrast(const Color(0xFF000000), const Color(0xFFFFFFFF)), closeTo(21, 1e-9));
    expect(contrast(const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)), closeTo(1, 1e-9));
    expect(contrast(const Color(0xFF777777), const Color(0xFFFFFFFF)), closeTo(4.48, 0.01));
    // 0x80 alpha black over white composites to 0x7F7F7F.
    expect(contrast(const Color(0x80000000), const Color(0xFFFFFFFF)), closeTo(contrast(const Color(0xFF7F7F7F), const Color(0xFFFFFFFF)), 0.01));
  });

  test('ratio table (sorted, lowest first)', () {
    final all = [...pairs]..sort((a, b) => a.ratio.compareTo(b.ratio));
    debugPrint('WCAG contrast: ${pairs.length} pairs');
    debugPrint('STATUS RATIO / MIN  FG       on BG      STYLE          PAIR');
    for (final p in all) {
      debugPrint(_row(p));
    }
  });

  group('AA text contrast', () {
    for (final p in pairs) {
      test(p.name, () {
        expect(p.ratio, greaterThanOrEqualTo(p.min), reason: '${p.name}: ${hex(p.fg)} on ${hex(p.bg)} is ${p.ratio.toStringAsFixed(2)}:1, needs ${p.min}:1');
      });
    }
  });
}
