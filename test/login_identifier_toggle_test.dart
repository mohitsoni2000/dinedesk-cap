import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/screens/recovery_login_screen.dart';
import 'package:restro/services/biometric_service.dart';
import 'package:restro/services/discovery_service.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/widgets/discover_pairing_sheet.dart';
import 'package:restro/widgets/login_identifier_toggle.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBiometricService extends BiometricService {
  final String? savedIdentifier;
  _FakeBiometricService({this.savedIdentifier});

  @override
  Future<bool> canUse() async => false;

  @override
  Future<bool> isEnabled() async => false;

  @override
  Future<String?> getPhoneNumber() async => savedIdentifier;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('LoginIdentifierMode.infer', () {
    test('detects phone numbers vs alphanumeric employee IDs', () {
      expect(LoginIdentifierMode.infer(''), LoginIdentifierMode.phone);
      expect(LoginIdentifierMode.infer('9876543210'), LoginIdentifierMode.phone);
      expect(
          LoginIdentifierMode.infer('+91 98765-43210'), LoginIdentifierMode.phone);
      expect(
          LoginIdentifierMode.infer('EMP001'), LoginIdentifierMode.employeeId);
      expect(LoginIdentifierMode.infer('waiter_1'),
          LoginIdentifierMode.employeeId);
    });
  });

  group('DiscoverPairingSheet Phone / EMP toggle', () {
    const desk = DiscoveredDesk(ip: '192.168.1.10', port: 8080);

    testWidgets('toggles keyboardType, labels, errors, and per-mode drafts',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: DiscoverPairingSheet.bodyForTest(initialDesk: desk),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final idFieldFinder =
          find.byKey(const ValueKey<String>('discover-identifier-field'));
      expect(idFieldFinder, findsOneWidget);

      // Default: Phone Number mode.
      var field = tester.widget<TextField>(idFieldFinder);
      expect(field.keyboardType, TextInputType.phone);
      expect(find.text('PHONE NUMBER'), findsOneWidget);
      expect(find.text('e.g. 9876543210'), findsOneWidget);

      await tester.enterText(idFieldFinder, '9876543210');

      // Switch to EMP ID mode.
      await tester.tap(find.byKey(const ValueKey<String>('login-mode-emp')));
      await tester.pumpAndSettle();

      field = tester.widget<TextField>(idFieldFinder);
      expect(field.keyboardType, TextInputType.text);
      expect(field.textCapitalization, TextCapitalization.characters);
      expect(find.text('EMPLOYEE ID'), findsOneWidget);
      expect(find.text('e.g. EMP001'), findsOneWidget);
      expect(field.controller!.text, isEmpty);

      // Empty submit in EMP ID mode shows EMP-specific message.
      await tester.tap(find.text('Pair this device'));
      await tester.pump();
      expect(find.text('Enter your employee ID and PIN'), findsOneWidget);

      // Type EMP ID, switch back to Phone, verify both drafts stay intact.
      await tester.enterText(idFieldFinder, 'EMP007');
      await tester.tap(find.byKey(const ValueKey<String>('login-mode-phone')));
      await tester.pumpAndSettle();

      field = tester.widget<TextField>(idFieldFinder);
      expect(field.keyboardType, TextInputType.phone);
      expect(field.controller!.text, '9876543210');

      await tester.enterText(idFieldFinder, '');
      await tester.tap(find.text('Pair this device'));
      await tester.pump();
      expect(find.text('Enter your phone number and PIN'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('login-mode-emp')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(idFieldFinder).controller!.text, 'EMP007');
    });

    testWidgets('preserves focus cycle when toggling while input is focused',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: DiscoverPairingSheet.bodyForTest(initialDesk: desk),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final idFieldFinder =
          find.byKey(const ValueKey<String>('discover-identifier-field'));
      await tester.tap(idFieldFinder);
      await tester.pump();
      expect(
        tester.widget<TextField>(idFieldFinder).focusNode?.hasFocus,
        isTrue,
      );

      await tester.tap(find.byKey(const ValueKey<String>('login-mode-emp')));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(idFieldFinder);
      expect(field.keyboardType, TextInputType.text);
      expect(field.focusNode?.hasFocus, isTrue);
    });

    testWidgets('auto-selects EMP ID mode when saved identifier has letters',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'crew_last_employee_id': 'EMP042',
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: DiscoverPairingSheet.bodyForTest(initialDesk: desk),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('discover-identifier-field')),
      );
      expect(field.keyboardType, TextInputType.text);
      expect(field.controller!.text, 'EMP042');
      expect(find.text('EMPLOYEE ID'), findsOneWidget);
    });
  });

  group('RecoveryLoginScreen Phone / EMP toggle', () {
    testWidgets('toggles between Phone Number and EMP ID modes', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(
              _FakeBiometricService(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RecoveryLoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final idFieldFinder =
          find.byKey(const ValueKey<String>('recovery-identifier-field'));
      expect(
        tester.widget<TextField>(idFieldFinder).keyboardType,
        TextInputType.phone,
      );

      await tester.ensureVisible(find.text('Log in'));
      await tester.tap(find.text('Log in'));
      await tester.pump();
      expect(find.text('Enter your phone number'), findsOneWidget);

      final empToggle = find.byKey(const ValueKey<String>('login-mode-emp'));
      await tester.ensureVisible(empToggle);
      await tester.tap(empToggle);
      await tester.pumpAndSettle();

      final empField = tester.widget<TextField>(idFieldFinder);
      expect(empField.keyboardType, TextInputType.text);
      expect(empField.textCapitalization, TextCapitalization.characters);

      await tester.ensureVisible(find.text('Log in'));
      await tester.tap(find.text('Log in'));
      await tester.pump();
      expect(find.text('Enter your employee ID'), findsOneWidget);
    });

    testWidgets('auto-selects EMP ID mode when saved credential is an EMP ID',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(
              _FakeBiometricService(savedIdentifier: 'EMP019'),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RecoveryLoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('recovery-identifier-field')),
      );
      expect(field.keyboardType, TextInputType.text);
      expect(field.controller!.text, 'EMP019');
    });
  });
}
