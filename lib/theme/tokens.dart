// Design tokens: "Logo teal & amber" (docs/redesign/design_spec.md v2, §3).
// Every screen takes colours, type, spacing, radii, shadows and motion from
// here; nothing hard-codes a hex value of its own.
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// §3.1 colour.
abstract final class AppColors {
  static const teal900 = Color(0xFF065A4C);
  static const teal800 = Color(0xFF086C5C);
  /// Primary: links, selected chips, active nav icon, focus text.
  static const teal700 = Color(0xFF097B6A);
  static const teal600 = Color(0xFF0A8573);
  /// Logo teal: focus border, chart lines, success check. Never under white text.
  static const teal500 = Color(0xFF0BAE98);
  static const teal400 = Color(0xFF3CC4B0);
  static const teal300 = Color(0xFF7FD8CA);
  static const teal200 = Color(0xFFB6EAE1);
  static const teal100 = Color(0xFFDDF5F0);
  static const teal50 = Color(0xFFEFFAF8);
  static const rowHighlight = Color(0xFFF2FBF9);
  static const inCartRow = Color(0xFFF4FAF7);
  static const heroTop = Color(0xFFE4F7F3);
  static const weekCardBorder = Color(0xFFCDEFE8);

  static const buttonTop = Color(0xFF0A8573);
  static const buttonBottom = Color(0xFF097A68);

  static const amber700 = Color(0xFF945600);
  static const amber600 = Color(0xFFE08D00);
  /// Logo amber: badges, dots, highlights. Never as text on white.
  static const amber500 = Color(0xFFFCA309);
  static const amber400 = Color(0xFFFDB943);
  static const amber200 = Color(0xFFFEDFA0);
  static const amber100 = Color(0xFFFFF0D1);
  static const amber50 = Color(0xFFFFF8EA);
  static const amberNoteText = Color(0xFF7A4700);

  static const ink900 = Color(0xFF16201D);
  static const ink700 = Color(0xFF3A4643);
  static const ink500 = Color(0xFF5E6B67);
  /// Quiet text: placeholders, helper notes, chart axes and day labels,
  /// "(optional)", cancelled rows; also disabled icons and text. Darkened to
  /// pass WCAG 4.5:1 on ground, surfaceAlt and surface (test/contrast_test.dart).
  static const ink400 = Color(0xFF687370);
  static const logoGrey = Color(0xFF606060);

  static const line = Color(0xFFE2E8E5);
  static const lineSoft = Color(0xFFEAEFED);
  static const ground = Color(0xFFF4F6F5);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF8FAF9);
  static const segmentTrack = Color(0xFFE6ECE9);

  static const dangerText = Color(0xFFA8352F);
  static const dangerBorder = Color(0xFFC2413A);
  static const dangerBg = Color(0xFFFBEAE8);
  static const infoText = Color(0xFF24578A);
  static const infoBg = Color(0xFFE6F0FA);
  static const warningText = Color(0xFF8A5A0C);
  static const warningBg = Color(0xFFFDF1DC);

  static const scrim = Color(0x80101C19);
}

/// §3.2 gradients. Soft only: no radial corner glows, no rings.
abstract final class AppGradients {
  static const lightHero = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.heroTop, AppColors.ground],
  );
  static const splash = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFFFFF), Color(0xFFF7FCFB), Color(0xFFEAF8F5)],
    stops: [0, 0.55, 1],
  );
  static const todayCard = LinearGradient(
    begin: Alignment(-0.42, -0.9),
    end: Alignment(0.42, 0.9),
    colors: [Color(0xFF0A8573), Color(0xFF0A8371), Color(0xFF08705F)],
  );
  static const primaryButton = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.buttonTop, AppColors.buttonBottom],
  );
  static const tealPanel = LinearGradient(
    begin: Alignment(-0.34, -0.94),
    end: Alignment(0.34, 0.94),
    colors: [AppColors.teal700, AppColors.teal800],
  );
  static const amberCta = LinearGradient(
    begin: Alignment(-0.5, -0.87),
    end: Alignment(0.5, 0.87),
    colors: [AppColors.amber400, AppColors.amber600],
  );
  static const tealTile = LinearGradient(
    begin: Alignment(-0.34, -0.94),
    end: Alignment(0.34, 0.94),
    colors: [Color(0xFFE6F8F4), Color(0xFFD3F1EA)],
  );
  static const amberTile = LinearGradient(
    begin: Alignment(-0.34, -0.94),
    end: Alignment(0.34, 0.94),
    colors: [Color(0xFFFFF6E0), Color(0xFFFFEBC2)],
  );
  static const progress = LinearGradient(colors: [AppColors.teal500, AppColors.amber500]);
}

/// §3.3 type scale. Plus Jakarta Sans, Malayalam falls back to Noto Sans Malayalam.
abstract final class AppType {
  static const family = 'PlusJakartaSans';
  static const fallback = ['NotoSansMalayalam'];
  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle _s(double size, double height, FontWeight w, {double tracking = 0, Color color = AppColors.ink900}) => TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        height: height / size,
        fontWeight: w,
        letterSpacing: tracking,
        color: color,
      );

  static final moneyHero = _s(40, 46, FontWeight.w800, tracking: -1.0).copyWith(fontFeatures: tabular);
  static final h1 = _s(26, 32, FontWeight.w800, tracking: -0.6);
  static final h2 = _s(20, 26, FontWeight.w800, tracking: -0.3);
  static final h3 = _s(17, 22, FontWeight.w700);
  static final title = _s(15, 20, FontWeight.w700);
  static final body = _s(14, 21, FontWeight.w500, color: AppColors.ink700);
  static final meta = _s(12, 16, FontWeight.w600, color: AppColors.ink500);
  static final label = _s(12, 16, FontWeight.w700, color: AppColors.ink700);
  static final overline = _s(11, 14, FontWeight.w700, tracking: 1.0, color: AppColors.ink500);
  static final buttonLg = _s(16, 20, FontWeight.w700, color: AppColors.surface);
  static final buttonMd = _s(14, 18, FontWeight.w700, color: AppColors.surface);

  /// Numbers (amounts, quantities, dates, bill numbers) always use tabular figures.
  static TextStyle num(TextStyle base) => base.copyWith(fontFeatures: tabular);
}

/// §3.4 spacing.
abstract final class AppSpace {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const s20 = 20.0;
  static const s24 = 24.0;
  static const s32 = 32.0;
  static const s40 = 40.0;
  static const gutter = 20.0;
  static const cardGap = 10.0;
  static const sectionGap = 22.0;
}

/// §3.4 radius.
abstract final class AppRadius {
  static const chip = 8.0;
  static const input = 14.0;
  static const tile = 14.0;
  static const button = 16.0;
  static const card = 20.0;
  static const hero = 24.0;
  static const sheet = 28.0;
  static const pill = 999.0;
}

/// §3.4 elevation.
abstract final class AppShadows {
  static const raised = [
    BoxShadow(color: Color(0x0A16201D), offset: Offset(0, 2), blurRadius: 6),
    BoxShadow(color: Color(0x1216201D), offset: Offset(0, 14), blurRadius: 32),
  ];
  static const nav = [BoxShadow(color: Color(0x1A16201D), offset: Offset(0, 10), blurRadius: 30)];
  static const tealGlow = [BoxShadow(color: Color(0x470A8371), offset: Offset(0, 10), blurRadius: 24)];
  static const amberGlow = [BoxShadow(color: Color(0x47E08D00), offset: Offset(0, 6), blurRadius: 14)];
  static const sheet = [BoxShadow(color: Color(0x2E101C19), offset: Offset(0, -12), blurRadius: 40)];
  static const cartBar = [BoxShadow(color: Color(0x5908705F), offset: Offset(0, 16), blurRadius: 36)];
  static const selectedCard = [BoxShadow(color: Color(0x240A8371), offset: Offset(0, 12), blurRadius: 28)];
}

/// §3.5 motion.
abstract final class AppMotion {
  static const press = Duration(milliseconds: 120);
  static const pressScale = 0.97;
  static const standard = Duration(milliseconds: 220);
  static const standardCurve = Curves.easeOutCubic;
  static const emphasized = Duration(milliseconds: 320);
  static const emphasizedCurve = Cubic(0.2, 0, 0, 1);
  static const addToCart = Duration(milliseconds: 260);
  static const addToCartCurve = Curves.easeOutBack;
  static const listStagger = Duration(milliseconds: 30);
  static const listStaggerCount = 8;
  static const chartDraw = Duration(milliseconds: 650);
  static const chartCurve = Curves.easeOutQuart;
  static const countUp = Duration(milliseconds: 600);
}
