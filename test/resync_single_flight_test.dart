import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/money.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/models/server_models.dart';
import 'package:restro/services/socket_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// F3: the post-connect resync used to be requested twice at once (the sync
/// service's own state listener and the bootstrap). `_requestResync` is now
/// single-flight, with these sharing rules.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late SocketService socket;
  late List<Map<String, dynamic>> emitted;
  late List<Completer<dynamic>> replies;

  Map<String, dynamic> success() => <String, dynamic>{
        'kind': 'success',
        'sync': <String, dynamic>{},
        'operator': <String, dynamic>{'id': 'op1', 'name': 'Asha'},
      };

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    socket = SocketService();
    emitted = <Map<String, dynamic>>[];
    replies = <Completer<dynamic>>[];
    socket.debugSetState(SocketState.connected);
    socket.rawEmitOverride = (event, data, timeout) {
      if (event != 'operator:resync') {
        return Future<dynamic>.value(<String, dynamic>{'kind': 'success'});
      }
      emitted.add(data);
      final c = Completer<dynamic>();
      replies.add(c);
      return c.future;
    };
    container = ProviderContainer(
      overrides: [socketServiceProvider.overrideWithValue(socket)],
    );
  });

  tearDown(() {
    container.dispose();
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 10));

  test('two full requests at once share one emit and one result', () async {
    final sync = container.read(syncServiceProvider);

    final a = sync.requestResync();
    final b = sync.requestResync();
    await settle();
    expect(emitted, hasLength(1));

    replies.single.complete(success());
    expect(await a, isTrue);
    expect(await b, isTrue);
    expect(emitted, hasLength(1), reason: 'the second never hit the wire');
  });

  test('a menu-only request during a full one shares it', () async {
    final sync = container.read(syncServiceProvider);

    final full = sync.requestResync();
    // flags/menu:access:updated both end up here.
    final menuOnly = sync.debugRequestMenuOnlyResync();
    await settle();
    expect(emitted, hasLength(1));
    expect(emitted.single.containsKey('sections'), isFalse,
        reason: 'the one emit is the full one');

    replies.single.complete(success());
    expect(await full, isTrue);
    expect(await menuOnly, isTrue);
    expect(emitted, hasLength(1));
  });

  test('a full request during a menu-only one waits, then runs its own',
      () async {
    final sync = container.read(syncServiceProvider);

    final menuOnly = sync.debugRequestMenuOnlyResync();
    await settle();
    expect(emitted, hasLength(1));
    expect(emitted.single['sections'], ['menu']);

    final full = sync.requestResync();
    await settle();
    expect(emitted, hasLength(1),
        reason: 'a menu-only reply cannot satisfy a full request, but it must '
            'not race it either');

    replies[0].complete(success());
    expect(await menuOnly, isTrue);
    await settle();
    expect(emitted, hasLength(2));
    expect(emitted[1].containsKey('sections'), isFalse);

    replies[1].complete(success());
    expect(await full, isTrue);
  });

  test('several full requests behind a menu-only one still emit only once',
      () async {
    final sync = container.read(syncServiceProvider);
    final menuOnly = sync.debugRequestMenuOnlyResync();
    await settle();
    final f1 = sync.requestResync();
    final f2 = sync.requestResync();
    replies[0].complete(success());
    await menuOnly;
    await settle();
    expect(emitted, hasLength(2));
    replies[1].complete(success());
    expect(await f1, isTrue);
    expect(await f2, isTrue);
    expect(emitted, hasLength(2));
  });

  test('once settled, the next request goes out again', () async {
    final sync = container.read(syncServiceProvider);
    final first = sync.requestResync();
    await settle();
    replies[0].complete(success());
    await first;

    final second = sync.requestResync();
    await settle();
    expect(emitted, hasLength(2));
    replies[1].complete(success());
    expect(await second, isTrue);
  });

  test('a failed resync does not wedge the single-flight slot', () async {
    final sync = container.read(syncServiceProvider);
    final first = sync.requestResync();
    await settle();
    replies[0].complete(<String, dynamic>{
      'kind': 'error',
      'message': 'nope',
    });
    expect(await first, isFalse);
    expect(sync.lastResyncWasTransportFailure, isFalse);

    final second = sync.requestResync();
    await settle();
    expect(emitted, hasLength(2));
    replies[1].complete(success());
    expect(await second, isTrue);
  });

  test(
      'a transport failure is flagged so the bootstrap can retry, not ask '
      'for a PIN', () async {
    final sync = container.read(syncServiceProvider);
    final pending = sync.requestResync();
    await settle();
    replies[0].completeError(TimeoutException('ack timed out'));
    expect(await pending, isFalse);
    expect(sync.lastResyncWasTransportFailure, isTrue);
  });

  test('a success verifies the socket, authenticates, and kicks the outbox',
      () async {
    final sync = container.read(syncServiceProvider);
    final pending = sync.requestResync();
    await settle();
    replies[0].complete(success());
    await pending;

    expect(socket.state, SocketState.verified);
    expect(container.read(isAuthenticatedProvider), isTrue);
    expect(container.read(operatorProvider)?.name, 'Asha');
  });

  test('reauth_required with the prompt unavailable fails without recursing',
      () async {
    final sync = container.read(syncServiceProvider);
    final pending = sync.requestResync();
    await settle();
    replies[0].complete(<String, dynamic>{
      'kind': 'error',
      'code': 'reauth_required',
      'message': 'PIN verification required',
    });
    // No navigator in a unit test => the prompt reports "not entered".
    expect(await pending.timeout(const Duration(seconds: 2)), isFalse);
    expect(emitted, hasLength(1));
  });

  test(
      'single-flight resync resets _resyncInFlightIsFull to false when completed',
      () async {
    final sync = container.read(syncServiceProvider);
    expect(sync.debugResyncInFlightIsFull, isFalse);

    final full = sync.requestResync();
    expect(sync.debugResyncInFlightIsFull, isTrue);

    await settle();
    replies[0].complete(success());
    expect(await full, isTrue);

    // After completion, the state machine must return to a clean idle state
    expect(sync.debugResyncInFlightIsFull, isFalse);
  });

  test(
      'optimistically updates reserved table to mine when order received',
      () async {
    final sync = container.read(syncServiceProvider);
    final initialTables = <RestaurantTable>[
      const RestaurantTable(
        id: 'T1',
        serverId: 'tbl_1',
        seats: 4,
        floor: 'Ground',
        state: TableState.reserved,
      ),
      const RestaurantTable(
        id: 'T2',
        serverId: 'tbl_2',
        seats: 2,
        floor: 'Ground',
        state: TableState.free,
      ),
      const RestaurantTable(
        id: 'T3',
        serverId: 'tbl_3',
        seats: 6,
        floor: 'Ground',
        state: TableState.other,
      ),
    ];
    container.read(tablesProvider.notifier).state = initialTables;

    // Adopt order for reserved table tbl_1
    sync.adoptOrder(const ServerOrder(
      id: 'ord_1',
      tableId: 'tbl_1',
      orderNumber: '101',
      status: 'active',
      total: Money.zero,
      itemCount: 2,
      createdAt: '2026-11-21T00:00:00Z',
      items: [],
    ));
    await Future<void>.delayed(const Duration(milliseconds: 25));

    final tablesAfter1 = container.read(tablesProvider);
    final table1 = tablesAfter1.firstWhere((t) => t.serverId == 'tbl_1');
    expect(table1.state, TableState.mine);
    expect(table1.activeOrderId, 'ord_1');

    // Adopt order for free table tbl_2
    sync.adoptOrder(const ServerOrder(
      id: 'ord_2',
      tableId: 'tbl_2',
      orderNumber: '102',
      status: 'active',
      total: Money.zero,
      itemCount: 1,
      createdAt: '2026-11-21T00:00:00Z',
      items: [],
    ));
    await Future<void>.delayed(const Duration(milliseconds: 25));

    final tablesAfter2 = container.read(tablesProvider);
    final table2 = tablesAfter2.firstWhere((t) => t.serverId == 'tbl_2');
    expect(table2.state, TableState.mine);
    expect(table2.activeOrderId, 'ord_2');

    // Adopt order for other table tbl_3
    sync.adoptOrder(const ServerOrder(
      id: 'ord_3',
      tableId: 'tbl_3',
      orderNumber: '103',
      status: 'active',
      total: Money.zero,
      itemCount: 3,
      createdAt: '2026-11-21T00:00:00Z',
      items: [],
    ));
    await Future<void>.delayed(const Duration(milliseconds: 25));

    final tablesAfter3 = container.read(tablesProvider);
    final table3 = tablesAfter3.firstWhere((t) => t.serverId == 'tbl_3');
    expect(table3.state, TableState.other);
    expect(table3.activeOrderId, 'ord_3');
  });
}
