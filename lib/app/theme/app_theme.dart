import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Colour tokens of the original SmartCouple design.
///
/// Values come from the reference website's Tailwind theme
/// (`--color-royal`, `--color-gold`, `--color-bgGray`, the cream status and
/// navigation surfaces, and the success/error chart colours) and from the
/// Tailwind gray scale it uses for secondary text.
abstract final class AppColors {
  static const navy = Color(0xff1f4e79); // royal
  static const gold = Color(0xffd4af37);
  static const cream = Color(0xfffff9e5);
  static const background = Color(0xfff8f9fa); // bgGray
  static const success = Color(0xff2ecc71);
  static const error = Color(0xffe74c3c);
  static const paper = Colors.white;

  // Tailwind gray scale used by the reference.
  static const gray50 = Color(0xfff9fafb);
  static const gray100 = Color(0xfff3f4f6);
  static const gray200 = Color(0xffe5e7eb);
  static const gray300 = Color(0xffd1d5db);
  static const gray400 = Color(0xff9ca3af);
  static const gray500 = Color(0xff6b7280);
  static const red400 = Color(0xfff87171);
  static const red500 = Color(0xffef4444);

  // Opacity variants used throughout the reference (`royal/5`, `gold/20`...).
  static Color navyA(double opacity) => navy.withValues(alpha: opacity);
  static Color goldA(double opacity) => gold.withValues(alpha: opacity);

  // Compatibility names used by existing screens.
  static const ink = navy;
  static const muted = gray400;
  static const field = background;
  static const line = Color(0x33d4af37); // gold/20
  static const danger = error;
  static const dangerText = Color(0xffb42318);
  static const green = success;
}

abstract final class AppSpacing {
  static const page = 24.0; // px-6
  static const gap = 16.0;
  static const radius = 16.0; // rounded-2xl
}

/// Shadows from the reference stylesheet.
abstract final class AppShadows {
  /// `shadow-soft`: 0 10px 20px rgba(0,0,0,.05).
  static const soft = [
    BoxShadow(color: Color(0x0d000000), blurRadius: 20, offset: Offset(0, 10)),
  ];

  /// `shadow-premium`: 0 20px 40px rgba(31,78,121,.1).
  static const premium = [
    BoxShadow(color: Color(0x1a1f4e79), blurRadius: 40, offset: Offset(0, 20)),
  ];

  /// Tailwind `shadow-sm`.
  static const sm = [
    BoxShadow(color: Color(0x1a000000), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 2,
      spreadRadius: -1,
      offset: Offset(0, 1),
    ),
  ];

  /// Tailwind `shadow-md`.
  static const md = [
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 6,
      spreadRadius: -1,
      offset: Offset(0, 4),
    ),
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 4,
      spreadRadius: -2,
      offset: Offset(0, 2),
    ),
  ];

  /// Tailwind `shadow-lg`.
  static const lg = [
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 15,
      spreadRadius: -3,
      offset: Offset(0, 10),
    ),
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 6,
      spreadRadius: -4,
      offset: Offset(0, 4),
    ),
  ];

  /// Tailwind `shadow-xl`.
  static const xl = [
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 25,
      spreadRadius: -5,
      offset: Offset(0, 20),
    ),
    BoxShadow(
      color: Color(0x1a000000),
      blurRadius: 10,
      spreadRadius: -6,
      offset: Offset(0, 8),
    ),
  ];
}

/// Typography of the reference: Playfair Display for every heading element,
/// Inter for body text and the bold, widely tracked uppercase labels.
abstract final class AppTypography {
  static const serif = 'Playfair Display';
  static const sans = 'Inter';

  /// `font-serif font-bold text-royal` (h1–h6 in the reference).
  static TextStyle heading([double size = 24, Color color = AppColors.navy]) =>
      TextStyle(
        fontFamily: serif,
        fontSize: size,
        height: 1.25,
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation.weight(700)],
        color: color,
      );

  /// Bold uppercase label: `text-[Npx] font-bold uppercase tracking-widest`.
  /// The tracking is expressed in em like Tailwind (`widest` = .1em).
  static TextStyle label([
    Color color = AppColors.navy,
    double size = 11,
    double trackingEm = 0.1,
    FontWeight weight = FontWeight.w700,
  ]) => TextStyle(
    fontFamily: sans,
    fontSize: size,
    height: 1.4,
    letterSpacing: size * trackingEm,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: color,
  );

  /// Section title: an `h3` with `text-[11px] font-bold text-gray-400
  /// tracking-[0.2em] uppercase` (rendered in Playfair Display).
  static TextStyle section([Color color = AppColors.gray400]) => TextStyle(
    fontFamily: serif,
    fontSize: 11,
    height: 1.4,
    letterSpacing: 2.2,
    fontWeight: FontWeight.w700,
    fontVariations: const [FontVariation.weight(700)],
    color: color,
  );

  /// Body text in Inter.
  static TextStyle body([
    double size = 14,
    Color color = AppColors.navy,
    FontWeight weight = FontWeight.w400,
  ]) => TextStyle(
    fontFamily: sans,
    fontSize: size,
    height: 1.5,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: color,
  );
}

/// Motion values translated from the reference's framer-motion transitions.
abstract final class AppMotion {
  /// Screen entrance: `{opacity: 0, x: ±20} → {opacity: 1, x: 0}`, 0.4 s.
  static const screen = Duration(milliseconds: 400);

  /// Tailwind `transition-*` default duration and easing.
  static const quick = Duration(milliseconds: 150);
  static const tailwindEase = Cubic(0.4, 0, 0.2, 1);

  /// `duration-300` used by the navigation items.
  static const nav = Duration(milliseconds: 300);

  /// framer-motion opacity default.
  static const fade = Duration(milliseconds: 300);

  /// framer-motion's default spring for x/y/scale (stiffness 500, damping 25).
  static const spring = SpringDescription(mass: 1, stiffness: 500, damping: 25);

  /// Chart bars: `duration: 1, ease: "backOut"`.
  static const bars = Duration(milliseconds: 1000);
  static const backOut = Cubic(0.34, 1.56, 0.64, 1);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

abstract final class AppTheme {
  static const destructiveDialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(40)),
    side: BorderSide(color: AppColors.danger, width: 4),
  );

  static final light = _build();

  static ThemeData _build() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: 2),
    );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: AppTypography.sans,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.navy).copyWith(
        primary: AppColors.navy,
        onPrimary: Colors.white,
        secondary: AppColors.gold,
        onSecondary: Colors.white,
        surface: AppColors.paper,
        onSurface: AppColors.navy,
        error: AppColors.error,
      ),
      scaffoldBackgroundColor: AppColors.paper,
      splashFactory: NoSplash.splashFactory,
      highlightColor: AppColors.goldA(0.05),
      appBarTheme: const AppBarTheme(
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.background,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 16,
        ),
        hintStyle: AppTypography.body(14, AppColors.gray400, FontWeight.w700),
        labelStyle: AppTypography.label(AppColors.gray400, 11),
        floatingLabelStyle: AppTypography.label(AppColors.gold, 11),
        border: border(AppColors.goldA(0.2)),
        enabledBorder: border(AppColors.goldA(0.2)),
        focusedBorder: border(AppColors.gold),
        disabledBorder: border(AppColors.goldA(0.1)),
        errorBorder: border(AppColors.error),
        focusedErrorBorder: border(AppColors.error),
        errorStyle: AppTypography.body(11, AppColors.error, FontWeight.w600),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.navy,
        selectionColor: AppColors.goldA(0.3),
        selectionHandleColor: AppColors.gold,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.gold
              : Colors.transparent,
        ),
        side: BorderSide(color: AppColors.goldA(0.3), width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.gold
              : AppColors.gray200,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.gold,
        linearTrackColor: AppColors.cream,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.navy,
        contentTextStyle: AppTypography.body(13, Colors.white, FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.navy,
          textStyle: AppTypography.label(AppColors.navy, 10),
        ),
      ),
      dividerTheme: DividerThemeData(color: AppColors.goldA(0.1)),
      // Reference modal: `rounded-[40px] border-4 border-gold` over `royal/80`.
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        barrierColor: AppColors.navyA(0.8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(40),
          side: const BorderSide(color: AppColors.gold, width: 4),
        ),
        titleTextStyle: AppTypography.heading(20),
        contentTextStyle: AppTypography.body(13, AppColors.navy),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.paper,
        modalBarrierColor: AppColors.navyA(0.4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(40)),
          side: BorderSide(color: AppColors.gold, width: 2),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        headerBackgroundColor: AppColors.navy,
        headerForegroundColor: Colors.white,
        todayBorder: const BorderSide(color: AppColors.gold, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.goldA(0.2)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppPageTransitionsBuilder(),
          TargetPlatform.iOS: AppPageTransitionsBuilder(),
          TargetPlatform.linux: AppPageTransitionsBuilder(),
          TargetPlatform.macOS: AppPageTransitionsBuilder(),
          TargetPlatform.windows: AppPageTransitionsBuilder(),
        },
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.navy,
        displayColor: AppColors.navy,
      ),
    );
  }
}

/// Page transition matching the reference: incoming screens fade in while
/// sliding 20 px from the right over 0.4 s.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.screen;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) return child;
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    return FadeTransition(
      opacity: curved,
      child: AnimatedBuilder(
        animation: curved,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(20 * (1 - curved.value), 0),
          child: child,
        ),
      ),
    );
  }
}
