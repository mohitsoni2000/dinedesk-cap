import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/money.dart';
import 'package:restro/models/token.dart';
import 'package:restro/motion/kinetic_counter.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/theme/theme_mode_provider.dart';
import 'package:restro/theme/tokens.dart';
import 'package:restro/widgets/app_card.dart';
import 'package:restro/widgets/app_input_box.dart';
import 'package:restro/widgets/app_surface.dart';
import 'package:restro/widgets/coupon_sheet.dart';
import 'package:restro/widgets/customer_sheet.dart';
import 'package:restro/widgets/discount_sheet.dart';
import 'package:restro/widgets/gate/manual_ticket_sheet.dart';
import 'package:restro/widgets/liquid_chrome.dart';
import 'package:restro/widgets/manual_entry_sheet.dart';
import 'package:restro/widgets/note_tag_chips.dart';
import 'package:restro/widgets/offers_sheet.dart';
import 'package:restro/widgets/qr_capture.dart';
import 'package:restro/widgets/token_badge.dart';
import 'package:shared_preferences/shared_preferences.dart';

Color _compositeOver(Color fg, Color bg) {
  final double a = fg.a;
  return Color.from(
    alpha: 1.0,
    red: fg.r * a + bg.r * (1.0 - a),
    green: fg.g * a + bg.g * (1.0 - a),
    blue: fg.b * a + bg.b * (1.0 - a),
  );
}

double _relativeLuminance(Color c) {
  double lin(double channel) => channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrastRatio(Color fg, Color bg) {
  final Color opaqueFg = _compositeOver(fg, bg);
  final double l1 = _relativeLuminance(opaqueFg);
  final double l2 = _relativeLuminance(bg);
  final double hi = math.max(l1, l2);
  final double lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void _expectAaContrast(
  String label,
  Color fg,
  Color bg, {
  double minRatio = 4.5,
}) {
  final double ratio = _contrastRatio(fg, bg);
  expect(
    ratio,
    greaterThanOrEqualTo(minRatio),
    reason: '$label contrast ${ratio.toStringAsFixed(2)}:1 is below $minRatio:1',
  );
}

void main() {
  group('AppPalette semantic contrast invariants (light & dark)', () {
    for (final (String mode, AppPalette p) in <(String, AppPalette)>[
      ('light', AppPalette.light),
      ('dark', AppPalette.dark),
    ]) {
      test('$mode: every semantic foreground/background pair clears WCAG AA',
          () {
        _expectAaContrast('$mode onTerraSoft/terraSoft', p.onTerraSoft, p.terraSoft);
        _expectAaContrast('$mode terraText/paper', p.terraText, p.paper);
        _expectAaContrast('$mode terraText/surface', p.terraText, p.surface);
        _expectAaContrast('$mode terraText/elevated', p.terraText, p.elevated);
        _expectAaContrast(
            '$mode terraText/surfaceWarm', p.terraText, p.surfaceWarm);
        _expectAaContrast('$mode onInk/ink', p.onInk, p.ink);
        _expectAaContrast(
            '$mode onSelectedPill/selectedPill', p.onSelectedPill, p.selectedPill);
        _expectAaContrast('$mode onAlertDeep/alertDeep', p.onAlertDeep, p.alertDeep);
        _expectAaContrast('$mode successText/successBg', p.successText, p.successBg);
        _expectAaContrast('$mode warnText/warnBg', p.warnText, p.warnBg);
        _expectAaContrast('$mode dangerText/dangerBg', p.dangerText, p.dangerBg);
        _expectAaContrast('$mode infoText/infoBg', p.infoText, p.infoBg);
        _expectAaContrast('$mode paidText/paidBg', p.paidText, p.paidBg);
        _expectAaContrast('$mode timerOkText/timerOkBg', p.timerOkText, p.timerOkBg);
        _expectAaContrast(
            '$mode timerWarnText/timerWarnBg', p.timerWarnText, p.timerWarnBg);
        _expectAaContrast(
            '$mode timerBadText/timerBadBg', p.timerBadText, p.timerBadBg);
        _expectAaContrast(
            '$mode tableFreeText/tableFreeBg', p.tableFreeText, p.tableFreeBg);
        _expectAaContrast(
            '$mode tableOtherText/tableOtherBg', p.tableOtherText, p.tableOtherBg);
        _expectAaContrast(
            '$mode tableDirtyText/tableDirtyBg', p.tableDirtyText, p.tableDirtyBg);
        _expectAaContrast('$mode tableReservedText/tableReservedBg',
            p.tableReservedText, p.tableReservedBg);
        _expectAaContrast('$mode readOnlyBannerText/Bg',
            p.readOnlyBannerText, p.readOnlyBannerBg);
      });
    }

    test('dark elevation ladder steps upward from canvas to warm inset', () {
      const AppPalette dark = AppPalette.dark;
      final double lPaper = _relativeLuminance(dark.paper);
      final double lHint = _relativeLuminance(dark.paperHint);
      final double lSurface = _relativeLuminance(dark.surface);
      final double lElevated = _relativeLuminance(dark.elevated);
      final double lWarm = _relativeLuminance(dark.surfaceWarm);

      expect(lPaper, lessThan(lHint));
      expect(lHint, lessThan(lSurface));
      expect(lSurface, lessThan(lElevated));
      expect(lElevated, lessThan(lWarm));
    });
  });

  group('ThemeData & ThemeExtension<AppPalette> synchronization', () {
    test('light and dark ThemeData expose synchronized AppPalette & ColorScheme',
        () {
      for (final (ThemeData theme, AppPalette palette) in <(ThemeData, AppPalette)>[
        (AppTheme.light(), AppPalette.light),
        (AppTheme.dark(), AppPalette.dark),
      ]) {
        expect(theme.extension<AppPalette>(), equals(palette));
        expect(theme.scaffoldBackgroundColor, equals(palette.paper));
        expect(theme.colorScheme.brightness, equals(palette.brightness));
        expect(theme.colorScheme.surface, equals(palette.surface));
        expect(theme.colorScheme.onSurface, equals(palette.ink));
        expect(theme.colorScheme.surfaceContainerHigh, equals(palette.elevated));
        expect(
            theme.colorScheme.surfaceContainerHighest, equals(palette.surfaceWarm));
        expect(theme.colorScheme.primaryContainer, equals(palette.terraSoft));
        expect(
            theme.colorScheme.onPrimaryContainer, equals(palette.onTerraSoft));
        expect(theme.colorScheme.inverseSurface, equals(palette.ink));
        expect(theme.colorScheme.onInverseSurface, equals(palette.onInk));
        expect(theme.colorScheme.surfaceTint, equals(Colors.transparent));
        expect(theme.bottomSheetTheme.backgroundColor, equals(palette.elevated));
        expect(theme.dialogTheme.backgroundColor, equals(palette.elevated));
        expect(theme.appBarTheme.systemOverlayStyle,
            equals(palette.systemUiOverlayStyle));
      }
    });

    test('inputDecorationTheme avoids opaque fill and outline overrides', () {
      for (final (ThemeData theme, AppPalette palette) in <(ThemeData, AppPalette)>[
        (AppTheme.light(), AppPalette.light),
        (AppTheme.dark(), AppPalette.dark),
      ]) {
        expect(theme.canvasColor, equals(palette.paper));
        expect(theme.cardColor, equals(palette.surface));
        expect(theme.inputDecorationTheme.filled, isFalse);
        expect(theme.inputDecorationTheme.enabledBorder, isNull);
        expect(theme.inputDecorationTheme.focusedBorder, isNull);
        expect(theme.inputDecorationTheme.focusColor, equals(Colors.transparent));
        expect(theme.inputDecorationTheme.hoverColor, equals(Colors.transparent));

        final Color focusedFill = WidgetStateProperty.resolveAs<Color?>(
          theme.inputDecorationTheme.fillColor,
          <WidgetState>{WidgetState.focused},
        )!;
        expect(focusedFill, equals(palette.surface));

        final Color disabledFill = WidgetStateProperty.resolveAs<Color?>(
          theme.inputDecorationTheme.fillColor,
          <WidgetState>{WidgetState.disabled},
        )!;
        expect(disabledFill, equals(palette.paperHint));

        final InputBorder focusedBorder =
            WidgetStateProperty.resolveAs<InputBorder?>(
          theme.inputDecorationTheme.border,
          <WidgetState>{WidgetState.focused},
        )!;
        expect(focusedBorder, isA<OutlineInputBorder>());
        expect(
          (focusedBorder as OutlineInputBorder).borderSide.color,
          equals(palette.terraBorder),
        );
      }
    });

    test('systemUiOverlayStyle matches dark and light system bar expectations',
        () {
      final SystemUiOverlayStyle lightOverlay =
          AppPalette.light.systemUiOverlayStyle;
      final SystemUiOverlayStyle darkOverlay =
          AppPalette.dark.systemUiOverlayStyle;

      expect(lightOverlay.statusBarIconBrightness, equals(Brightness.dark));
      expect(lightOverlay.systemNavigationBarIconBrightness,
          equals(Brightness.dark));
      expect(lightOverlay.systemNavigationBarColor,
          equals(AppPalette.light.paper));

      expect(darkOverlay.statusBarIconBrightness, equals(Brightness.light));
      expect(darkOverlay.systemNavigationBarIconBrightness,
          equals(Brightness.light));
      expect(darkOverlay.systemNavigationBarColor,
          equals(AppPalette.dark.paper));
    });

    test('AppPalette.lerp smoothly interpolates across themes', () {
      final AppPalette mid = AppPalette.light.lerp(AppPalette.dark, 0.5);
      expect(mid.brightness, equals(Brightness.dark));
      expect(
          mid.paper,
          equals(Color.lerp(AppPalette.light.paper, AppPalette.dark.paper, 0.5)));
      expect(
          mid.terraText,
          equals(Color.lerp(
              AppPalette.light.terraText, AppPalette.dark.terraText, 0.5)));
    });
  });

  group('Widget dark theme & sync behavior', () {
    testWidgets('themeModeProvider switch updates AppPalette & overlay region',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      late BuildContext capturedContext;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (BuildContext context, WidgetRef ref, _) => MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ref.watch(themeModeProvider),
              builder: (BuildContext ctx, Widget? child) =>
                  AnnotatedRegion<SystemUiOverlayStyle>(
                value: AppPalette.of(ctx).systemUiOverlayStyle,
                child: child ?? const SizedBox(),
              ),
              home: Builder(
                builder: (BuildContext ctx) {
                  capturedContext = ctx;
                  return Scaffold(
                    body: Text(
                      'Theme probe',
                      style: TextStyle(color: ctx.palette.ink),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(capturedContext.palette.brightness, equals(Brightness.light));
      expect(find.byType(AnnotatedRegion<SystemUiOverlayStyle>), findsWidgets);

      await container.read(themeModeProvider.notifier).set(ThemeMode.dark);
      await tester.pumpAndSettle();

      expect(capturedContext.palette.brightness, equals(Brightness.dark));
      expect(capturedContext.palette.paper, equals(AppPalette.dark.paper));

      final AnnotatedRegion<SystemUiOverlayStyle> region =
          tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(region.value.statusBarIconBrightness, equals(Brightness.light));
    });

    testWidgets(
        'AppSurface sheet shell uses elevated while nested AppCard uses surface in dark mode',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(
            body: AppSurface(
              borderRadius: BorderRadius.vertical(top: AppRadii.xl),
              padding: EdgeInsets.all(16),
              child: AppCard(
                key: ValueKey<String>('nested-card'),
                child: Text('Inside sheet'),
              ),
            ),
          ),
        ),
      );

      final Material sheetMaterial = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(AppSurface).first,
              matching: find.byType(Material),
            )
            .first,
      );
      final Material cardMaterial = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(const ValueKey<String>('nested-card')),
              matching: find.byType(Material),
            )
            .first,
      );

      expect(sheetMaterial.color, equals(AppPalette.dark.elevated));
      expect(cardMaterial.color, equals(AppPalette.dark.surface));
      expect(sheetMaterial.color, isNot(equals(cardMaterial.color)));
    });

    testWidgets(
        'ManualEntrySheet text fields stay transparent even in light ThemeMode',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.light,
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => ManualEntrySheet.show(context),
                    child: const Text('Open manual'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open manual'));
      await tester.pumpAndSettle();

      final Finder fields = find.byType(TextField);
      expect(fields, findsNWidgets(3));
      for (final TextField tf in tester.widgetList<TextField>(fields)) {
        expect(tf.style?.color, equals(Colors.white));
        expect(tf.decoration?.filled, isFalse);
        expect(tf.decoration?.border, equals(InputBorder.none));
      }
    });

    testWidgets(
        'LiquidBottomNav active tab uses readable dark terraText in dark mode',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: Scaffold(
            bottomNavigationBar: LiquidBottomNav(
              currentIndex: 0,
              onTap: (_) {},
              items: const <LiquidNavItem>[
                LiquidNavItem(icon: Icons.table_bar_outlined, label: 'TABLES'),
                LiquidNavItem(icon: Icons.history, label: 'HISTORY'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Text activeLabel = tester.widget<Text>(find.text('TABLES'));
      expect(
        activeLabel.style?.color?.toARGB32(),
        equals(AppPalette.dark.terraText.toARGB32()),
      );
      expect(
        _contrastRatio(
          activeLabel.style!.color!,
          _compositeOver(AppPalette.dark.terraSoft, AppPalette.dark.navBar),
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('KineticRupeeCounter and KineticKotNumber clear AA in both themes',
        (WidgetTester tester) async {
      for (final (ThemeMode mode, AppPalette palette)
          in <(ThemeMode, AppPalette)>[
        (ThemeMode.light, AppPalette.light),
        (ThemeMode.dark, AppPalette.dark),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: Scaffold(
              body: Column(
                children: <Widget>[
                  const KineticRupeeCounter(amount: 250, fontSize: 20),
                  const KineticKotNumber(number: 42, fontSize: 40),
                  const PaymentTagChip(paid: true),
                  const PaymentTagChip(paid: false),
                  const FulfillmentChip(type: FulfillmentType.takeaway),
                  NoteTagChips(
                    controller: TextEditingController(text: 'Spicy'),
                    tags: const <String>['Spicy', 'No onion'],
                    onChanged: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Text rupeeText = tester.widget<Text>(find.text('₹250'));
        expect(rupeeText.style?.color, equals(palette.ink));
        expect(
          _contrastRatio(rupeeText.style!.color!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        final Text kotText = tester.widget<Text>(find.text('#0042'));
        expect(kotText.style?.color, equals(palette.warnText));
        expect(
          _contrastRatio(kotText.style!.color!, palette.paper),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(kotText.style!.color!, palette.warnBg),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('Focused dark-mode input contrast & surface invariants', () {
    Color resolveInputBackground(WidgetTester tester, Finder fieldFinder) {
      final InputDecorator decorator = tester.widget<InputDecorator>(
        find.descendant(of: fieldFinder, matching: find.byType(InputDecorator)),
      );
      if (decorator.decoration.filled == true &&
          decorator.decoration.fillColor != null) {
        return decorator.decoration.fillColor!;
      }
      for (final Element ancestor in find
          .ancestor(
            of: fieldFinder,
            matching: find.byWidgetPredicate((Widget w) {
              if (w is DecoratedBox && w.decoration is BoxDecoration) {
                return (w.decoration as BoxDecoration).color != null;
              }
              if (w is Material &&
                  w.color != null &&
                  w.color != Colors.transparent) {
                return true;
              }
              return false;
            }),
          )
          .evaluate()) {
        final Widget w = ancestor.widget;
        if (w is DecoratedBox && w.decoration is BoxDecoration) {
          final Color raw = (w.decoration as BoxDecoration).color!;
          if (raw.a >= 0.99) return raw;
          return _compositeOver(raw, AppPalette.dark.elevated);
        }
        if (w is Material && w.color != null) {
          return w.color!;
        }
      }
      return AppPalette.dark.paper;
    }

    Future<void> focusTypeAndVerifyDarkContrast(
      WidgetTester tester,
      String label,
      Finder fieldFinder,
    ) async {
      await tester.ensureVisible(fieldFinder);
      await tester.tap(fieldFinder);
      await tester.pumpAndSettle();
      await tester.enterText(fieldFinder, 'Test 123');
      await tester.pump();

      final InputDecorator decorator = tester.widget<InputDecorator>(
        find.descendant(of: fieldFinder, matching: find.byType(InputDecorator)),
      );
      expect(decorator.isFocused, isTrue, reason: '$label should gain focus');
      expect(decorator.decoration.focusColor, equals(Colors.transparent),
          reason: '$label must not apply a white focus wash');
      expect(decorator.decoration.hoverColor, equals(Colors.transparent),
          reason: '$label must not apply a white hover wash');

      final EditableText editable = tester.widget<EditableText>(
        find.descendant(of: fieldFinder, matching: find.byType(EditableText)),
      );
      final Color bg = resolveInputBackground(tester, fieldFinder);
      expect(
        _relativeLuminance(bg),
        lessThan(0.12),
        reason: '$label focused background $bg must stay dark in dark mode',
      );
      expect(editable.style.color, isNotNull);
      _expectAaContrast(
        '$label focused text/bg',
        editable.style.color!,
        bg,
      );
    }

    testWidgets(
        'AppTheme.dark inputs keep dark fill and AA text contrast when focused and hovered',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(
            body: Column(
              children: <Widget>[
                TextField(
                  key: ValueKey<String>('bare-field'),
                ),
                TextField(
                  key: ValueKey<String>('filled-default-field'),
                  decoration: InputDecoration(filled: true),
                ),
                AppInputBox(
                  child: TextField(
                    key: ValueKey<String>('app-input-box-field'),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                AppSurface(
                  child: TextField(
                    key: ValueKey<String>('surface-field'),
                    decoration: InputDecoration(border: InputBorder.none),
                  ),
                ),
                AppCard(
                  child: TextField(
                    key: ValueKey<String>('card-field'),
                    decoration: InputDecoration(border: InputBorder.none),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final TestGesture hover =
          await tester.createGesture(kind: PointerDeviceKind.mouse);
      await hover.addPointer(location: Offset.zero);
      addTearDown(hover.removePointer);

      for (final String keyName in const <String>[
        'bare-field',
        'filled-default-field',
        'app-input-box-field',
        'surface-field',
        'card-field',
      ]) {
        final Finder f = find.byKey(ValueKey<String>(keyName));
        await hover.moveTo(tester.getCenter(f));
        await tester.pump();
        await focusTypeAndVerifyDarkContrast(tester, keyName, f);
      }
    });

    testWidgets(
        'AppInputBox highlights border cleanly on focus while locking dark surface',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(
            body: Column(
              children: <Widget>[
                AppInputBox(
                  key: ValueKey<String>('focus-box'),
                  child: TextField(
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                AppInputBox(
                  key: ValueKey<String>('error-box'),
                  hasError: true,
                  child: TextField(
                    decoration: InputDecoration(border: InputBorder.none),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      BoxDecoration readBoxDecoration(String keyName) => tester
          .widget<AnimatedContainer>(
            find.descendant(
              of: find.byKey(ValueKey<String>(keyName)),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .decoration! as BoxDecoration;

      final BoxDecoration initialDec = readBoxDecoration('focus-box');
      expect(initialDec.color, equals(AppPalette.dark.surface));
      expect((initialDec.border! as Border).top.color,
          equals(AppPalette.dark.hairline));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey<String>('focus-box')),
          matching: find.byType(TextField),
        ),
      );
      await tester.pumpAndSettle();

      final BoxDecoration focusedDec = readBoxDecoration('focus-box');
      expect(focusedDec.color, equals(AppPalette.dark.surface));
      expect((focusedDec.border! as Border).top.color,
          equals(AppPalette.dark.terraBorder));

      final BoxDecoration errorDec = readBoxDecoration('error-box');
      expect((errorDec.border! as Border).top.color,
          equals(AppPalette.dark.dangerText));
    });

    testWidgets(
        'real dialogs and sheets stay dark and high-contrast when TextField is focused in dark mode',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.dark,
            home: Scaffold(
              body: Builder(
                builder: (BuildContext ctx) => SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      FilledButton(
                        onPressed: () => showNoteEditorDialog(
                          ctx,
                          title: 'Item note',
                          initialNote: '',
                          hintText: 'Allergies',
                          tags: kItemNoteTags,
                        ),
                        child: const Text('NoteDialog'),
                      ),
                      FilledButton(
                        onPressed: () => CouponSheet.show(ctx, orderId: 'o1'),
                        child: const Text('Coupon'),
                      ),
                      FilledButton(
                        onPressed: () => OffersSheet.show(ctx, orderId: 'o1'),
                        child: const Text('Offers'),
                      ),
                      FilledButton(
                        onPressed: () => CustomerSheet.show(ctx),
                        child: const Text('Customer'),
                      ),
                      FilledButton(
                        onPressed: () => DiscountSheet.show(
                          ctx,
                          orderId: 'o1',
                          orderTotal: const Money(10000),
                        ),
                        child: const Text('Discount'),
                      ),
                      FilledButton(
                        onPressed: () => ManualTicketSheet.show(ctx),
                        child: const Text('Ticket'),
                      ),
                      FilledButton(
                        onPressed: () => QrCapture.show(
                          ctx,
                          title: 'Scan',
                          hint: 'Code',
                        ),
                        child: const Text('Qr'),
                      ),
                      FilledButton(
                        onPressed: () => ManualEntrySheet.show(ctx),
                        child: const Text('ManualEntry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      for (final String buttonText in const <String>[
        'NoteDialog',
        'Coupon',
        'Offers',
        'Customer',
        'Discount',
        'Ticket',
        'Qr',
        'ManualEntry',
      ]) {
        await tester.tap(find.text(buttonText));
        await tester.pumpAndSettle();

        final Finder fields = find.byType(TextField);
        expect(fields, findsWidgets,
            reason: '$buttonText should expose at least one TextField');
        final int count = fields.evaluate().length;
        for (int i = 0; i < count; i++) {
          await focusTypeAndVerifyDarkContrast(
            tester,
            '$buttonText#$i',
            fields.at(i),
          );
        }

        Navigator.of(tester.element(fields.first)).pop();
        await tester.pumpAndSettle();
      }
    });
  });
}
