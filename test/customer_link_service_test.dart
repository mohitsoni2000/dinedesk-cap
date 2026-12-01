import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/services/socket_service.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/utils/request_id.dart';
import 'package:restro/widgets/customer_sheet.dart';
import 'package:restro/widgets/liquid_chrome.dart';

Finder fieldWithHint(String hint) => find
    .byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetRequestIds();
  });

  group('CustomerLinkService', () {
    testWidgets('pickAndLinkCustomer without orderId returns picked customer',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:search') {
          return {
            'kind': 'success',
            'customers': [
              {
                'id': 'cus_1',
                'name': 'Rahul Sharma',
                'phone': '9876543210',
              }
            ],
          };
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      final service = container.read(customerLinkServiceProvider);
      Map<String, dynamic>? picked;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    picked = await service.pickAndLinkCustomer(context);
                  },
                  child: const Text('Pick Customer'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick Customer'));
      await tester.pumpAndSettle();

      // Type in search field
      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'Rahul');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      // Select customer
      expect(find.text('Rahul Sharma'), findsOneWidget);
      await tester.tap(find.text('Rahul Sharma'));
      await tester.pumpAndSettle();

      expect(picked, isNotNull);
      expect(picked!['id'], 'cus_1');
      expect(picked!['name'], 'Rahul Sharma');
    });

    testWidgets('pickAndLinkCustomer with orderId emits customer:link_order',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      final emits = <(String, Map<String, dynamic>)>[];
      socket.rawEmitOverride = (event, data, timeout) async {
        emits.add((event, Map<String, dynamic>.from(data)));
        if (event == 'customer:search') {
          return {
            'kind': 'success',
            'customers': [
              {
                'id': 'cus_2',
                'name': 'Priya Patel',
                'phone': '9123456780',
              }
            ],
          };
        }
        if (event == 'customer:link_order') {
          return {
            'kind': 'success',
            'order': {
              'id': 'ord_10',
              'customer_id': 'cus_2',
              'customer_name': 'Priya Patel',
            },
          };
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      final service = container.read(customerLinkServiceProvider);
      Map<String, dynamic>? picked;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    picked = await service.pickAndLinkCustomer(context,
                        orderId: 'ord_10');
                  },
                  child: const Text('Link to Order'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Link to Order'));
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'Priya');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Priya Patel'));
      await tester.pumpAndSettle();

      expect(picked, isNotNull);
      expect(picked!['id'], 'cus_2');
      expect(emits.any((e) => e.$1 == 'customer:link_order'), isTrue);
      final linkEmit = emits.firstWhere((e) => e.$1 == 'customer:link_order');
      expect(linkEmit.$2['order_id'], 'ord_10');
      expect(linkEmit.$2['customer_id'], 'cus_2');
    });
  });

  group('CustomerSheet Implicit State Machine & Concurrency', () {
    testWidgets(
        'Late search ACK when user transitioned to create mode does not thrash state',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      final searchCompleter = Completer<Map<String, dynamic>>();

      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:search') {
          return searchCompleter.future;
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => CustomerSheet.show(context),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Trigger search
      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'Anita');
      await tester.pump(const Duration(milliseconds: 350));
      // Search is now in flight

      // User immediately transitions to create mode
      final createBtn = find.text('Create New Customer');
      expect(createBtn, findsOneWidget);
      await tester.tap(createBtn);
      await tester.pumpAndSettle();

      expect(find.text('New Customer'), findsOneWidget);

      // Now complete the late search ACK with error or results
      searchCompleter.complete({
        'kind': 'error',
        'message': 'Search timed out',
      });
      await tester.pumpAndSettle();

      // Should still be on the create screen, no crash or error toast thrashing
      expect(find.text('New Customer'), findsOneWidget);
    });

    testWidgets(
        'Double submission on create is blocked by _creating check',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      var createCount = 0;
      final createCompleter = Completer<Map<String, dynamic>>();

      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:create') {
          createCount++;
          return createCompleter.future;
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => CustomerSheet.show(context),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Switch to create mode
      await tester.tap(find.text('Create New Customer'));
      await tester.pumpAndSettle();

      // Fill in valid details
      await tester.enterText(fieldWithHint('Name *'), 'John Doe');
      await tester.enterText(fieldWithHint('Phone'), '9876543210');
      await tester.pumpAndSettle();

      final saveButton = find.widgetWithText(LiquidPrimaryButton, 'Save');
      expect(saveButton, findsOneWidget);

      // Rapidly tap Save twice
      await tester.tap(saveButton);
      await tester.tap(saveButton);
      await tester.pump();

      // Exactly one emit should be made
      expect(createCount, 1);

      // Finish create
      createCompleter.complete({
        'kind': 'success',
        'customer': {
          'id': 'cus_new_1',
          'name': 'John Doe',
          'phone': '9876543210',
        },
      });
      await tester.pumpAndSettle();

      // Sheet should be popped
      expect(find.text('New Customer'), findsNothing);
    });

    testWidgets(
        'Validation failure resets _creating and displays error',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => CustomerSheet.show(context),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create New Customer'));
      await tester.pumpAndSettle();

      final saveButton = find.widgetWithText(LiquidPrimaryButton, 'Save');

      // 1. Submit with empty name
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Name is required'), findsOneWidget);

      // 2. Submit with name but short phone (<10 digits)
      await tester.enterText(fieldWithHint('Name *'), 'Jane');
      await tester.enterText(fieldWithHint('Phone'), '12345');
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('A valid 10-digit mobile number is required'),
          findsOneWidget);
    });

    testWidgets(
        'Server error resets _creating to false and shows error message',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:create') {
          return {
            'kind': 'error',
            'message': 'Duplicate phone number',
          };
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => CustomerSheet.show(context),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create New Customer'));
      await tester.pumpAndSettle();

      await tester.enterText(fieldWithHint('Name *'), 'Sam');
      await tester.enterText(fieldWithHint('Phone'), '9876543210');

      final saveButton = find.widgetWithText(LiquidPrimaryButton, 'Save');
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // Error message displayed
      expect(find.text('Duplicate phone number'), findsOneWidget);

      // Button is still clickable (not disabled by stuck _creating)
      final btn = tester.widget<LiquidPrimaryButton>(saveButton);
      expect(btn.onPressed, isNotNull);
    });

    testWidgets(
        'Edit customer double submission is blocked and validation resets _creating',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      var updateCount = 0;
      final updateCompleter = Completer<Map<String, dynamic>>();

      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:update') {
          updateCount++;
          return updateCompleter.future;
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);

      final customer = {
        'id': 'cus_edit_1',
        'name': 'Original Name',
        'phone': '9876543210',
      };

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => CustomerSheet.showEdit(context, customer),
                  child: const Text('Launch Edit'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Customer'), findsOneWidget);

      final saveButton =
          find.widgetWithText(LiquidPrimaryButton, 'Save Changes');

      // 1. Validation error on empty name
      await tester.enterText(fieldWithHint('Name *'), '');
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Name is required'), findsOneWidget);

      // 2. Valid name, tap twice quickly
      await tester.enterText(fieldWithHint('Name *'), 'Updated Name');
      await tester.tap(saveButton);
      await tester.tap(saveButton);
      await tester.pump();

      expect(updateCount, 1);

      updateCompleter.complete({
        'kind': 'success',
        'customer': {
          'id': 'cus_edit_1',
          'name': 'Updated Name',
          'phone': '9876543210',
        },
      });
      await tester.pumpAndSettle();

      expect(find.text('Edit Customer'), findsNothing);
    });
  });
}
