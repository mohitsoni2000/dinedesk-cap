import 'package:flutter/material.dart';
import '../motion/physics.dart';
import 'tokens.dart';

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(AppPalette.light);

  static ThemeData dark() => _build(AppPalette.dark);

  static ThemeData _build(AppPalette p) {
    final base = p.isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);
    TextStyle inked(TextStyle s) => s.copyWith(color: p.ink);
    return base.copyWith(
      scaffoldBackgroundColor: p.paper,
      canvasColor: p.paper,
      cardColor: p.surface,
      focusColor: AppColors.terra.withValues(alpha: p.isDark ? 0.14 : 0.08),
      hoverColor: p.ink05,
      extensions: <ThemeExtension<dynamic>>[p],
      colorScheme: ColorScheme(
        brightness: p.brightness,
        primary: AppColors.terra,
        onPrimary: Colors.white,
        primaryContainer: p.terraSoft,
        onPrimaryContainer: p.onTerraSoft,
        secondary: AppColors.violet,
        onSecondary: Colors.white,
        secondaryContainer: p.tableReservedBg,
        onSecondaryContainer: p.tableReservedText,
        surface: p.surface,
        onSurface: p.ink,
        surfaceContainerLowest: p.isDark ? p.paper : p.surface,
        surfaceContainerLow: p.paperHint,
        surfaceContainer: p.surface,
        surfaceContainerHigh: p.elevated,
        surfaceContainerHighest: p.surfaceWarm,
        onSurfaceVariant: p.ink70,
        outline: p.hairline,
        outlineVariant: p.ink10,
        error: AppColors.danger,
        onError: Colors.white,
        errorContainer: p.dangerBg,
        onErrorContainer: p.dangerText,
        inverseSurface: p.ink,
        onInverseSurface: p.onInk,
        inversePrimary: p.terraText,
        surfaceTint: Colors.transparent,
      ),
      textTheme: base.textTheme.copyWith(
        displayLarge: inked(AppTypography.displayLg),
        displayMedium: inked(AppTypography.displayMd),
        displaySmall: inked(AppTypography.displayMd),
        headlineLarge: inked(AppTypography.headline),
        headlineMedium: inked(AppTypography.headline),
        headlineSmall: inked(AppTypography.headline),
        titleLarge: inked(AppTypography.title),
        titleMedium: inked(AppTypography.title),
        titleSmall: inked(AppTypography.bodyMd),
        bodyLarge: inked(AppTypography.body),
        bodyMedium: inked(AppTypography.body),
        bodySmall: AppTypography.caption.copyWith(color: p.ink70),
        labelLarge: inked(AppTypography.bodyMd),
        labelMedium: AppTypography.caption.copyWith(color: p.ink70),
        labelSmall: AppTypography.micro.copyWith(color: p.ink70),
      ),
      iconTheme: IconThemeData(color: p.ink, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: p.paper,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: p.systemUiOverlayStyle,
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(AppRadii.lg),
          side: BorderSide(color: p.hairline),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.ink70,
        textColor: p.ink,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.isDark ? p.elevated : AppColors.ink,
        contentTextStyle:
            AppTypography.bodyMd.copyWith(color: const Color(0xFFF5EEE3)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: p.isDark ? BorderSide(color: p.hairline) : BorderSide.none,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData().copyWith(
        backgroundColor: p.elevated,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: p.scrim,
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.elevated,
        surfaceTintColor: Colors.transparent,
        barrierColor: p.scrim,
        titleTextStyle: AppTypography.title.copyWith(color: p.ink),
        contentTextStyle: AppTypography.body.copyWith(color: p.ink70),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: p.isDark ? BorderSide(color: p.hairline) : BorderSide.none,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.terraText,
          textStyle: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.selectedPill,
          foregroundColor: p.onSelectedPill,
          textStyle: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          side: BorderSide(color: p.hairline),
          textStyle: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return p.ink50;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.terra;
          return p.surfaceWarm;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return p.hairline;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        checkColor: WidgetStateProperty.all(Colors.white),
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.terra;
          return Colors.transparent;
        }),
        side: BorderSide(color: p.ink30, width: 1.5),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.selectedPill,
        secondarySelectedColor: p.terraSoft,
        side: BorderSide(color: p.hairline),
        labelStyle: AppTypography.caption.copyWith(color: p.ink),
        secondaryLabelStyle:
            AppTypography.caption.copyWith(color: p.onSelectedPill),
        checkmarkColor: p.onSelectedPill,
        surfaceTintColor: Colors.transparent,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return p.selectedPill;
            return p.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return p.onSelectedPill;
            return p.ink70;
          }),
          side: WidgetStateProperty.all(BorderSide(color: p.hairline)),
          surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.elevated,
        surfaceTintColor: Colors.transparent,
        textStyle: AppTypography.bodyMd.copyWith(color: p.ink),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.hairline),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.terra,
        circularTrackColor: p.ink10,
        linearTrackColor: p.ink10,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.terraText,
        selectionColor:
            AppColors.terra.withValues(alpha: p.isDark ? 0.30 : 0.22),
        selectionHandleColor: p.terraText,
      ),
      // Keep default input decoration unfilled and without enabledBorder/focusedBorder
      // overrides so container-wrapped `TextField(decoration: InputDecoration(border: InputBorder.none))`
      // never inherits an unintended opaque fill or double outline border.
      // Explicit dark-safe fillColor, focusColor, hoverColor, and state-aware
      // border ensure focusing an input in dark mode never flashes a white
      // background or drops text contrast.
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        fillColor: WidgetStateColor.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) return p.paperHint;
          return p.surface;
        }),
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        hintStyle: AppTypography.body.copyWith(color: p.ink30),
        labelStyle: AppTypography.bodyMd.copyWith(color: p.ink70),
        floatingLabelStyle:
            WidgetStateTextStyle.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.error)) {
            return AppTypography.caption.copyWith(color: p.dangerText);
          }
          if (states.contains(WidgetState.focused)) {
            return AppTypography.caption.copyWith(color: p.terraText);
          }
          return AppTypography.caption.copyWith(color: p.ink70);
        }),
        errorStyle: AppTypography.caption.copyWith(color: p.dangerText),
        iconColor: p.ink50,
        prefixIconColor: p.ink50,
        suffixIconColor: p.ink50,
        border: WidgetStateInputBorder.resolveWith((Set<WidgetState> states) {
          final Color sideColor;
          if (states.contains(WidgetState.disabled)) {
            sideColor = p.ink10;
          } else if (states.contains(WidgetState.error)) {
            sideColor = p.dangerText;
          } else if (states.contains(WidgetState.focused)) {
            sideColor = p.terraBorder;
          } else if (states.contains(WidgetState.hovered)) {
            sideColor = p.ink30;
          } else {
            sideColor = p.hairline;
          }
          return OutlineInputBorder(
            borderRadius: const BorderRadius.all(AppRadii.sm),
            borderSide: BorderSide(color: sideColor, width: 1.5),
          );
        }),
      ),
      dividerTheme: DividerThemeData(color: p.ink10, thickness: 1, space: 1),
      dividerColor: p.ink10,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const SpringPageTransitionsBuilder(),
        },
      ),
    );
  }
}
