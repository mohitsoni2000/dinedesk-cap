import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/screens/connecting_screen.dart';
import 'package:restro/screens/force_disconnected_screen.dart';
import 'package:restro/screens/recovery_login_screen.dart';
import 'package:restro/services/biometric_service.dart';
import 'package:restro/services/connection_bootstrap.dart';
import 'package:restro/services/session_service.dart';
import 'package:restro/services/socket_service.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrackingBootstrap extends ConnectionBootstrap {
  _TrackingBootstrap(super.ref);
  int cancelToScanCalls = 0;

  void setOutcomeForTest(BootstrapOutcome outcome) {
    state = outcome;
  }

  @override
  Future<bool> offlineResumeEligible() async => false;

  @override
  Future<void> cancelToScan() async {
    cancelToScanCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('ConnectingScreen', () {
    testWidgets(
        'unreachable failure avoids misleading QR expiry hint and confirms before clearing pairing',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _TrackingBootstrap tracker;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionBootstrapProvider.overrideWith((ref) {
              tracker = _TrackingBootstrap(ref);
              return tracker;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const ConnectingScreen(),
          ),
        ),
      );

      tracker.setOutcomeForTest(
        const BootstrapFailed(
          PairingInfo(host: '10.0.0.5', port: 8080, token: 'tok'),
        ),
      );
      await tester.pump();

      expect(find.text("Can't reach the server"), findsOneWidget);
      expect(find.textContaining('QR codes expire'), findsNothing);

      // Tapping Scan new QR opens confirmation instead of wiping pairing immediately.
      await tester.tap(find.text('Scan new QR'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Clear saved pairing?'), findsOneWidget);
      expect(tracker.cancelToScanCalls, 0);

      // Keeping waiting dismisses the dialog without clearing pairing.
      await tester.tap(find.text('Keep waiting'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Clear saved pairing?'), findsNothing);
      expect(tracker.cancelToScanCalls, 0);

      // Confirming "Pair again" proceeds to clear pairing.
      await tester.tap(find.text('Scan new QR'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Pair again'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tracker.cancelToScanCalls, 1);
    });

    testWidgets('pairing rejected offers Phone / EMP ID re-pairing and QR scan',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socketServiceProvider.overrideWithValue(
              SocketService()..debugAuthRejectionStreak = 2,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const ConnectingScreen(),
          ),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ConnectingScreen)),
      );
      container.read(connectionBootstrapProvider.notifier).debugOnConnectFailure(
            ConnectFailure.authRejected,
            const PairingInfo(host: '10.0.0.5', port: 8080, token: 'tok'),
          );
      await tester.pump();

      expect(find.text('This device needs pairing again'), findsOneWidget);
      expect(find.text('Pair with Phone / EMP ID'), findsOneWidget);
      expect(find.text('Scan new QR'), findsOneWidget);
    });
  });

  group('ForceDisconnectedScreen & recovery routing', () {
    testWidgets('shows Phone / EMP ID recovery option alongside QR scan',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        initialLocation: '/force-disconnected',
        routes: [
          GoRoute(
            path: '/force-disconnected',
            builder: (_, __) => const ForceDisconnectedScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Scan QR to pair'), findsOneWidget);
      expect(find.text('Log in with Phone / EMP ID'), findsOneWidget);
    });

    test('connectWithFreshPairing clears forceDisconnectedProvider', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(forceDisconnectedProvider.notifier).state = true;
      expect(container.read(forceDisconnectedProvider), isTrue);

      container
          .read(connectionBootstrapProvider.notifier)
          .connectWithFreshPairing(
            const PairingInfo(host: '127.0.0.1', port: 1, token: 'fresh-tok'),
          );

      expect(container.read(forceDisconnectedProvider), isFalse);
      await container.read(connectionBootstrapProvider.notifier).signOut();
    });
  });

  group('RecoveryLoginScreen fallback', () {
    testWidgets(
        'highlights fresh Phone / EMP ID re-pair option when saved device_secret is missing',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricServiceProvider.overrideWithValue(_NoBio()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RecoveryLoginScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Having trouble? Re-pair with Desk'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('recovery-identifier-field')),
        'EMP006',
      );
      for (final d in ['1', '2', '3', '4']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();

      expect(find.text('Re-pair with Desk (Phone / EMP ID)'), findsOneWidget);
    });
  });
}

class _NoBio extends BiometricService {
  @override
  Future<bool> canUse() async => false;

  @override
  Future<String?> getPhoneNumber() async => null;
}
