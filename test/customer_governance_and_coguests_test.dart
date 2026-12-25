import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/money.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/models/customer_field_rules.dart';
import 'package:restro/models/feature_flags.dart';
import 'package:restro/services/socket_service.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/utils/request_id.dart';
import 'package:restro/widgets/customer_sheet.dart';
import 'package:restro/widgets/liquid_chrome.dart';

Finder _fieldWithHint(String hint) => find
    .byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => resetRequestIds());

  group('CustomerFieldRules helpers', () {
    test('formatCustomerTagsForInput normalizes JSON, List, and CSV tags', () {
      expect(formatCustomerTagsForInput('["VIP","Jain"]'), 'VIP, Jain');
      expect(formatCustomerTagsForInput(['Regular', ' , ', 'Corner']), 'Regular, Corner');
      expect(formatCustomerTagsForInput('  , ,  '), '');
      expect(formatCustomerTagsForInput('Family,  VIP ,'), 'Family, VIP');
    });

    test('normalizeCustomerIdType maps known variants and preserves unknown', () {
      expect(normalizeCustomerIdType('Aadhaar'), 'aadhaar');
      expect(normalizeCustomerIdType('PAN'), 'pan');
      expect(normalizeCustomerIdType('Driving License'), 'driving_licence');
      expect(normalizeCustomerIdType('dl'), 'driving_licence');
      expect(normalizeCustomerIdType('ration_card'), 'ration_card');
      expect(normalizeCustomerIdType('   '), isNull);
    });

    test('validateMandatory rejects comma-only tags and respects ignoreEmptyIdNumber', () {
      const rules = CustomerFieldRules(
        mandatory: {'tags': true, 'id_number': true},
      );
      expect(
        rules.validateMandatory({'tags': ' , , ', 'id_number': '123456789012'}),
        'Required: Tags',
      );
      expect(
        rules.validateMandatory({'tags': 'VIP', 'id_number': ''}),
        'Required: ID Number',
      );
      expect(
        rules.validateMandatory(
          {'tags': 'VIP', 'id_number': ''},
          ignoreEmptyIdNumber: true,
        ),
        isNull,
      );
    });

    test('validateSmartFormats uses todayIsoOverride and validates GSTIN/IDs', () {
      expect(
        CustomerFieldRules.validateSmartFormats(
          {'dob': '2026-12-26'},
          todayIsoOverride: '2026-12-25',
        ),
        'Date of Birth cannot be in the future',
      );
      expect(
        CustomerFieldRules.validateSmartFormats(
          {'dob': '2026-12-25'},
          todayIsoOverride: '2026-12-25',
        ),
        isNull,
      );
      expect(
        CustomerFieldRules.validateSmartFormats({'gstin': 'BADGST'}),
        'Enter a valid 15-character GSTIN',
      );
      expect(
        CustomerFieldRules.validateSmartFormats({'id_type': 'pan', 'id_number': '1234'}),
        'PAN must match format ABCDE1234F',
      );
    });

    test('extractGuestPreferenceTags accepts both Map and JSON String', () {
      expect(
        extractGuestPreferenceTags('{"allergies":"Peanuts","food":"Jain"}'),
        ['Allergy: Peanuts', 'Jain'],
      );
      expect(
        extractGuestPreferenceTags({'room': 'Quiet', 'notes': 'Window seat'}),
        ['Pref: Quiet', 'Window seat'],
      );
    });
  });

  group('CustomerSheet edit & governance regressions', () {
    testWidgets('unknown id_type does not crash dropdown and tags prefill cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      Map<String, dynamic>? sentPayload;
      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:update') {
          sentPayload = Map<String, dynamic>.from(data);
          return {'kind': 'success', 'customer': {'id': 'c1', 'name': 'Asha'}};
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [
          socketServiceProvider.overrideWithValue(socket),
          flagsProvider.overrideWith((_) => const FeatureFlags(
                customers: true,
                operatorFullCustomerDetails: true,
              )),
          customerFieldRulesProvider.overrideWith((_) => const CustomerFieldRules(
                mandatory: {'id_number': true},
              )),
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
                  onPressed: () => CustomerSheet.showEdit(context, {
                    'id': 'c1',
                    'name': 'Asha',
                    'phone': '9876543210',
                    'email': 'asha@example.com',
                    'tags': '["VIP","Jain"]',
                    'id_type': 'ration_card',
                    'id_number': null,
                    'preferences': '{"allergies":"Nuts"}',
                  }),
                  child: const Text('Edit'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      // Custom id_type preserved without DropdownButton assertion failure.
      expect(find.text('ration_card'), findsOneWidget);
      // JSON tags normalized to comma-separated input.
      final tagsField = tester.widget<TextField>(_fieldWithHint('Tags (comma separated)'));
      expect(tagsField.controller?.text, 'VIP, Jain');

      // Clear email & tags; leave stripped id_number untouched.
      await tester.enterText(_fieldWithHint('Email'), '');
      await tester.enterText(_fieldWithHint('Tags (comma separated)'), '');
      await tester.tap(find.widgetWithText(LiquidPrimaryButton, 'Save Changes'));
      await tester.pumpAndSettle();

      expect(sentPayload, isNotNull);
      expect(sentPayload!['email'], '');
      expect(sentPayload!.containsKey('tags'), isTrue);
      expect(sentPayload!['tags'], isNull);
      // Never wipe stripped id_number on Desk.
      expect(sentPayload!.containsKey('id_number'), isFalse);
    });

    testWidgets('coGuestMode quick-add fallback expands GST section when required',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      socket.rawEmitOverride = (event, data, timeout) async {
        if (event == 'customer:search') {
          return {'kind': 'success', 'customers': <Map<String, dynamic>>[]};
        }
        if (event == 'customer:create') {
          return {'kind': 'error', 'message': 'Required: GSTIN'};
        }
        return {'kind': 'success'};
      };

      final container = ProviderContainer(
        overrides: [socketServiceProvider.overrideWithValue(socket)],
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
                  onPressed: () => CustomerSheet.show(context, coGuestMode: true),
                  child: const Text('Add CoGuest'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Add CoGuest'));
      await tester.pumpAndSettle();

      await tester.enterText(_fieldWithHint('Quick 10-digit mobile add...'), '9988776655');
      await tester.tap(find.widgetWithText(LiquidPrimaryButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.text('New Table Guest'), findsOneWidget);
      expect(_fieldWithHint('GSTIN'), findsOneWidget);
      expect(find.text('Required: GSTIN'), findsOneWidget);
    });
  });

  group('SyncService rules reset and 0-item co-guest sync', () {
    test('applyOrderAck updates history for 0-item order with co-guest and signOut resets rules',
        () {
      final socket = SocketService()..debugSetState(SocketState.verified);
      addTearDown(socket.dispose);

      final container = ProviderContainer(
        overrides: [socketServiceProvider.overrideWithValue(socket)],
      );
      addTearDown(container.dispose);

      final sync = container.read(syncServiceProvider);
      container.read(customerFieldRulesProvider.notifier).state =
          const CustomerFieldRules(mandatory: {'email': true});

      sync.applyOrderAck({
        'order': {
          'id': 'ord_empty',
          'table_id': 't1',
          'order_number': 'ORD-1',
          'status': 'placed',
          'total': 0,
          'item_count': 0,
          'created_at': '2026-12-25 10:00:00',
          'customer_id': 'c_primary',
          'customer_name': 'Mohit',
          'customer_preferences': '{"allergies":"Peanuts"}',
          'items': <Map<String, dynamic>>[],
          'co_guests': [
            {
              'id': 'cg1',
              'order_id': 'ord_empty',
              'customer_id': 'c2',
              'name': 'Riya',
              'phone': '9876543210',
            }
          ],
        },
      }, includeHistory: true);

      final history = container.read(historyProvider);
      expect(history, hasLength(1));
      expect(history.first.coGuests, hasLength(1));
      expect(history.first.customerPreferences, '{"allergies":"Peanuts"}');
      expect(history.first.total, Money.zero);

      sync.onSignedOut();
      expect(container.read(customerFieldRulesProvider).mandatory, isEmpty);
    });
  });
}
