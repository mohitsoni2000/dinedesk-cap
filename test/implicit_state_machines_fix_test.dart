// ignore_for_file: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:restro/controllers/qr_scan_controller.dart';
import 'package:restro/data/money.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/motion/feedback_kind.dart';
import 'package:restro/motion/feedback_service.dart';
import 'package:restro/screens/order_builder_screen.dart';
import 'package:restro/services/socket_service.dart';

class _CapturingFeedbackService implements FeedbackService {
  final List<FeedbackKind> fired = [];
  @override
  void fire(FeedbackKind kind) {
    fired.add(kind);
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Implicit State Machine Fixes', () {
    test('QrScanNotifier locks processing on invalid QR and prevents rapid-fire error haptic storms', () {
      fakeAsync((async) {
        final feedback = _CapturingFeedbackService();
        final container = ProviderContainer(
          overrides: [
            feedbackServiceProvider.overrideWithValue(feedback),
          ],
        );
        addTearDown(container.dispose);
        container.listen(qrScanProvider, (_, __) {});

        final notifier = container.read(qrScanProvider.notifier);
        var successNavCount = 0;

        const invalidCapture = BarcodeCapture(
          barcodes: [Barcode(rawValue: 'https://example.com/not-a-restro-qr')],
        );

        // Frame 1: invalid barcode arrives
        notifier.processBarcode(
          invalidCapture,
          onSuccessNavigate: () => successNavCount++,
        );
        async.flushMicrotasks();

        expect(container.read(qrScanProvider).processing, isTrue);
        expect(container.read(qrScanProvider).error, ScanError.invalid);
        expect(container.read(qrScanProvider).shakeTrigger, 1);
        expect(feedback.fired, [const FeedbackError()]);

        // Frame 2, 3, 4: camera feeds more frames within the 2600ms cooldown window
        for (var i = 0; i < 10; i++) {
          async.elapse(const Duration(milliseconds: 33)); // 30 FPS
          notifier.processBarcode(
            invalidCapture,
            onSuccessNavigate: () => successNavCount++,
          );
          async.flushMicrotasks();
        }

        // Must still be shakeTrigger == 1 and only 1 error haptic fired!
        expect(container.read(qrScanProvider).shakeTrigger, 1);
        expect(feedback.fired.length, 1);
        expect(container.read(qrScanProvider).processing, isTrue);

        // Advance past 2600ms cooldown
        async.elapse(const Duration(milliseconds: 2600));
        async.flushMicrotasks();

        // Now error cleared and processing is false
        expect(container.read(qrScanProvider).error, isNull);
        expect(container.read(qrScanProvider).processing, isFalse);
        expect(successNavCount, 0);
      });
    });

    test('QrScanNotifier locks processing on off-network QR and prevents repeated errors', () {
      fakeAsync((async) {
        final feedback = _CapturingFeedbackService();
        final container = ProviderContainer(
          overrides: [
            feedbackServiceProvider.overrideWithValue(feedback),
          ],
        );
        addTearDown(container.dispose);
        container.listen(qrScanProvider, (_, __) {});

        final notifier = container.read(qrScanProvider.notifier);

        // Off-network QR: public IP address
        const offNetworkCapture = BarcodeCapture(
          barcodes: [
            Barcode(rawValue: 'restroapp://pair?host=8.8.8.8&port=8080&token=xyz'),
          ],
        );

        notifier.processBarcode(
          offNetworkCapture,
          onSuccessNavigate: () {},
        );
        async.flushMicrotasks();

        expect(container.read(qrScanProvider).processing, isTrue);
        expect(container.read(qrScanProvider).error, ScanError.offNetwork);
        expect(container.read(qrScanProvider).shakeTrigger, 1);
        expect(feedback.fired, [const FeedbackError()]);

        // Further frames are ignored
        notifier.processBarcode(
          offNetworkCapture,
          onSuccessNavigate: () {},
        );
        async.flushMicrotasks();

        expect(container.read(qrScanProvider).shakeTrigger, 1);
        expect(feedback.fired.length, 1);

        async.elapse(const Duration(milliseconds: 2600));
        async.flushMicrotasks();

        expect(container.read(qrScanProvider).error, isNull);
        expect(container.read(qrScanProvider).processing, isFalse);
      });
    });

    testWidgets('OrderBuilderScreen Save & Exit draft emits order:update when table has active order', (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      final sent = <(String, Map<String, dynamic>)>[];
      socket.rawEmitOverride = (event, data, timeout) async {
        sent.add((event, Map<String, dynamic>.from(data)));
        return <String, dynamic>{'kind': 'success', 'order': <String, dynamic>{'id': 'ord_active_123'}};
      };

      const tableId = 't_1';
      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
          tablesProvider.overrideWith((ref) => [
            const RestaurantTable(
              id: 'T1',
              serverId: tableId,
              seats: 4,
              floor: 'Main',
              state: TableState.mine,
              activeOrderId: 'ord_active_123',
            ),
          ]),
        ],
      );
      addTearDown(container.dispose);

      const item = MenuItem(
        id: 'item_1',
        name: 'Butter Chicken',
        section: 'Mains',
        kitchenSection: 'curry',
        price: Money.rupees(350),
        isVeg: false,
      );
      container.read(cartProvider.notifier).addSimple(item);

      final router = GoRouter(
        initialLocation: '/order/$tableId',
        routes: [
          GoRoute(
            path: '/order/:tableId',
            builder: (_, s) => OrderBuilderScreen(tableId: s.pathParameters['tableId']!),
          ),
          GoRoute(
            path: '/tables',
            builder: (_, __) => const Scaffold(body: Text('TABLES')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Find the "Save & exit" bookmark icon button
      final saveBtn = find.byTooltip('Save & exit');
      expect(saveBtn, findsOneWidget);

      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verify that order:update was emitted with order_id and items_add
      expect(sent.any((msg) => msg.$1 == 'order:update'), isTrue);
      final updateMsg = sent.firstWhere((msg) => msg.$1 == 'order:update');
      expect(updateMsg.$2['order_id'], 'ord_active_123');
      expect(updateMsg.$2['items_add'], isNotEmpty);
      expect(sent.any((msg) => msg.$1 == 'order:create'), isFalse);
    });
  });
}
