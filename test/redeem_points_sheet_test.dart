import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/services/socket_service.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/utils/request_id.dart';
import 'package:restro/widgets/redeem_points_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => resetRequestIds());

  testWidgets('RedeemPointsSheet loads balance/slabs and redeems slab without OTP',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final socket = SocketService()..debugSetState(SocketState.verified);
    addTearDown(socket.dispose);

    Map<String, dynamic>? redeemPayload;
    socket.rawEmitOverride = (event, data, timeout) async {
      if (event == 'points:balance') {
        return {
          'kind': 'success',
          'enabled': true,
          'billing': 120,
          'social': 0,
          'total': 120,
          'redeem_rate_per_point': 1,
          'minimum_points_to_redeem': 10,
          'maximum_percent_of_bill': 50,
          'redeem_slabs': [
            {
              'id': 'r1',
              'pointsRequired': 100,
              'discountValue': 150,
              'label': 'Gold',
              'active': true,
            },
            {
              'id': 'r2',
              'pointsRequired': 500,
              'discountValue': 900,
              'active': true,
            },
          ],
        };
      }
      if (event == 'points:redeem') {
        redeemPayload = Map<String, dynamic>.from(data);
        return {
          'kind': 'success',
          'order': {
            'id': 'ord_1',
            'table_id': 't1',
            'order_number': 'ORD-1',
            'status': 'placed',
            'total': 1000,
            'item_count': 1,
            'created_at': '2026-12-26 10:00:00',
            'items': <Map<String, dynamic>>[],
          },
        };
      }
      return {'kind': 'success'};
    };

    final container = ProviderContainer(
      overrides: [socketServiceProvider.overrideWithValue(socket)],
    );
    addTearDown(container.dispose);

    bool? result;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await RedeemPointsSheet.show(
                    context,
                    orderId: 'ord_1',
                    customerId: 'cus_1',
                    customerName: 'Asha',
                  );
                },
                child: const Text('Open Redeem'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Redeem'));
    await tester.pumpAndSettle();

    expect(find.text('Available: 120 pts'), findsOneWidget);
    expect(find.textContaining('Gold · 100 pts'), findsOneWidget);

    // 500-pt slab is disabled because balance is 120.
    final highBtn = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '500 pts → ₹900 off'),
    );
    expect(highBtn.onPressed, isNull);

    await tester.tap(find.textContaining('Gold · 100 pts'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(redeemPayload?['order_id'], 'ord_1');
    expect(redeemPayload?['customer_id'], 'cus_1');
    expect(redeemPayload?['points'], 100);
    expect(redeemPayload?['redeem_slab_id'], 'r1');
  });
}
