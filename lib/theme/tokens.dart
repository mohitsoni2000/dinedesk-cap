import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'perf_mode.dart';
import 'perf_scope.dart';

class AppColors {
  AppColors._();

  static const terra50 = Color(0xFFFFF1EA);
  static const terra100 = Color(0xFFFFD6BE);
  static const terra200 = Color(0xFFFFB793);
  static const terra300 = Color(0xFFF59474);
  static const terra400 = Color(0xFFED6E47);
  static const terra500 = Color(0xFFE05D38);
  static const terra600 = Color(0xFFD4501F);
  static const terra700 = Color(0xFFB23E15);

  static const terra = Color(0xFFE05D38);
  static const terraDeep = Color(0xFFB23E15);
  static const terraInk = Color(0xFF8A3212);
  static const terraSoft = Color(0xFFFFE3D6);

  static const ink = Color(0xFF1A130C);
  static const ink70 = Color(0xB31A130C);
  static const ink50 = Color(0x991A130C);
  static const ink30 = Color(0x801A130C);
  static const ink10 = Color(0x1A1A130C);
  static const ink05 = Color(0x0D1A130C);
  static const hairline = Color(0x171A130C);
  static const amber = Color(0xFFF59E0B);

  static const readOnlyBannerBg = Color(0xFFFEF3C7);
  static const readOnlyBannerText = Color(0xFF92400E);

  static const trendingDot = Color(0xFFFF6B35);

  static const paper = Color(0xFFF9F5EE);
  static const card = Color(0xFFFFFFFF);
  static const paperWarm = Color(0xFFF9E8D2);
  static const paperDeeper = Color(0xFFF2DBC0);
  static const night = Color(0xFF141009);

  static const success = Color(0xFF1FA455);
  static const warn = Color(0xFFD98A0B);
  static const danger = Color(0xFFD5392B);
  static const info = Color(0xFF3B82F6);
  static const violet = Color(0xFFA855F7);
  static const teal = Color(0xFF14B8A6);

  static const tableMineBg = Color(0xFFFFF3EC);
  static const tableMineWashStart = Color(0xFFFFFAF6);
  static const tableMineWashEnd = Color(0xFFFFF2E9);
  static const tableMineBorder = Color(0x73E05D38);
  static const tableOtherBg = Color(0xFFE4EEFD);
  static const tableOtherText = Color(0xFF1D4FB8);
  static const tableDirtyBg = Color(0xFFFBF0D9);
  static const tableDirtyText = Color(0xFF8F5C05);
  static const tableReservedBg = Color(0xFFF0E7FB);
  static const tableReservedText = Color(0xFF6B32B0);
  static const tableFreeBg = Color(0xFFE4F6EC);
  static const tableFreeText = Color(0xFF0E7A3D);

  static const timerBadBg = Color(0xFFFBE4E1);
  static const timerBadText = Color(0xFFA82A1E);

  static const logoBg = Color(0xFF2A2622);

  static const gold = Color(0xFFFFB964);

  static const paperHint = Color(0xFFFFF6EA);

  static const meshDark1 = Color(0xFF2A1A10);
  static const meshDark2 = Color(0xFF1C130C);
  static const meshDark3 = Color(0xFF14100C);

  static const scrim = Color(0x33000000);

  static const counterPaper = Color(0xFFF4EDE0);
}

/// Semantic color palette synchronized across light and dark themes via
/// [ThemeExtension]. Prefer `context.palette` semantic tokens over raw
/// [AppColors] constants so every surface, ink, and status color stays
/// WCAG-AA legible in both modes:
/// - Terracotta text/icons on `paper`/`surface`/`elevated`: [terraText]
/// - Terracotta text/icons on [terraSoft] tint: [onTerraSoft]
/// - Inverse ink button foreground (bg = `palette.ink`): [onInk]
/// - Active dark/terracotta pill foreground (bg = `palette.selectedPill`): [onSelectedPill]
/// - Status pills/banners: `[success|warn|danger|info|paid][Bg|Text]`
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;

  final Color ink;
  final Color ink70;
  final Color ink50;
  final Color ink30;
  final Color ink10;
  final Color ink05;

  final Color surface;
  final Color surfaceWarm;
  final Color counterPaper;

  final Color tableMineBg;
  final Color tableOtherBg;
  final Color tableDirtyBg;
  final Color tableReservedBg;
  final Color tableFreeBg;

  final Color readOnlyBannerBg;
  final Color readOnlyBannerText;

  final Color paper;
  final Color paperHint;
  final Color elevated;
  final Color hairline;
  final Color scrim;
  final Color terraSoft;
  final Color onTerraSoft;
  final Color terraText;
  final Color terraBorder;
  final Color tableMineWashStart;
  final Color tableMineWashEnd;
  final Color tableMineBorder;
  final Color tableFreeText;
  final Color tableOtherText;
  final Color tableDirtyText;
  final Color tableReservedText;
  final Color successBg;
  final Color successText;
  final Color warnBg;
  final Color warnText;
  final Color dangerBg;
  final Color dangerText;
  final Color infoBg;
  final Color infoText;
  final Color timerOkBg;
  final Color timerOkText;
  final Color timerWarnBg;
  final Color timerWarnText;
  final Color timerBadBg;
  final Color timerBadText;
  final Color paidBg;
  final Color paidText;
  final Color alertDeep;
  final Color onAlertDeep;
  final Color navBar;
  final Color navHairline;
  final Color selectedPill;
  final Color onSelectedPill;
  final Color onInk;

  const AppPalette._({
    required this.brightness,
    required this.ink,
    required this.ink70,
    required this.ink50,
    required this.ink30,
    required this.ink10,
    required this.ink05,
    required this.surface,
    required this.surfaceWarm,
    required this.counterPaper,
    required this.tableMineBg,
    required this.tableOtherBg,
    required this.tableDirtyBg,
    required this.tableReservedBg,
    required this.tableFreeBg,
    required this.readOnlyBannerBg,
    required this.readOnlyBannerText,
    required this.paper,
    required this.paperHint,
    required this.elevated,
    required this.hairline,
    required this.scrim,
    required this.terraSoft,
    required this.onTerraSoft,
    required this.terraText,
    required this.terraBorder,
    required this.tableMineWashStart,
    required this.tableMineWashEnd,
    required this.tableMineBorder,
    required this.tableFreeText,
    required this.tableOtherText,
    required this.tableDirtyText,
    required this.tableReservedText,
    required this.successBg,
    required this.successText,
    required this.warnBg,
    required this.warnText,
    required this.dangerBg,
    required this.dangerText,
    required this.infoBg,
    required this.infoText,
    required this.timerOkBg,
    required this.timerOkText,
    required this.timerWarnBg,
    required this.timerWarnText,
    required this.timerBadBg,
    required this.timerBadText,
    required this.paidBg,
    required this.paidText,
    required this.alertDeep,
    required this.onAlertDeep,
    required this.navBar,
    required this.navHairline,
    required this.selectedPill,
    required this.onSelectedPill,
    required this.onInk,
  });

  bool get isDark => brightness == Brightness.dark;

  List<BoxShadow> get cardShadow => AppShadows.flat;

  List<BoxShadow> get mineShadow => AppShadows.none;

  Color get mineWash => tableMineWashStart;

  TextStyle get caption => AppTypography.caption.copyWith(color: ink70);
  TextStyle get micro => AppTypography.micro.copyWith(color: ink70);

  /// System status & navigation bar overlay style aligned with [brightness].
  SystemUiOverlayStyle get systemUiOverlayStyle => SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: paper,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      );

  static const light = AppPalette._(
    brightness: Brightness.light,
    ink: AppColors.ink,
    ink70: AppColors.ink70,
    ink50: AppColors.ink50,
    ink30: AppColors.ink30,
    ink10: AppColors.ink10,
    ink05: AppColors.ink05,
    surface: AppColors.card,
    surfaceWarm: AppColors.paperWarm,
    counterPaper: AppColors.counterPaper,
    tableMineBg: AppColors.tableMineBg,
    tableOtherBg: AppColors.tableOtherBg,
    tableDirtyBg: AppColors.tableDirtyBg,
    tableReservedBg: AppColors.tableReservedBg,
    tableFreeBg: AppColors.tableFreeBg,
    readOnlyBannerBg: AppColors.readOnlyBannerBg,
    readOnlyBannerText: AppColors.readOnlyBannerText,
    paper: AppColors.paper,
    paperHint: AppColors.paperHint,
    elevated: AppColors.card,
    hairline: AppColors.hairline,
    scrim: AppColors.scrim,
    terraSoft: AppColors.terraSoft,
    onTerraSoft: AppColors.terraInk,
    terraText: AppColors.terraDeep,
    terraBorder: AppColors.terra300,
    tableMineWashStart: AppColors.tableMineWashStart,
    tableMineWashEnd: AppColors.tableMineWashEnd,
    tableMineBorder: AppColors.tableMineBorder,
    tableFreeText: AppColors.tableFreeText,
    tableOtherText: AppColors.tableOtherText,
    tableDirtyText: AppColors.tableDirtyText,
    tableReservedText: AppColors.tableReservedText,
    successBg: AppColors.tableFreeBg,
    successText: AppColors.tableFreeText,
    warnBg: AppColors.tableDirtyBg,
    warnText: AppColors.tableDirtyText,
    dangerBg: AppColors.timerBadBg,
    dangerText: AppColors.timerBadText,
    infoBg: AppColors.tableOtherBg,
    infoText: AppColors.tableOtherText,
    timerOkBg: AppColors.tableFreeBg,
    timerOkText: AppColors.tableFreeText,
    timerWarnBg: AppColors.tableDirtyBg,
    timerWarnText: AppColors.tableDirtyText,
    timerBadBg: AppColors.timerBadBg,
    timerBadText: AppColors.timerBadText,
    paidBg: Color(0xFFDDF3F0),
    paidText: Color(0xFF0B6E61),
    alertDeep: Color(0xFF0F5E30),
    onAlertDeep: Color(0xFFFFFFFF),
    navBar: Color(0xF0FFFFFF),
    navHairline: AppColors.hairline,
    selectedPill: AppColors.ink,
    onSelectedPill: Color(0xFFFFFFFF),
    onInk: Color(0xFFFFFFFF),
  );

  static const dark = AppPalette._(
    brightness: Brightness.dark,
    ink: Color(0xFFF5EEE3),
    ink70: Color(0xB3F5EEE3),
    ink50: Color(0x99F5EEE3),
    ink30: Color(0x80F5EEE3),
    ink10: Color(0x1AF5EEE3),
    ink05: Color(0x0DF5EEE3),
    surface: Color(0xFF231A11),
    surfaceWarm: Color(0xFF37291C),
    counterPaper: Color(0xFF2F2418),
    tableMineBg: Color(0xFF3D2417),
    tableOtherBg: Color(0xFF1D2B3D),
    tableDirtyBg: Color(0xFF3A2C12),
    tableReservedBg: Color(0xFF2C2140),
    tableFreeBg: Color(0xFF1C3024),
    readOnlyBannerBg: Color(0xFF3B2F10),
    readOnlyBannerText: Color(0xFFFCD34D),
    paper: Color(0xFF17110B),
    paperHint: Color(0xFF1E160F),
    elevated: Color(0xFF2D2217),
    hairline: Color(0x24F5EEE3),
    scrim: Color(0x8A000000),
    terraSoft: Color(0xFF462313),
    onTerraSoft: Color(0xFFFFB793),
    terraText: Color(0xFFFF9E7D),
    terraBorder: Color(0x73FF9E7D),
    tableMineWashStart: Color(0xFF3A2114),
    tableMineWashEnd: Color(0xFF2C1A10),
    tableMineBorder: Color(0x8CE05D38),
    tableFreeText: Color(0xFF7BE0A8),
    tableOtherText: Color(0xFF9CC3FF),
    tableDirtyText: Color(0xFFFFD37A),
    tableReservedText: Color(0xFFD7B8FF),
    successBg: Color(0xFF1C3024),
    successText: Color(0xFF7BE0A8),
    warnBg: Color(0xFF3A2C12),
    warnText: Color(0xFFFFD37A),
    dangerBg: Color(0xFF46201B),
    dangerText: Color(0xFFFF9C8F),
    infoBg: Color(0xFF1D2B3D),
    infoText: Color(0xFF9CC3FF),
    timerOkBg: Color(0xFF1C3024),
    timerOkText: Color(0xFF7BE0A8),
    timerWarnBg: Color(0xFF3A2C12),
    timerWarnText: Color(0xFFFFD37A),
    timerBadBg: Color(0xFF46201B),
    timerBadText: Color(0xFFFF9C8F),
    paidBg: Color(0xFF12332F),
    paidText: Color(0xFF6FD9C8),
    alertDeep: Color(0xFF0F5E30),
    onAlertDeep: Color(0xFFFFFFFF),
    navBar: Color(0xF01E1710),
    navHairline: Color(0x24F5EEE3),
    selectedPill: Color(0xFFC24417),
    onSelectedPill: Color(0xFFFFFFFF),
    onInk: Color(0xFF17110B),
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? ink,
    Color? ink70,
    Color? ink50,
    Color? ink30,
    Color? ink10,
    Color? ink05,
    Color? surface,
    Color? surfaceWarm,
    Color? counterPaper,
    Color? tableMineBg,
    Color? tableOtherBg,
    Color? tableDirtyBg,
    Color? tableReservedBg,
    Color? tableFreeBg,
    Color? readOnlyBannerBg,
    Color? readOnlyBannerText,
    Color? paper,
    Color? paperHint,
    Color? elevated,
    Color? hairline,
    Color? scrim,
    Color? terraSoft,
    Color? onTerraSoft,
    Color? terraText,
    Color? terraBorder,
    Color? tableMineWashStart,
    Color? tableMineWashEnd,
    Color? tableMineBorder,
    Color? tableFreeText,
    Color? tableOtherText,
    Color? tableDirtyText,
    Color? tableReservedText,
    Color? successBg,
    Color? successText,
    Color? warnBg,
    Color? warnText,
    Color? dangerBg,
    Color? dangerText,
    Color? infoBg,
    Color? infoText,
    Color? timerOkBg,
    Color? timerOkText,
    Color? timerWarnBg,
    Color? timerWarnText,
    Color? timerBadBg,
    Color? timerBadText,
    Color? paidBg,
    Color? paidText,
    Color? alertDeep,
    Color? onAlertDeep,
    Color? navBar,
    Color? navHairline,
    Color? selectedPill,
    Color? onSelectedPill,
    Color? onInk,
  }) =>
      AppPalette._(
        brightness: brightness ?? this.brightness,
        ink: ink ?? this.ink,
        ink70: ink70 ?? this.ink70,
        ink50: ink50 ?? this.ink50,
        ink30: ink30 ?? this.ink30,
        ink10: ink10 ?? this.ink10,
        ink05: ink05 ?? this.ink05,
        surface: surface ?? this.surface,
        surfaceWarm: surfaceWarm ?? this.surfaceWarm,
        counterPaper: counterPaper ?? this.counterPaper,
        tableMineBg: tableMineBg ?? this.tableMineBg,
        tableOtherBg: tableOtherBg ?? this.tableOtherBg,
        tableDirtyBg: tableDirtyBg ?? this.tableDirtyBg,
        tableReservedBg: tableReservedBg ?? this.tableReservedBg,
        tableFreeBg: tableFreeBg ?? this.tableFreeBg,
        readOnlyBannerBg: readOnlyBannerBg ?? this.readOnlyBannerBg,
        readOnlyBannerText: readOnlyBannerText ?? this.readOnlyBannerText,
        paper: paper ?? this.paper,
        paperHint: paperHint ?? this.paperHint,
        elevated: elevated ?? this.elevated,
        hairline: hairline ?? this.hairline,
        scrim: scrim ?? this.scrim,
        terraSoft: terraSoft ?? this.terraSoft,
        onTerraSoft: onTerraSoft ?? this.onTerraSoft,
        terraText: terraText ?? this.terraText,
        terraBorder: terraBorder ?? this.terraBorder,
        tableMineWashStart: tableMineWashStart ?? this.tableMineWashStart,
        tableMineWashEnd: tableMineWashEnd ?? this.tableMineWashEnd,
        tableMineBorder: tableMineBorder ?? this.tableMineBorder,
        tableFreeText: tableFreeText ?? this.tableFreeText,
        tableOtherText: tableOtherText ?? this.tableOtherText,
        tableDirtyText: tableDirtyText ?? this.tableDirtyText,
        tableReservedText: tableReservedText ?? this.tableReservedText,
        successBg: successBg ?? this.successBg,
        successText: successText ?? this.successText,
        warnBg: warnBg ?? this.warnBg,
        warnText: warnText ?? this.warnText,
        dangerBg: dangerBg ?? this.dangerBg,
        dangerText: dangerText ?? this.dangerText,
        infoBg: infoBg ?? this.infoBg,
        infoText: infoText ?? this.infoText,
        timerOkBg: timerOkBg ?? this.timerOkBg,
        timerOkText: timerOkText ?? this.timerOkText,
        timerWarnBg: timerWarnBg ?? this.timerWarnBg,
        timerWarnText: timerWarnText ?? this.timerWarnText,
        timerBadBg: timerBadBg ?? this.timerBadBg,
        timerBadText: timerBadText ?? this.timerBadText,
        paidBg: paidBg ?? this.paidBg,
        paidText: paidText ?? this.paidText,
        alertDeep: alertDeep ?? this.alertDeep,
        onAlertDeep: onAlertDeep ?? this.onAlertDeep,
        navBar: navBar ?? this.navBar,
        navHairline: navHairline ?? this.navHairline,
        selectedPill: selectedPill ?? this.selectedPill,
        onSelectedPill: onSelectedPill ?? this.onSelectedPill,
        onInk: onInk ?? this.onInk,
      );

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return AppPalette._(
      brightness: t < 0.5 ? brightness : other.brightness,
      ink: l(ink, other.ink),
      ink70: l(ink70, other.ink70),
      ink50: l(ink50, other.ink50),
      ink30: l(ink30, other.ink30),
      ink10: l(ink10, other.ink10),
      ink05: l(ink05, other.ink05),
      surface: l(surface, other.surface),
      surfaceWarm: l(surfaceWarm, other.surfaceWarm),
      counterPaper: l(counterPaper, other.counterPaper),
      tableMineBg: l(tableMineBg, other.tableMineBg),
      tableOtherBg: l(tableOtherBg, other.tableOtherBg),
      tableDirtyBg: l(tableDirtyBg, other.tableDirtyBg),
      tableReservedBg: l(tableReservedBg, other.tableReservedBg),
      tableFreeBg: l(tableFreeBg, other.tableFreeBg),
      readOnlyBannerBg: l(readOnlyBannerBg, other.readOnlyBannerBg),
      readOnlyBannerText: l(readOnlyBannerText, other.readOnlyBannerText),
      paper: l(paper, other.paper),
      paperHint: l(paperHint, other.paperHint),
      elevated: l(elevated, other.elevated),
      hairline: l(hairline, other.hairline),
      scrim: l(scrim, other.scrim),
      terraSoft: l(terraSoft, other.terraSoft),
      onTerraSoft: l(onTerraSoft, other.onTerraSoft),
      terraText: l(terraText, other.terraText),
      terraBorder: l(terraBorder, other.terraBorder),
      tableMineWashStart: l(tableMineWashStart, other.tableMineWashStart),
      tableMineWashEnd: l(tableMineWashEnd, other.tableMineWashEnd),
      tableMineBorder: l(tableMineBorder, other.tableMineBorder),
      tableFreeText: l(tableFreeText, other.tableFreeText),
      tableOtherText: l(tableOtherText, other.tableOtherText),
      tableDirtyText: l(tableDirtyText, other.tableDirtyText),
      tableReservedText: l(tableReservedText, other.tableReservedText),
      successBg: l(successBg, other.successBg),
      successText: l(successText, other.successText),
      warnBg: l(warnBg, other.warnBg),
      warnText: l(warnText, other.warnText),
      dangerBg: l(dangerBg, other.dangerBg),
      dangerText: l(dangerText, other.dangerText),
      infoBg: l(infoBg, other.infoBg),
      infoText: l(infoText, other.infoText),
      timerOkBg: l(timerOkBg, other.timerOkBg),
      timerOkText: l(timerOkText, other.timerOkText),
      timerWarnBg: l(timerWarnBg, other.timerWarnBg),
      timerWarnText: l(timerWarnText, other.timerWarnText),
      timerBadBg: l(timerBadBg, other.timerBadBg),
      timerBadText: l(timerBadText, other.timerBadText),
      paidBg: l(paidBg, other.paidBg),
      paidText: l(paidText, other.paidText),
      alertDeep: l(alertDeep, other.alertDeep),
      onAlertDeep: l(onAlertDeep, other.onAlertDeep),
      navBar: l(navBar, other.navBar),
      navHairline: l(navHairline, other.navHairline),
      selectedPill: l(selectedPill, other.selectedPill),
      onSelectedPill: l(onSelectedPill, other.onSelectedPill),
      onInk: l(onInk, other.onInk),
    );
  }

  static AppPalette of(BuildContext context) {
    final ext = Theme.of(context).extension<AppPalette>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

extension AppPaletteX on BuildContext {
  AppPalette get palette => AppPalette.of(this);
}

class AppRadii {
  AppRadii._();
  static const xs = Radius.circular(8);
  static const sm = Radius.circular(12);
  static const md = Radius.circular(14);
  static const lg = Radius.circular(18);
  static const xl = Radius.circular(28);
  static const pill = Radius.circular(9999);
}

class AppSpacing {
  AppSpacing._();
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

class AppTypography {
  AppTypography._();

  static const String inter = 'Inter';
  static const String cormorant = 'Cormorant';

  static const TextStyle displayLg = TextStyle(
    fontFamily: cormorant,
    fontWeight: FontWeight.w600,
    fontSize: 36,
    height: 1.1,
    letterSpacing: -0.54,
  );

  static const TextStyle displayMd = TextStyle(
    fontFamily: cormorant,
    fontWeight: FontWeight.w500,
    fontSize: 28,
    height: 1.15,
    letterSpacing: -0.3,
  );

  static const TextStyle tableName = TextStyle(
    fontFamily: cormorant,
    fontWeight: FontWeight.w700,
    fontSize: 34,
    height: 1.05,
    letterSpacing: -0.51,
  );

  static const TextStyle sheetTitle = TextStyle(
    fontFamily: cormorant,
    fontWeight: FontWeight.w600,
    fontSize: 26,
    height: 1.15,
    letterSpacing: -0.39,
  );

  static const TextStyle headline = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w700,
    fontSize: 22,
    height: 1.2,
    letterSpacing: -0.2,
  );

  static const TextStyle title = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w600,
    fontSize: 17,
    height: 1.25,
  );

  static const TextStyle body = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w400,
    fontSize: 15,
    height: 1.4,
  );

  static const TextStyle bodyMd = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w500,
    fontSize: 15,
    height: 1.4,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.3,
    letterSpacing: 0.1,
  );

  static const TextStyle micro = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w600,
    fontSize: 11,
    height: 1.2,
    letterSpacing: 0.6,
  );

  static const TextStyle pill = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w700,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0.4,
  );

  static const TextStyle navLabel = TextStyle(
    fontFamily: inter,
    fontWeight: FontWeight.w700,
    fontSize: 9,
    height: 1.2,
    letterSpacing: 0.3,
  );

  static const TextStyle mono = TextStyle(
    fontFamily: 'monospace',
    fontWeight: FontWeight.w500,
    fontSize: 14,
  );
}

class AppShadows {
  AppShadows._();

  static const List<BoxShadow> none = <BoxShadow>[];

  static const List<BoxShadow> flat = [
    BoxShadow(color: Color(0x1F140E08), blurRadius: 8, offset: Offset(0, 3)),
  ];

  static const List<BoxShadow> card = flat;
  static const List<BoxShadow> elevated = flat;
  static const List<BoxShadow> glass = flat;

  static const List<BoxShadow> terraWash = none;
  static const List<BoxShadow> terraGlow = none;
  static const List<BoxShadow> logoGlow = none;

  static List<BoxShadow> glassFor(BuildContext context) => flat;

  static List<BoxShadow> elevatedFor(BuildContext context) => flat;

  static List<BoxShadow> cardFor(BuildContext context) => flat;

  static List<BoxShadow> mineFor(BuildContext context) => none;
}

class AppAlphas {
  AppAlphas._();

  static const double overlayHeavy = 0.92;
  static const double overlayMedium = 0.68;
  static const double overlayLight = 0.35;

  static const double glassTintLight = 0.06;
  static const double glassTintMedium = 0.10;
  static const double glassTintHeavy = 0.18;
  static const double glassTintDanger = 0.22;

  static const double badgeLight = 0.10;
  static const double badgeMedium = 0.14;
  static const double badgeStrong = 0.20;

  static const double buttonHover = 0.50;
  static const double buttonPressed = 0.60;
  static const double buttonDisabled = 0.30;

  static const double successOverlay = 0.14;
  static const double warnOverlay = 0.12;
  static const double dangerOverlay = 0.12;
  static const double infoOverlay = 0.10;

  static const double chipDefault = 0.08;
  static const double chipActive = 0.18;
  static const double chipAmber = 0.22;

  static const double dividerLight = 0.08;
  static const double dividerMedium = 0.12;

  static const double progressBg = 0.10;

  static const double bannerDanger = 0.12;
  static const double bannerWarn = 0.18;
}

class AppRadiiValues {
  AppRadiiValues._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double pill = 9999;
}

class AppTouchTargets {
  AppTouchTargets._();

  static const double minimum = 48;

  static const double standard = 48;

  static const double control = 48;

  static const double chip = 48;

  static const double tab = 48;

  static const double iconButton = 48;

  static const double cta = 56;
}

class AppControlSizes {
  AppControlSizes._();

  static const double sheetHandleWidth = 40;
  static const double sheetHandleHeight = 4;

  static const double iconTile = 44;

  static const double avatar = 56;
}

class AppIconSizes {
  AppIconSizes._();

  static const double micro = 12;

  static const double control = 16;

  static const double standard = 18;

  static const double body = 20;

  static const double title = 22;

  static const double headline = 28;

  static const double display = 36;
}

class AppSheetPadding {
  AppSheetPadding._();

  static const EdgeInsets sheet = EdgeInsets.all(20);

  static const EdgeInsets compact = EdgeInsets.all(16);

  static const EdgeInsets large = EdgeInsets.all(24);

  static const EdgeInsets content =
      EdgeInsets.symmetric(horizontal: 20, vertical: 16);

  static const EdgeInsets input =
      EdgeInsets.symmetric(horizontal: 16, vertical: 12);
}

class AppSectionSpacing {
  AppSectionSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

class AppMotion {
  AppMotion._();

  static const Duration quick = Duration(milliseconds: 120);
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration standard = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration xslow = Duration(milliseconds: 600);

  static const Curve entrance = Curves.easeOutCubic;

  static const Curve exit = Curves.easeIn;

  static const Curve symmetric = Curves.easeInOut;

  static const Curve spring = Curves.elasticOut;
}

class AppChipPadding {
  AppChipPadding._();

  static const EdgeInsets filterChip =
      EdgeInsets.symmetric(horizontal: 14, vertical: 12);

  static const EdgeInsets compactChip =
      EdgeInsets.symmetric(horizontal: 12, vertical: 10);

  static const EdgeInsets statusBadge =
      EdgeInsets.symmetric(horizontal: 8, vertical: 4);

  static const EdgeInsets sectionLabel =
      EdgeInsets.symmetric(horizontal: 14, vertical: 8);
}

class AppBreakpoints {
  AppBreakpoints._();

  static const double tablet = 600;

  static const double tabletWide = 920;
}

enum AppSizeClass { phone, tablet, tabletWide }

extension AdaptiveContext on BuildContext {
  double get _w => MediaQuery.sizeOf(this).width;

  AppSizeClass get sizeClass => _w >= AppBreakpoints.tabletWide
      ? AppSizeClass.tabletWide
      : _w >= AppBreakpoints.tablet
          ? AppSizeClass.tablet
          : AppSizeClass.phone;

  bool get isPhone => sizeClass == AppSizeClass.phone;
  bool get isTabletUp => _w >= AppBreakpoints.tablet;

  bool get isTabletWide => _w >= AppBreakpoints.tabletWide;

  T adaptive<T>({required T phone, T? tablet}) => switch (sizeClass) {
        AppSizeClass.phone => phone,
        AppSizeClass.tablet || AppSizeClass.tabletWide => tablet ?? phone,
      };

  double get tableTileExtent => adaptive(phone: 182, tablet: 192);

  double get tableTileMainExtent =>
      tableTileExtent / 1.3 * effectiveTextScale.clamp(1.0, 1.55) + 8;

  double get sheetBottomInset => math.max(
        MediaQuery.viewInsetsOf(this).bottom,
        MediaQuery.viewPaddingOf(this).bottom,
      );

  double get effectiveTextScale =>
      (MediaQuery.textScalerOf(this).scale(100) / 100).clamp(1.0, 2.0);

  bool get reduceMotion => AppPerf.reduceEffects(this);
}

extension AdaptiveConstraints on BoxConstraints {
  bool get isTwoPane => maxWidth >= AppBreakpoints.tabletWide;
}

class AppPerf {
  AppPerf._();

  static bool reduceEffects(BuildContext context) =>
      PerfInheritedScope.maybeOf(context)?.reduceEffects ??
      MediaQuery.of(context).disableAnimations;

  static PerfMode mode(BuildContext context) =>
      PerfInheritedScope.maybeOf(context)?.mode ?? PerfMode.auto;

  static PerfTier tier(BuildContext context) =>
      PerfInheritedScope.maybeOf(context)?.tier ?? PerfTier.capable;

  static const double listCacheExtent = 500;

  static const double gridCacheExtent = 400;

  static double listCacheExtentFor(BuildContext context) =>
      tier(context) == PerfTier.low ? 220 : listCacheExtent;

  static double gridCacheExtentFor(BuildContext context) =>
      tier(context) == PerfTier.low ? 180 : gridCacheExtent;
}
