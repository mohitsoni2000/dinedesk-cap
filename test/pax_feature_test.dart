import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/money.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/models/feature_flags.dart';
import 'package:restro/models/server_models.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/utils/pax_helper.dart';
import 'package:restro/widgets/customer_count_sheet.dart';

void main() {
  group('PAX flags and models', () {
    test(
        'FeatureFlags.fromMap defaults tablePax flags to false and parses wire forms',
        () {
      const defaults = FeatureFlags();
      expect(defaults.tablePax, isFalse);
      expect(defaults.tablePaxRequired, isFalse);
      expect(defaults.tablePaxEdit, isFalse);

      final empty = FeatureFlags.fromMap(const <String, dynamic>{});
      expect(empty.tablePax, isFalse);
      expect(empty.tablePaxRequired, isFalse);
      expect(empty.tablePaxEdit, isFalse);

      final parsed = FeatureFlags.fromMap(<String, dynamic>{
        'flag_table_pax': 1,
        'flag_table_pax_required': true,
        'flag_table_pax_edit': '1',
      });
      expect(parsed.tablePax, isTrue);
      expect(parsed.tablePaxRequired, isTrue);
      expect(parsed.tablePaxEdit, isTrue);
    });

    test(
        'ServerTable & ServerOrder parse optional persons_count and HistoryOrder copies it',
        () {
      final table = ServerTable.fromMap(<String, dynamic>{
        'id': 't1',
        'name': 'T1',
        'capacity': 4,
        'status': 'occupied',
        'floor_id': 'f1',
        'active_order_id': 'o1',
        'persons_count': 6,
      });
      expect(table.personsCount, 6);

      final order = ServerOrder.fromMap(<String, dynamic>{
        'id': 'o1',
        'table_id': 't1',
        'order_number': 'ORD-1',
        'status': 'billed',
        'total': 500,
        'created_at': '2026-12-01 10:00:00',
        'order_type': 'dine_in',
        'persons_count': 6,
        'items': const <dynamic>[],
      });
      expect(order.personsCount, 6);
      expect(order.orderType, 'dine_in');

      const history = HistoryOrder(
        id: 'ORD-1',
        orderId: 'o1',
        tableId: 'T1',
        time: '10:00 AM',
        date: '2026-12-01',
        itemCount: 2,
        total: Money.rupees(500),
        status: OrderStatus.sent,
        lines: <HistoryOrderLine>[],
        orderType: 'dine_in',
        personsCount: 4,
      );
      final updated = history.copyWith(personsCount: 7);
      expect(updated.personsCount, 7);
      expect(updated.orderType, 'dine_in');
    });

    test('effectiveTablePax resolves priority order -> table -> draft -> 1',
        () {
      expect(
        effectiveTablePax(
          tablePaxEnabled: false,
          draftPaxByTable: const {'t1': 5},
          tableId: 't1',
          orderPersonsCount: 8,
          tableCoverCount: 6,
        ),
        1,
      );
      expect(
        effectiveTablePax(
          tablePaxEnabled: true,
          draftPaxByTable: const {'t1': 5},
          tableId: 't1',
          orderPersonsCount: 8,
          tableCoverCount: 6,
        ),
        8,
      );
      expect(
        effectiveTablePax(
          tablePaxEnabled: true,
          draftPaxByTable: const {'t1': 5},
          tableId: 't1',
          orderPersonsCount: null,
          tableCoverCount: 6,
        ),
        6,
      );
      expect(
        effectiveTablePax(
          tablePaxEnabled: true,
          draftPaxByTable: const {'t1': 5},
          tableId: 't1',
          orderPersonsCount: null,
          tableCoverCount: null,
        ),
        5,
      );
      expect(clampPaxCount(0), 1);
      expect(clampPaxCount(250), 100);
    });
  });

  testWidgets(
      'CustomerCountSheet supports custom labels, chip select, and >20 guests',
      (tester) async {
    int? picked;
    const table = RestaurantTable(
      id: 'T4',
      serverId: 'srv-4',
      seats: 4,
      floor: 'Main',
      state: TableState.free,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                picked = await CustomerCountSheet.show(
                  context,
                  table,
                  initialCount: 20,
                  title: 'Edit guest count',
                  confirmLabel: 'Update PAX',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Edit guest count'), findsOneWidget);
    expect(find.text('Update PAX'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('21'), findsOneWidget);

    await tester.tap(find.text('Update PAX'));
    await tester.pumpAndSettle();
    expect(picked, 21);
  });
}
