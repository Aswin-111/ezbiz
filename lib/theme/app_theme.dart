// ThemeData for the redesign: every Material component theme is set from the
// tokens so no screen falls back to the default Material 3 lavender.
import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Token access from widgets: `context.ez.ground`, plus the reduce-motion flag.
@immutable
class EzTheme extends ThemeExtension<EzTheme> {
  const EzTheme({
    this.ground = AppColors.ground,
    this.surface = AppColors.surface,
    this.primary = AppColors.teal700,
    this.accent = AppColors.amber500,
    this.ink = AppColors.ink900,
    this.muted = AppColors.ink500,
    this.line = AppColors.line,
    this.lineSoft = AppColors.lineSoft,
  });

  final Color ground, surface, primary, accent, ink, muted, line, lineSoft;

  @override
  EzTheme copyWith({Color? ground, Color? surface, Color? primary, Color? accent, Color? ink, Color? muted, Color? line, Color? lineSoft}) => EzTheme(
        ground: ground ?? this.ground,
        surface: surface ?? this.surface,
        primary: primary ?? this.primary,
        accent: accent ?? this.accent,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        line: line ?? this.line,
        lineSoft: lineSoft ?? this.lineSoft,
      );

  @override
  EzTheme lerp(ThemeExtension<EzTheme>? other, double t) {
    if (other is! EzTheme) return this;
    return EzTheme(
      ground: Color.lerp(ground, other.ground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineSoft: Color.lerp(lineSoft, other.lineSoft, t)!,
    );
  }
}

extension EzThemeContext on BuildContext {
  EzTheme get ez => Theme.of(this).extension<EzTheme>() ?? const EzTheme();

  /// §3.5: when the system asks for less motion, only fades are used.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;
}

/// §10 page motion: shared-axis horizontal (animations package); a plain
/// fade when the system asks for reduced motion.
class EzPageTransitionsBuilder extends PageTransitionsBuilder {
  const EzPageTransitionsBuilder();

  static const _axis = SharedAxisPageTransitionsBuilder(transitionType: SharedAxisTransitionType.horizontal, fillColor: AppColors.ground);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return FadeTransition(opacity: animation, child: child);
    }
    return _axis.buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.teal700,
    onPrimary: AppColors.surface,
    primaryContainer: AppColors.teal100,
    onPrimaryContainer: AppColors.teal900,
    secondary: AppColors.amber500,
    onSecondary: AppColors.ink900,
    secondaryContainer: AppColors.amber100,
    onSecondaryContainer: AppColors.amber700,
    tertiary: AppColors.teal500,
    onTertiary: AppColors.ink900,
    error: AppColors.dangerText,
    onError: AppColors.surface,
    errorContainer: AppColors.dangerBg,
    onErrorContainer: AppColors.dangerText,
    surface: AppColors.surface,
    onSurface: AppColors.ink900,
    onSurfaceVariant: AppColors.ink500,
    surfaceContainerLowest: AppColors.surface,
    surfaceContainerLow: AppColors.surface,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surface,
    surfaceContainerHighest: AppColors.surfaceAlt,
    surfaceTint: Colors.transparent,
    outline: AppColors.line,
    outlineVariant: AppColors.lineSoft,
    shadow: AppColors.ink900,
    scrim: AppColors.scrim,
    inverseSurface: AppColors.ink900,
    onInverseSurface: AppColors.surface,
    inversePrimary: AppColors.teal300,
  );

  final text = TextTheme(
    displayLarge: AppType.moneyHero,
    headlineLarge: AppType.h1,
    headlineMedium: AppType.h1,
    headlineSmall: AppType.h2,
    titleLarge: AppType.h2,
    titleMedium: AppType.h3,
    titleSmall: AppType.title,
    bodyLarge: AppType.body.copyWith(fontSize: 15, color: AppColors.ink900),
    bodyMedium: AppType.body,
    bodySmall: AppType.meta,
    labelLarge: AppType.buttonMd.copyWith(color: AppColors.ink900),
    labelMedium: AppType.label,
    labelSmall: AppType.overline,
  );

  const inputRadius = BorderRadius.all(Radius.circular(AppRadius.input));
  const buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.button)));
  final buttonText = WidgetStatePropertyAll(AppType.buttonMd);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: AppType.family,
    fontFamilyFallback: AppType.fallback,
    textTheme: text,
    scaffoldBackgroundColor: AppColors.ground,
    canvasColor: AppColors.ground,
    dividerColor: AppColors.lineSoft,
    splashFactory: InkRipple.splashFactory,
    extensions: const [EzTheme()],
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: EzPageTransitionsBuilder(),
      TargetPlatform.iOS: EzPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.ground,
      foregroundColor: AppColors.ink900,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: AppType.h2,
      iconTheme: const IconThemeData(color: AppColors.ink900),
      systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
        side: BorderSide(color: AppColors.lineSoft),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? AppColors.lineSoft : AppColors.teal700),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? AppColors.ink400 : AppColors.surface),
        overlayColor: const WidgetStatePropertyAll(Color(0x1FFFFFFF)),
        elevation: const WidgetStatePropertyAll(0),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
        shape: const WidgetStatePropertyAll(buttonShape),
        textStyle: buttonText,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? AppColors.lineSoft : AppColors.teal700),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? AppColors.ink400 : AppColors.surface),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        shape: const WidgetStatePropertyAll(buttonShape),
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? AppColors.ink400 : AppColors.teal700),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.line)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        shape: const WidgetStatePropertyAll(buttonShape),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? AppColors.ink400 : AppColors.teal700),
        textStyle: WidgetStatePropertyAll(AppType.buttonMd),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12)))),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: const WidgetStatePropertyAll(AppColors.ink900),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.tile)))),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.teal700,
      foregroundColor: AppColors.surface,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.button))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceAlt,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      hintStyle: AppType.body.copyWith(color: AppColors.ink400),
      labelStyle: AppType.body.copyWith(color: AppColors.ink500),
      floatingLabelStyle: AppType.label.copyWith(color: AppColors.teal700),
      helperStyle: AppType.meta,
      errorStyle: AppType.meta.copyWith(color: AppColors.dangerText),
      prefixIconColor: AppColors.ink400,
      suffixIconColor: AppColors.ink500,
      border: const OutlineInputBorder(borderRadius: inputRadius, borderSide: BorderSide(color: AppColors.line)),
      enabledBorder: const OutlineInputBorder(borderRadius: inputRadius, borderSide: BorderSide(color: AppColors.line)),
      disabledBorder: const OutlineInputBorder(borderRadius: inputRadius, borderSide: BorderSide(color: AppColors.lineSoft)),
      focusedBorder: const OutlineInputBorder(borderRadius: inputRadius, borderSide: BorderSide(color: AppColors.teal600, width: 2)),
      errorBorder: const OutlineInputBorder(borderRadius: inputRadius, borderSide: BorderSide(color: AppColors.dangerBorder, width: 2)),
      focusedErrorBorder: const OutlineInputBorder(borderRadius: inputRadius, borderSide: BorderSide(color: AppColors.dangerBorder, width: 2)),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.teal700,
      selectionColor: AppColors.teal200,
      selectionHandleColor: AppColors.teal600,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.teal700,
      disabledColor: AppColors.lineSoft,
      checkmarkColor: AppColors.amber400,
      labelStyle: AppType.meta.copyWith(fontSize: 13, color: AppColors.ink700),
      secondaryLabelStyle: AppType.meta.copyWith(fontSize: 13, color: AppColors.surface),
      side: const BorderSide(color: AppColors.line),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 10),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.teal700 : AppColors.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.surface : AppColors.ink700),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.amber400 : AppColors.ink500),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.line)),
        textStyle: WidgetStatePropertyAll(AppType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.input)))),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.surface : AppColors.ink400),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.teal700 : AppColors.lineSoft),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.teal700 : AppColors.line),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.teal700 : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(AppColors.surface),
      side: const BorderSide(color: AppColors.line, width: 1.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.teal700 : AppColors.ink400),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.teal700,
      linearTrackColor: AppColors.teal100,
      circularTrackColor: Colors.transparent,
      refreshBackgroundColor: AppColors.surface,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.hero))),
      titleTextStyle: AppType.h2,
      contentTextStyle: AppType.body,
      barrierColor: AppColors.scrim,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: AppColors.surface,
      elevation: 0,
      modalElevation: 0,
      showDragHandle: false,
      modalBarrierColor: AppColors.scrim,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink900,
      contentTextStyle: AppType.body.copyWith(color: AppColors.surface, fontWeight: FontWeight.w600),
      actionTextColor: AppColors.amber400,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.button))),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.teal700,
      textColor: AppColors.ink900,
      titleTextStyle: AppType.title,
      subtitleTextStyle: AppType.meta,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.tile))),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(AppRadius.hero))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: AppType.body.copyWith(color: AppColors.ink900),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.button)), side: BorderSide(color: AppColors.lineSoft)),
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    dropdownMenuTheme: const DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: AppColors.teal700,
      headerForegroundColor: AppColors.surface,
      todayBorder: const BorderSide(color: AppColors.amber500, width: 2),
      rangeSelectionBackgroundColor: AppColors.teal100,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.hero))),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.teal700,
      unselectedLabelColor: AppColors.ink500,
      indicatorColor: AppColors.teal700,
      dividerColor: AppColors.lineSoft,
      labelStyle: AppType.buttonMd,
      unselectedLabelStyle: AppType.buttonMd,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.teal50,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.teal700 : AppColors.ink500)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: const BoxDecoration(color: AppColors.ink900, borderRadius: BorderRadius.all(Radius.circular(10))),
      textStyle: AppType.meta.copyWith(color: AppColors.surface),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.lineSoft, thickness: 1, space: 1),
    badgeTheme: BadgeThemeData(backgroundColor: AppColors.amber500, textColor: AppColors.ink900, textStyle: AppType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800)),
    expansionTileTheme: const ExpansionTileThemeData(
      iconColor: AppColors.teal700,
      collapsedIconColor: AppColors.ink500,
      shape: Border(),
      collapsedShape: Border(),
    ),
  );
}
