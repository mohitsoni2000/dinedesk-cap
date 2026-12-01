import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/services/biometric_service.dart';
import 'package:restro/widgets/pin_pad.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('PinPad biometric support', () {
    testWidgets('renders forgot key when onBiometric is null', (tester) async {
      var forgotPressed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinPad(
              onKeyPress: (_) {},
              onForgot: () => forgotPressed = true,
              onDelete: () {},
            ),
          ),
        ),
      );

      expect(find.text('Forgot?'), findsOneWidget);
      expect(find.byIcon(Icons.fingerprint_rounded), findsNothing);

      await tester.tap(find.text('Forgot?'));
      expect(forgotPressed, isTrue);
    });

    testWidgets('renders fingerprint key when onBiometric is provided',
        (tester) async {
      var biometricPressed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PinPad(
              onKeyPress: (_) {},
              onForgot: () {},
              onDelete: () {},
              onBiometric: () => biometricPressed = true,
            ),
          ),
        ),
      );

      expect(find.text('Forgot?'), findsNothing);
      expect(find.byIcon(Icons.fingerprint_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.fingerprint_rounded));
      expect(biometricPressed, isTrue);
    });
  });

  group('BiometricService contract', () {
    test('provider returns BiometricService instance', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final bio = container.read(biometricServiceProvider);
      expect(bio, isA<BiometricService>());
    });

    test('FakeBiometric handles unlock and reason', () async {
      final fake = _FakeBiometric(
        available: true,
        enabled: true,
        pinToReturn: '4321',
      );
      expect(await fake.canUse(), isTrue);
      expect(await fake.isEnabled(), isTrue);
      final pin = await fake.unlock(reason: 'Verify to Send KOT');
      expect(pin, '4321');
      expect(fake.lastReason, 'Verify to Send KOT');
      expect(fake.unlockCount, 1);
    });
  });
}

class _FakeBiometric extends BiometricService {
  final bool available;
  final bool enabled;
  final String? pinToReturn;
  String? lastReason;
  int unlockCount = 0;

  _FakeBiometric({
    this.available = true,
    this.enabled = true,
    this.pinToReturn = '1234',
  });

  @override
  Future<bool> canUse() async => available;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<String?> unlock({String reason = 'Unlock your shift'}) async {
    unlockCount++;
    lastReason = reason;
    return pinToReturn;
  }
}
