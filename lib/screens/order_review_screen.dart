import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/home_route.dart';
import '../data/money.dart';
import '../data/providers.dart';
import '../data/currency.dart';
import '../models/token.dart';
import '../motion/motion.dart';
import '../services/kot_queue_service.dart';
import '../services/offline_kot_coordinator.dart';
import '../services/offline_order_queue_service.dart';
import '../services/offline_guard.dart';
import '../services/pin_guard.dart';
import '../services/socket_service.dart';
import '../services/platform_surfaces.dart';
import '../theme/tokens.dart';
import '../services/app_messenger.dart';
import '../utils/print_bill_result.dart';
import '../utils/ack_message.dart';
import '../utils/pax_helper.dart';
import '../utils/request_id.dart';
import '../widgets/app_card.dart';
import '../widgets/cart_row.dart';
import '../widgets/customer_count_sheet.dart';
import '../widgets/item_detail_sheet.dart';
import '../widgets/note_tag_chips.dart';
import '../widgets/quick_action_tile.dart';
import '../widgets/dynamic_toast.dart';
import '../widgets/liquid_chrome.dart';
import '../widgets/order_submitting_overlay.dart';

class OrderReviewScreen extends ConsumerStatefulWidget {
  final String tableId;

  final bool isRoom;

  final bool autoSend;
  const OrderReviewScreen(
      {super.key,
      required this.tableId,
      this.isRoom = false,
      this.autoSend = false});
  @override
  ConsumerState<OrderReviewScreen> createState() => _OrderReviewScreenState();
}

/// The `order:preview-totals` items for [cart]. Amounts go out as rupees
/// (`toWire()`): a raw [Money] made jsonEncode throw, the ack helper reported
/// that as a lost connection, and the server total never showed.
@visibleForTesting
List<Map<String, dynamic>> previewTotalsItems(List<CartLine> cart) => cart
    .map((l) => <String, dynamic>{
          'item_id': l.item.id,
          'item_type': l.item.kitchenSection,
          'total_price': l.lineTotal.toWire(),
        })
    .toList();

/// Returns the floor slot ID tracked by [OfflineOrderQueueService] for the
/// pending-table badge. Table orders toggled to Takeaway carry no table slot
/// in their payload, so passing [widget.tableId] would falsely mark that table
/// as having a queued dine-in order while offline.
@visibleForTesting
String? offlineQueueSlotId({
  required bool isRoom,
  required bool isTakeaway,
  required String? slotId,
}) =>
    (!isRoom && isTakeaway) ? null : slotId;

enum _OrderType { dineIn, takeaway }

enum _OrderFlowStep { orderCreate, kotSend, billGenerate, payment }

final class _OrderFlowStepResult {
  final _OrderFlowStep? failedStep;

  final String? errorMessage;

  /// True when the order/KOT was safely queued on this phone rather than
  /// actually reaching the desk yet (offline). Not a failure — the waiter
  /// should still be sent on to the success screen — but the message shown
  /// needs to say "queued", not imply it already reached the kitchen.
  final bool isQueued;

  /// The queued KOT was already put on the kitchen's printer directly (desk
  /// unreachable), so the message is good news rather than a warning.
  final bool printedDirect;

  const _OrderFlowStepResult(
      {this.failedStep,
      this.errorMessage,
      this.isQueued = false,
      this.printedDirect = false});
  bool get isSuccess => failedStep == null || isQueued;
}

class _OrderReviewScreenState extends ConsumerState<OrderReviewScreen> {
  String get _builderRoute => widget.isRoom
      ? '/order/room/${widget.tableId}'
      : '/order/${widget.tableId}';
  String get _successRoute => widget.isRoom
      ? '/order/room/${widget.tableId}/success'
      : '/order/${widget.tableId}/success';
  final TextEditingController _notes = TextEditingController();
  Map<String, dynamic>? _customer;
  _OrderType _orderType = _OrderType.dineIn;
  StateController<String>? _notesNotifier;

  @override
  void initState() {
    super.initState();
    _notes.text = ref.read(orderNotesProvider);
    _notesNotifier = ref.read(orderNotesProvider.notifier);
    if (widget.autoSend) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runAutoSend());
    } else {
      _scheduleTotalsPreview(ref.read(cartProvider));
    }
  }

  bool _autoSendKicked = false;

  bool _autoSendFailed = false;

  Future<void> _runAutoSend() async {
    if (_autoSendKicked || !mounted) return;
    _autoSendKicked = true;
    if (ref.read(cartProvider).isEmpty) {
      if (mounted) setState(() => _autoSendFailed = true);
      return;
    }
    await _submit();

    if (mounted) setState(() => _autoSendFailed = true);
  }

  bool _submitted = false;

  String? _kotSentOrderId;

  String? _pendingOrderRequestId;

  String? _pendingKotRequestId;

  bool _running = false;

  /// What the emergency direct print did for the KOT being sent right now, if
  /// it was tried (the desk was unreachable and the KOT got queued).
  OfflineKotAttempt? _offlinePrint;

  /// Runs when the KOT is about to be parked in the outbox: puts it on the
  /// kitchen's LAN printer straight away and hands the outbox the
  /// `printed_offline` marker to persist WITH the entry, so the desk, on
  /// replay, knows not to print it again.
  BeforeQueueHook _directPrintHook(List<CartLine> cart) {
    final coordinator = ref.read(offlineKotCoordinatorProvider);
    final notes = _notesToSend;
    final slotId = widget.tableId;
    final isRoom = widget.isRoom;
    final isTakeaway = !widget.isRoom && _orderType == _OrderType.takeaway;
    return () async {
      final attempt = await coordinator.printForQueuedKot(
        cart: cart,
        slotId: slotId,
        isRoom: isRoom,
        isTakeaway: isTakeaway,
        orderNotes: notes,
      );
      _offlinePrint = attempt;
      return attempt.fields;
    };
  }

  Map<String, dynamic>? _serverTotals;
  Timer? _totalsDebounce;

  Future<void> _editReviewPax(
    int currentPax,
    RestaurantTable? table,
    String? existingOrderId,
  ) async {
    final targetTable = table ??
        RestaurantTable(
          id: widget.tableId,
          serverId: widget.tableId,
          seats: 4,
          floor: '',
          state: TableState.free,
        );
    if (existingOrderId != null) {
      final ok = await editLiveOrderPax(
        context,
        ref,
        table: targetTable,
        orderId: existingOrderId,
        currentCount: currentPax,
      );
      if (ok && mounted) setState(() {});
      return;
    }
    final chosen = await CustomerCountSheet.show(
      context,
      targetTable,
      initialCount: currentPax,
      title: 'Guest count (PAX)',
      confirmLabel: 'Apply PAX',
    );
    if (chosen == null || !mounted) return;
    setDraftPax(ref, widget.tableId, chosen);
  }

  Future<void> _editCustomer() async {
    final current = _customer;
    if (current == null) return;
    final updated = await ref
        .read(customerLinkServiceProvider)
        .editCustomer(context, current);
    if (updated != null && mounted) {
      setState(() => _customer = updated);
    }
  }

  @override
  void dispose() {
    if (_submitted) {
      _notesNotifier?.state = '';
    }
    _notes.dispose();
    _totalsDebounce?.cancel();
    super.dispose();
  }

  void _scheduleTotalsPreview(List<CartLine> cart) {
    _totalsDebounce?.cancel();
    if (cart.isEmpty) {
      if (_serverTotals != null) {
        setState(() => _serverTotals = null);
      }
      return;
    }
    _totalsDebounce = Timer(const Duration(milliseconds: 200), () {
      _fetchTotalsPreview(cart);
    });
  }

  Future<void> _fetchTotalsPreview(List<CartLine> cart) async {
    final socketService = ref.read(socketServiceProvider);
    final response = await socketService.emitAck(
      'order:preview-totals',
      <String, dynamic>{'items': previewTotalsItems(cart)},
    );
    if (!mounted || response['kind'] == 'error') return;
    final totals = response['totals'];
    if (totals is Map) {
      setState(() {
        _serverTotals = Map<String, dynamic>.from(totals);
      });
    }
  }

  String _kitchenLabel(String key) => switch (key) {
        'tandoor' => 'Tandoor',
        'curry' => 'Curry / Main',
        'south' => 'South',
        'chinese' => 'Chinese',
        'beverages' => 'Beverages & Desserts',
        'tikka' => 'Tikka',
        _ => key[0].toUpperCase() + key.substring(1),
      };

  IconData _kitchenIcon(String key) => switch (key) {
        'tandoor' => Icons.local_fire_department_outlined,
        'curry' => Icons.soup_kitchen_outlined,
        'south' => Icons.ramen_dining_outlined,
        'chinese' => Icons.takeout_dining_outlined,
        'beverages' => Icons.local_cafe_outlined,
        _ => Icons.restaurant_menu,
      };

  List<Map<String, dynamic>> _itemsPayload(List<CartLine> cart) {
    return cart
        .map((l) => <String, dynamic>{
              'item_id': l.item.id,
              if (l.variationId != null) 'variation_id': l.variationId,
              'quantity': l.qty,
              'selected_options':
                  l.selectedOptions.map((o) => o.toJson()).toList(),
              if (l.selectedAddons.isNotEmpty)
                'selected_addons':
                    l.selectedAddons.map((g) => g.toJson()).toList(),
              if (l.weight != null) 'weight': l.weight,
              'notes': l.itemNote,
            })
        .toList();
  }

  String? _activeOrderIdForTable() {
    if (widget.isRoom) {
      final room = ref
          .read(roomsProvider)
          .where((r) => r.serverId == widget.tableId)
          .firstOrNull;
      // The slot's own id or nothing — see runningOrderForSlot. Falling back
      // to "any open order on this room/table" is how a freed table's next
      // round ended up on a stale order the desk no longer showed.
      final id = room?.activeOrderId;
      return (id == null || id.isEmpty) ? null : id;
    }
    if (_orderType != _OrderType.dineIn) return null;
    final table = ref
        .read(tablesProvider)
        .where((t) => t.serverId == widget.tableId)
        .firstOrNull;
    final id = table?.activeOrderId;
    return (id == null || id.isEmpty) ? null : id;
  }

  String? _orderIdFromResponse(
    Map<String, dynamic> response, {
    String? fallback,
  }) {
    final order = response['order'];
    if (order is Map && order['id'] != null) return order['id'].toString();
    return response['order_id']?.toString() ?? fallback;
  }

  void _rememberKotLabel(Map<String, dynamic> response) {
    final order = response['order'];
    final label = order is Map
        ? (order['kot_number']?.toString() ?? order['order_number']?.toString())
        : null;

    ref.read(lastKotIdProvider.notifier).state = label;
    // A takeaway sent from here on a desk with tokens comes back with one;
    // the success screen shows it above the KOT number.
    ref.read(lastTokenProvider.notifier).state = TokenInfo.fromAck(response);
  }

  Future<Map<String, dynamic>> _createOrUpdateOrder({
    required List<Map<String, dynamic>> items,
    required String notes,
  }) {
    final socketService = ref.read(socketServiceProvider);
    final existingOrderId = _activeOrderIdForTable();
    final flags = ref.read(flagsProvider);
    final draftPax =
        ref.read(draftPaxByTableProvider)[widget.tableId] ?? kMinPaxCount;
    final requestId = _pendingOrderRequestId ??= newRequestId();
    if (existingOrderId != null && items.isNotEmpty) {
      return socketService
          .emitAckWhenConnected('order:update', <String, dynamic>{
        'order_id': existingOrderId,
        'items_add': items,
        'notes': notes,
        'client_request_id': requestId,
      });
    }
    return socketService.emitAckWhenConnected('order:create', <String, dynamic>{
      if (widget.isRoom)
        'room_id': widget.tableId
      else if (_orderType == _OrderType.dineIn)
        'table_id': widget.tableId,
      'items': items,
      'notes': notes,
      'order_type': widget.isRoom
          ? 'room'
          : (_orderType == _OrderType.dineIn ? 'dine_in' : 'takeaway'),
      if (!widget.isRoom && _orderType == _OrderType.dineIn && flags.tablePax)
        'persons_count': draftPax,
      if (_customer != null && _customer!['id'] != null)
        'customer_id': _customer!['id'],
      'client_request_id': requestId,
    });
  }

  void _afterKotSent(
      SocketService socketService, String orderId, bool printKot) {
    clearDraftPax(ref, widget.tableId);
    String liveName = widget.tableId;
    for (final t in ref.read(tablesProvider)) {
      if (t.serverId == widget.tableId) {
        liveName = t.id;
        break;
      }
    }
    ref.read(liveActivityProvider).start(
          orderId: orderId,
          tableName: liveName,
          subtitle: '${ref.read(cartProvider).length} items · sent to kitchen',
        );
  }

  /// The order note, or '' when Order notes is off for this user: the field
  /// is hidden then, so nothing typed earlier may still be sent.
  String get _notesToSend =>
      ref.read(flagsProvider).orderNotes ? _notes.text : '';

  Future<_OrderFlowStepResult> _runOrderFlow({
    required bool generateBill,
    required bool collectPayment,
    String quickSettleMode = 'cash',
    bool printKot = true,
  }) async {
    final cart = ref.read(cartProvider);
    final socketService = ref.read(socketServiceProvider);
    String? orderId;
    _offlinePrint = null;
    // A new KOT is about to go: whatever token the last order had is not
    // this one's. (A retry whose KOT already went keeps its token.)
    if (_kotSentOrderId == null) {
      ref.read(lastTokenProvider.notifier).state = null;
    }

    if (_kotSentOrderId != null) {
      orderId = _kotSentOrderId;
    } else if (generateBill || collectPayment) {
      // Money paths always wait for a live connection — never queue a bill
      // generation or a payment offline. _createOrUpdateOrder already blocks
      // (via SocketService.emitAckWhenConnected) until it can reach the desk.
      final items = _itemsPayload(cart);
      final fallbackOrderId = _activeOrderIdForTable();

      final orderResponse = await _createOrUpdateOrder(
        items: items,
        notes: _notesToSend,
      );
      if (orderResponse['kind'] == 'error') {
        return _OrderFlowStepResult(
          failedStep: _OrderFlowStep.orderCreate,
          errorMessage: ackFailureText(orderResponse,
              fallback: 'Could not save order — please retry'),
        );
      }
      ref
          .read(syncServiceProvider)
          .applyOrderAck(orderResponse, includeHistory: true);
      clearDraftPax(ref, widget.tableId);

      orderId = _orderIdFromResponse(orderResponse, fallback: fallbackOrderId);
      if (orderId == null || orderId.isEmpty) {
        return const _OrderFlowStepResult(
          failedStep: _OrderFlowStep.orderCreate,
          errorMessage: 'Order saved but ID not returned — please retry',
        );
      }

      ref.read(cartProvider.notifier).setSyncStatusAll(SyncStatus.pending);
      final kotRequestId = _pendingKotRequestId ??= newRequestId();
      KotSendResult kotResponse;
      try {
        kotResponse = await ref.read(kotQueueProvider).sendKot(
              socketService,
              <String, dynamic>{
                'order_id': orderId,
                if (!printKot) 'print': false,
              },
              clientRequestId: kotRequestId,
              beforeQueue: printKot ? _directPrintHook(cart) : null,
            );
      } catch (_) {
        ref.read(cartProvider.notifier).setSyncStatusFailed();
        return const _OrderFlowStepResult(
          failedStep: _OrderFlowStep.kotSend,
          errorMessage: 'Failed to send KOT to kitchen — please retry',
        );
      }
      if (kotResponse.isQueued) {
        _kotSentOrderId = orderId;
        _pendingOrderRequestId = null;
        _pendingKotRequestId = null;
        return _OrderFlowStepResult(
          isQueued: true,
          printedDirect: _offlinePrint?.printedAnything ?? false,
          errorMessage: _offlinePrint?.message ??
              'Desk unreachable — KOT queued on this phone and will fire '
                  '$kAutoWhenDeskBack',
        );
      }
      if (kotResponse.isRejected) {
        ref.read(cartProvider.notifier).setSyncStatusFailed();
        return _OrderFlowStepResult(
          failedStep: _OrderFlowStep.kotSend,
          errorMessage: kotResponse.message?.isNotEmpty == true
              ? 'Kitchen refused this KOT: ${kotResponse.message}'
              : 'Failed to send KOT to kitchen — please retry',
        );
      }
      _kotSentOrderId = orderId;
      _pendingOrderRequestId = null;
      _pendingKotRequestId = null;
      ref.read(cartProvider.notifier).setSyncStatusAll(SyncStatus.synced);
      ref
          .read(syncServiceProvider)
          .applyOrderAck(kotResponse.ack, includeHistory: true);

      _rememberKotLabel(kotResponse.ack);
      _afterKotSent(socketService, orderId, printKot);
    } else {
      // Plain "send to kitchen" — no bill, no payment. This never blocks on
      // a lost connection: offlineOrderQueueProvider queues the whole
      // create/update + KOT-send unit and returns immediately, so the
      // waiter keeps working instead of watching a spinner or an error.
      final items = _itemsPayload(cart);
      final existingOrderId = _activeOrderIdForTable();
      final flags = ref.read(flagsProvider);
      final draftPax =
          ref.read(draftPaxByTableProvider)[widget.tableId] ?? kMinPaxCount;
      final orderRequestId = _pendingOrderRequestId ??= newRequestId();
      final kotRequestId = _pendingKotRequestId ??= newRequestId();
      final useUpdate = existingOrderId != null && items.isNotEmpty;
      final orderPayload = useUpdate
          ? <String, dynamic>{
              'order_id': existingOrderId,
              'items_add': items,
              'notes': _notesToSend,
            }
          : <String, dynamic>{
              if (widget.isRoom)
                'room_id': widget.tableId
              else if (_orderType == _OrderType.dineIn)
                'table_id': widget.tableId,
              'items': items,
              'notes': _notesToSend,
              'order_type': widget.isRoom
                  ? 'room'
                  : (_orderType == _OrderType.dineIn ? 'dine_in' : 'takeaway'),
              if (!widget.isRoom &&
                  _orderType == _OrderType.dineIn &&
                  flags.tablePax)
                'persons_count': draftPax,
              if (_customer != null && _customer!['id'] != null)
                'customer_id': _customer!['id'],
            };

      ref.read(cartProvider.notifier).setSyncStatusAll(SyncStatus.pending);
      OrderSubmitResult submitResult;
      try {
        submitResult = await ref.read(offlineOrderQueueProvider).submitOrder(
              socketService,
              orderEvent: useUpdate ? 'order:update' : 'order:create',
              orderPayload: orderPayload,
              orderRequestId: orderRequestId,
              kotRequestId: kotRequestId,
              tableId: offlineQueueSlotId(
                isRoom: widget.isRoom,
                isTakeaway: _orderType == _OrderType.takeaway,
                slotId: widget.tableId,
              ),
              beforeQueue: printKot ? _directPrintHook(cart) : null,
              printKot: printKot,
            );
      } catch (_) {
        ref.read(cartProvider.notifier).setSyncStatusFailed();
        return const _OrderFlowStepResult(
          failedStep: _OrderFlowStep.kotSend,
          errorMessage: 'Failed to send KOT to kitchen — please retry',
        );
      }

      if (submitResult.isQueued) {
        clearDraftPax(ref, widget.tableId);
        _pendingOrderRequestId = null;
        _pendingKotRequestId = null;
        return _OrderFlowStepResult(
          isQueued: true,
          printedDirect: _offlinePrint?.printedAnything ?? false,
          errorMessage: _offlinePrint?.message ??
              'Desk unreachable — order queued on this phone and will send '
                  '$kAutoWhenDeskBack',
        );
      }
      if (submitResult.isRejected) {
        ref.read(cartProvider.notifier).setSyncStatusFailed();
        final orderFailed = submitResult.orderAck['kind'] == 'error';
        return _OrderFlowStepResult(
          failedStep:
              orderFailed ? _OrderFlowStep.orderCreate : _OrderFlowStep.kotSend,
          errorMessage: orderFailed
              ? ackFailureText(submitResult.orderAck,
                  fallback: 'Could not save order — please retry')
              : (submitResult.kotAck['message']?.toString().isNotEmpty == true
                  ? 'Kitchen refused this KOT: ${submitResult.kotAck['message']}'
                  : 'Failed to send KOT to kitchen — please retry'),
        );
      }

      orderId = _orderIdFromResponse(submitResult.orderAck,
          fallback: existingOrderId);
      if (orderId == null || orderId.isEmpty) {
        return const _OrderFlowStepResult(
          failedStep: _OrderFlowStep.orderCreate,
          errorMessage: 'Order saved but ID not returned — please retry',
        );
      }

      ref
          .read(syncServiceProvider)
          .applyOrderAck(submitResult.orderAck, includeHistory: true);
      _kotSentOrderId = orderId;
      _pendingOrderRequestId = null;
      _pendingKotRequestId = null;
      ref.read(cartProvider.notifier).setSyncStatusAll(SyncStatus.synced);
      ref
          .read(syncServiceProvider)
          .applyOrderAck(submitResult.kotAck, includeHistory: true);

      _rememberKotLabel(submitResult.kotAck);
      _afterKotSent(socketService, orderId, printKot);
      // The order reached the desk but its KOT was parked (the link dropped in
      // between) and printed directly: say so rather than a bare "sent".
      final offlinePrint = _offlinePrint;
      if (offlinePrint != null && offlinePrint.attempted && !generateBill) {
        return _OrderFlowStepResult(
          isQueued: true,
          printedDirect: offlinePrint.printedAnything,
          errorMessage: offlinePrint.message,
        );
      }
    }

    if (!generateBill) return const _OrderFlowStepResult();

    final billResponse = await socketService.emitAckIdempotent(
      'bill:generate',
      <String, dynamic>{'order_id': orderId},
      timeout: const Duration(seconds: 15),
    );
    if (billResponse['kind'] == 'error') {
      return _OrderFlowStepResult(
        failedStep: _OrderFlowStep.billGenerate,
        errorMessage: ackFailureText(billResponse,
            fallback: 'Failed to generate bill — please retry',
            noAnswer: 'No answer from the desk — open the bill to check '
                'before retrying'),
      );
    }
    ref.read(syncServiceProvider).applyOrderAck(billResponse,
        includeHistory: true, markTableBilled: true);
    if (!collectPayment) return const _OrderFlowStepResult();

    final bills = (billResponse['bills'] is List)
        ? (billResponse['bills'] as List)
            .whereType<Map<dynamic, dynamic>>()
            .map((b) => Map<String, dynamic>.from(b))
            .toList()
        : <Map<String, dynamic>>[];
    if (bills.isEmpty) {
      return const _OrderFlowStepResult(
        failedStep: _OrderFlowStep.billGenerate,
        errorMessage: 'Bill generated but ID not returned — please retry',
      );
    }

    var paidBills = 0;
    for (final bill in bills) {
      final billId = bill['id']?.toString();
      if (billId == null || billId.isEmpty) {
        return const _OrderFlowStepResult(
          failedStep: _OrderFlowStep.billGenerate,
          errorMessage: 'Bill generated but ID not returned — please retry',
        );
      }
      final billTotal = Money.fromWire(bill['total_amount']);
      if (billTotal == null) {
        return const _OrderFlowStepResult(
          failedStep: _OrderFlowStep.payment,
          errorMessage:
              'Bill total missing — please settle from the bill screen',
        );
      }
      // Idempotent: the id is per intent (bill + mode + amount), reused on a
      // retry, retired on success, expired when unanswered (see
      // SocketService.emitAckIdempotent).
      final paymentResponse = await socketService.emitAckIdempotent(
        'bill:payment',
        <String, dynamic>{
          'bill_id': billId,
          'payments': [
            {'payment_mode': quickSettleMode, 'amount': billTotal.toWire()}
          ],
        },
        timeout: const Duration(seconds: 15),
      );
      if (paymentResponse['kind'] == 'error') {
        final paid =
            paidBills > 0 ? '$paidBills of ${bills.length} bills paid. ' : '';
        return _OrderFlowStepResult(
          failedStep: _OrderFlowStep.payment,
          errorMessage: paid +
              ackFailureText(paymentResponse,
                  fallback:
                      'Payment failed — please retry from the bill screen',
                  noAnswer: 'No answer from the desk — check the bill before '
                      'taking payment again'),
        );
      }
      paidBills++;
      ref
          .read(syncServiceProvider)
          .applyOrderAck(paymentResponse, includeHistory: true);
    }

    // The screen moves on before the desk answers; a refused or unconfirmed
    // print still has to reach the waiter.
    requestBillPrints(socketService,
        [for (final bill in bills) bill['id'].toString()], showAppToast);
    return const _OrderFlowStepResult();
  }

  Future<void> _submit() async {
    // The per-action PIN check itself needs a live round-trip to the desk
    // (operator:verify) — offline, it would block exactly the flow this
    // screen's offline-first send is meant to unblock. Skipping it here is
    // safe specifically because this is the plain KOT-send path: it never
    // touches money, and it's queued under the operator's already-verified
    // session token either way (see offlineOrderQueueProvider below) — the
    // desk still knows exactly who sent it once it syncs. Money actions
    // (generate_bill, payment, ...) are untouched and still always verify
    // PIN live before proceeding.
    final pinOk = isDeskOffline(ref)
        ? true
        : await requirePinIfNeeded(context, ref, 'kot');
    if (!pinOk || !mounted) return;
    await _submitWithFlow(generateBill: false, collectPayment: false);
  }

  Future<void> _submitWithFlow({
    required bool generateBill,
    required bool collectPayment,
    String quickSettleMode = 'cash',
    bool printKot = true,
    bool returnToBuilder = false,
  }) async {
    if (_running) return;
    _running = true;

    try {
      ref.read(feedbackServiceProvider).fire(const FeedbackHeavy());
      ref.read(orderNotesProvider.notifier).state = _notes.text;

      final completer = Completer<bool>();
      final runningFlow = _runOrderFlow(
        generateBill: generateBill,
        collectPayment: collectPayment,
        quickSettleMode: quickSettleMode,
        printKot: printKot,
      );
      unawaited(runningFlow.then((result) {
        if (!completer.isCompleted) completer.complete(result.isSuccess);
      }, onError: (Object _) {
        if (!completer.isCompleted) completer.complete(false);
      }));

      // A bill or a payment runs past the KOT's 15s; the overlay must not
      // give up before those acks do.
      await OrderSubmittingOverlay.show(context,
          completer: completer,
          timeout: generateBill || collectPayment
              ? OrderSubmittingOverlay.moneyTimeout
              : OrderSubmittingOverlay.defaultTimeout);
      if (!mounted) return;
      // The flow decides the outcome, not the overlay's timer: a slow desk
      // that still billed and took the money is a success, and showing
      // "could not be confirmed" would invite a second, duplicate send.
      _OrderFlowStepResult? result;
      try {
        result = await runningFlow;
      } catch (_) {}
      if (!mounted) return;
      if (result != null && result.isSuccess) {
        _submitted = true;
        _kotSentOrderId = null;
        _pendingOrderRequestId = null;
        _pendingKotRequestId = null;
        ref.read(cartProvider.notifier).clear();
        ref.read(orderNotesProvider.notifier).state = '';
        if (result.isQueued) {
          DynamicToast.show(context,
              message: result.errorMessage ??
                  'Desk unreachable — queued on this phone and will send '
                      '$kAutoWhenDeskBack',
              kind:
                  result.printedDirect ? ToastKind.success : ToastKind.warning,
              duration: const Duration(seconds: 4));
          context.go(returnToBuilder ? _builderRoute : _successRoute);
          return;
        }
        if (returnToBuilder) {
          final kotLabel = ref.read(lastKotIdProvider);
          DynamicToast.show(context,
              message: 'KOT $kotLabel sent to kitchen — not printed',
              kind: ToastKind.success);
          context.go(_builderRoute);
          return;
        }
        context.go(_successRoute);
        return;
      }

      String msg = 'Order could not be confirmed — please retry';
      if (result != null && result.errorMessage != null) {
        final stepLabel = switch (result.failedStep) {
          _OrderFlowStep.orderCreate => 'Order creation',
          _OrderFlowStep.kotSend => 'KOT to kitchen',
          _OrderFlowStep.billGenerate => 'Bill generation',
          _OrderFlowStep.payment => 'Payment',
          null => null,
        };
        msg = stepLabel != null
            ? '$stepLabel failed: ${result.errorMessage}'
            : result.errorMessage!;
      }

      if (mounted) {
        DynamicToast.show(context, message: msg, kind: ToastKind.error);
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _submitOnlyKot() async {
    // Same reasoning as _submit(): skip the live PIN round-trip only when
    // offline, only for this money-free path — see the comment there.
    final pinOk = isDeskOffline(ref)
        ? true
        : await requirePinIfNeeded(context, ref, 'kot');
    if (!pinOk || !mounted) return;
    await _submitWithFlow(
      generateBill: false,
      collectPayment: false,
      printKot: false,
      returnToBuilder: true,
    );
  }

  Future<void> _holdOrder() async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'hold');
    if (!pinOk || !mounted) return;
    if (_running) return;
    _running = true;

    try {
      ref.read(feedbackServiceProvider).fire(const FeedbackHeavy());
      ref.read(orderNotesProvider.notifier).state = _notes.text;

      final cart = ref.read(cartProvider);
      final orderResponse = await _createOrUpdateOrder(
        items: _itemsPayload(cart),
        notes: _notesToSend,
      );
      if (orderResponse['kind'] == 'error') {
        if (mounted) {
          DynamicToast.show(context,
              message: ackFailureText(orderResponse,
                  fallback: 'Could not save order — please retry'),
              kind: ToastKind.error);
        }
        return;
      }
      ref
          .read(syncServiceProvider)
          .applyOrderAck(orderResponse, includeHistory: true);
      clearDraftPax(ref, widget.tableId);

      final orderId = _orderIdFromResponse(
        orderResponse,
        fallback: _activeOrderIdForTable(),
      );
      if (orderId == null || orderId.isEmpty) {
        if (mounted) {
          DynamicToast.show(context,
              message: 'Order saved but ID not returned — please retry',
              kind: ToastKind.error);
        }
        return;
      }

      final holdResponse = await ref
          .read(socketServiceProvider)
          .emitAckIdempotent(
              'order:hold', <String, dynamic>{'order_id': orderId});
      if (holdResponse['kind'] == 'error') {
        if (mounted) {
          DynamicToast.show(context,
              message: holdResponse['message']?.toString() ??
                  'Could not hold order — please retry',
              kind: ToastKind.error);
        }
        return;
      }
      ref
          .read(syncServiceProvider)
          .applyOrderAck(holdResponse, includeHistory: true);

      if (!mounted) return;
      _submitted = true;
      ref.read(cartProvider.notifier).clear();
      ref.read(orderNotesProvider.notifier).state = '';
      DynamicToast.show(context,
          message: 'Order held — table reserved', kind: ToastKind.success);
      // Back to the tab the order began from (Tables), not blindly home: on
      // a QSR desk home is the Counter.
      context.go(HomeRoutes.tables);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _submitKotAndBill() async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'kot_and_bill');
    if (!pinOk || !mounted) return;
    await _submitWithFlow(generateBill: true, collectPayment: false);
  }

  Future<void> _submitDirectBill() async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'generate_bill');
    if (!pinOk || !mounted) return;
    await _submitWithFlow(
      generateBill: true,
      collectPayment: false,
      printKot: false,
    );
  }

  Future<void> _quickSettle() async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'quick_settle');
    if (!pinOk || !mounted) return;

    final mode = await _pickQuickSettleMode();
    if (mode == null || !mounted) return;

    await _submitWithFlow(
        generateBill: true, collectPayment: true, quickSettleMode: mode);
  }

  Future<String?> _pickQuickSettleMode() {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.palette.elevated,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(AppRadii.lg)),
        title: const Text('Payment Mode', style: AppTypography.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in const {
              'cash': (Icons.payments_outlined, 'Cash'),
              'upi': (Icons.phone_android_outlined, 'UPI'),
              'card': (Icons.credit_card_outlined, 'Card'),
            }.entries)
              ListTile(
                leading: Icon(entry.value.$1, color: ctx.palette.ink70),
                title: Text(entry.value.$2, style: AppTypography.bodyMd),
                onTap: () => Navigator.of(ctx).pop(entry.key),
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(AppRadii.sm)),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editCartLineNote(CartLine line, int index) async {
    final cart = ref.read(cartProvider);
    final totalUnits = cart.fold<int>(0, (sum, l) => sum + l.qty);
    final result = await showNoteEditorDialog(
      context,
      title: 'Note · ${line.item.name}',
      hintText: 'Allergies, prep notes…',
      tags: kItemNoteTags,
      initialNote: line.itemNote,
      secondaryToggleLabel: cart.length > 1
          ? 'Also apply to all $totalUnits items in cart'
          : null,
    );
    if (result == null || !mounted) return;
    ref.read(cartProvider.notifier).setNoteAt(index, result.note);
    if (result.secondaryChecked && result.note.isNotEmpty) {
      ref.read(cartProvider.notifier).applyNoteToAll(result.note);
      DynamicToast.show(
        context,
        message: 'Note applied to all items in cart',
        kind: ToastKind.success,
        duration: const Duration(seconds: 2),
      );
    }
  }

  Future<void> _showAllItemsNoteDialog() =>
      showApplyNoteToAllCartItemsDialog(context, ref);

  void _showCartLineMenu(BuildContext context, CartLine line, int index) {
    ref.read(feedbackServiceProvider).fire(const FeedbackMedium());
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(line.item.name, style: AppTypography.headline),
            Text(
              '×${line.qty}  ·  ${formatRupeesCompact(line.lineTotal)}',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: QuickActionTile(
                    icon: Icons.add,
                    label: '+1',
                    onTap: () {
                      Navigator.of(context).pop();
                      ref
                          .read(cartProvider.notifier)
                          .setQtyAt(index, line.qty + 1);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: QuickActionTile(
                    icon: Icons.remove,
                    label: '−1',
                    onTap: () {
                      Navigator.of(context).pop();
                      if (line.qty > 1) {
                        ref
                            .read(cartProvider.notifier)
                            .setQtyAt(index, line.qty - 1);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: QuickActionTile(
                    icon: Icons.edit_note,
                    label: 'Edit Note',
                    onTap: () {
                      Navigator.of(context).pop();
                      _editCartLineNote(line, index);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: QuickActionTile(
                    icon: Icons.delete_outline,
                    label: 'Remove',
                    onTap: () {
                      Navigator.of(context).pop();
                      ref
                          .read(feedbackServiceProvider)
                          .fire(const FeedbackError());
                      ref.read(cartProvider.notifier).removeAt(index);
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: context.sheetBottomInset),
          ],
        ),
      ),
    );
  }

  void _undoDelete(CartLine line) {
    ref.read(cartProvider.notifier).addCustom(
          item: line.item,
          qty: line.qty,
          mods: line.mods,
          selectedOptions: line.selectedOptions,
          selectedAddons: line.selectedAddons,
          modsExtra: line.modsExtra,
          itemNote: line.itemNote,
          variationId: line.variationId,
          variationName: line.variationName,
          weight: line.weight,
        );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.autoSend && !_autoSendFailed) {
      return ColoredBox(
        color: context.palette.paper,
        child: const Scaffold(backgroundColor: Colors.transparent),
      );
    }
    final cart = ref.watch(cartProvider);
    ref.listen<List<CartLine>>(cartProvider, (previous, next) {
      _scheduleTotalsPreview(next);
      if (_kotSentOrderId != null && previous != next) {
        _kotSentOrderId = null;
      }
    });
    final total = cart.map((l) => l.lineTotal).sumMoney();
    final serverTotal = (_serverTotals?['totalAmount'] as num?)?.toDouble();
    final byKitchen = <String, List<CartLine>>{};
    for (final l in cart) {
      byKitchen.putIfAbsent(l.item.kitchenSection, () => []).add(l);
    }
    final flags = ref.watch(flagsProvider);

    final tables = ref.watch(tablesProvider);
    final rooms = ref.watch(roomsProvider);
    final tableDisplay = widget.isRoom
        ? (rooms
                .where((r) => r.serverId == widget.tableId)
                .map((r) => r.id)
                .firstOrNull ??
            widget.tableId)
        : (tables
                .where((t) => t.serverId == widget.tableId)
                .map((t) => t.id)
                .firstOrNull ??
            widget.tableId);

    // Same rule as _activeOrderIdForTable: the slot's own order id decides,
    // never "some open order in the list on this table".
    final hasExistingOrder = widget.isRoom
        ? rooms.any(
            (r) =>
                r.serverId == widget.tableId &&
                r.activeOrderId != null &&
                r.activeOrderId!.isNotEmpty,
          )
        : tables.any(
            (t) =>
                t.serverId == widget.tableId &&
                t.activeOrderId != null &&
                t.activeOrderId!.isNotEmpty,
          );

    final activeBillCount = widget.isRoom
        ? (rooms
                .where((r) => r.serverId == widget.tableId)
                .map((r) => r.activeBillCount)
                .firstOrNull ??
            0)
        : (tables
                .where((t) => t.serverId == widget.tableId)
                .map((t) => t.activeBillCount)
                .firstOrNull ??
            0);
    final billAlreadyGenerated = activeBillCount > 0;

    final Widget actionControls = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          if (!widget.isRoom) ...[
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: hasExistingOrder
                        ? null
                        : () => setState(
                              () => _orderType = _OrderType.dineIn,
                            ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _orderType == _OrderType.dineIn
                            ? context.palette.selectedPill
                            : context.palette.surface,
                        borderRadius: const BorderRadius.horizontal(
                          left: AppRadii.sm,
                        ),
                        border: Border.all(
                          color: _orderType == _OrderType.dineIn
                              ? context.palette.selectedPill
                              : context.palette.hairline,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.restaurant,
                            size: 16,
                            color: _orderType == _OrderType.dineIn
                                ? context.palette.onSelectedPill
                                : context.palette.ink70,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Dine-in',
                            style: AppTypography.caption.copyWith(
                              color: _orderType == _OrderType.dineIn
                                  ? context.palette.onSelectedPill
                                  : context.palette.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: hasExistingOrder
                        ? null
                        : () => setState(
                              () => _orderType = _OrderType.takeaway,
                            ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _orderType == _OrderType.takeaway
                            ? context.palette.selectedPill
                            : context.palette.surface,
                        borderRadius: const BorderRadius.horizontal(
                          right: AppRadii.sm,
                        ),
                        border: Border.all(
                          color: _orderType == _OrderType.takeaway
                              ? context.palette.selectedPill
                              : context.palette.hairline,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.takeout_dining,
                            size: 16,
                            color: _orderType == _OrderType.takeaway
                                ? context.palette.onSelectedPill
                                : context.palette.ink70,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Takeaway',
                            style: AppTypography.caption.copyWith(
                              color: _orderType == _OrderType.takeaway
                                  ? context.palette.onSelectedPill
                                  : context.palette.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          LiquidPrimaryButton(
            label: 'Send to Kitchen',
            fullWidth: true,
            leadingIcon: Icons.restaurant_menu,
            onPressed: _submit,
          ),
          if (flags.canHold(billed: billAlreadyGenerated) ||
              flags.directKot) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (flags.canHold(billed: billAlreadyGenerated))
                  Expanded(
                    child: LiquidSecondaryButton(
                      label: 'Hold',
                      leadingIcon: Icons.pause_circle_outline,
                      onPressed: _holdOrder,
                    ),
                  ),
                if (flags.directKot) ...[
                  if (flags.canHold(billed: billAlreadyGenerated))
                    const SizedBox(width: 8),
                  Expanded(
                    child: LiquidSecondaryButton(
                      label: 'Only KOT',
                      leadingIcon: Icons.print_disabled_outlined,
                      onPressed: _submitOnlyKot,
                    ),
                  ),
                ],
              ],
            ),
          ],
          if ((flags.kotAndBill && flags.generateBill) ||
              flags.directBill ||
              flags.canQuickSettle) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (flags.kotAndBill && flags.generateBill)
                  Expanded(
                    child: LiquidSecondaryButton(
                      label: 'KOT + Bill',
                      leadingIcon: Icons.receipt_long,
                      onPressed:
                          billAlreadyGenerated ? null : _submitKotAndBill,
                    ),
                  ),
                if (flags.directBill) ...[
                  if (flags.kotAndBill && flags.generateBill)
                    const SizedBox(width: 8),
                  Expanded(
                    child: LiquidSecondaryButton(
                      label: 'Direct Bill',
                      leadingIcon: Icons.bolt,
                      onPressed:
                          billAlreadyGenerated ? null : _submitDirectBill,
                    ),
                  ),
                ],
                if (flags.canQuickSettle) ...[
                  if ((flags.kotAndBill && flags.generateBill) ||
                      flags.directBill)
                    const SizedBox(width: 8),
                  Expanded(
                    child: LiquidSecondaryButton(
                      label: 'Quick Settle',
                      leadingIcon: Icons.payments_outlined,
                      onPressed: billAlreadyGenerated ? null : _quickSettle,
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (billAlreadyGenerated) ...[
            const SizedBox(height: 8),
            Text(
              'Bill already generated — go back to collect payment',
              style: AppTypography.caption.copyWith(
                color: context.palette.ink50,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );

    return ColoredBox(
      color: context.palette.paper,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            final bool wide = box.isTwoPane && cart.isNotEmpty;
            final Widget mainColumn = Column(
              children: [
                Hero(
                  tag: HeroTags.cartBar,
                  child: Material(
                    color: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: Row(
                        children: [
                          Pressable(
                            onTap: cart.isEmpty ? null : () => context.pop(),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: context.palette.surface,
                                borderRadius:
                                    const BorderRadius.all(AppRadii.sm),
                                border:
                                    Border.all(color: context.palette.hairline),
                              ),
                              alignment: Alignment.center,
                              child: Icon(Icons.arrow_back,
                                  size: 18,
                                  color: cart.isEmpty
                                      ? context.palette.ink30
                                      : context.palette.ink70),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.isRoom
                                  ? 'Review · Room $tableDisplay'
                                  : 'Review · $tableDisplay',
                              style: AppTypography.sheetTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final hasFailure = ref.watch(
                      cartProvider.select(
                        (c) => c.any((l) => l.syncStatus == SyncStatus.failed),
                      ),
                    );
                    if (!hasFailure) return const SizedBox.shrink();
                    return GestureDetector(
                      onTap: () {
                        ref.read(cartProvider.notifier).retryFailed();
                        _submit();
                      },
                      child: Container(
                        width: double.infinity,
                        color: context.palette.warnBg,
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 16,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: context.palette.warnText,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sync failed — tap to retry',
                                style: TextStyle(
                                  color: context.palette.warnText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                Expanded(
                  child: cart.isEmpty
                      ? _EmptyCartGuard(
                          onBackToMenu: () => context.pop(),
                        )
                      : ListView(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.lg,
                            AppSpacing.lg,
                            AppSpacing.lg + context.sheetBottomInset,
                          ),
                          children: [
                            if (flags.tablePax &&
                                !widget.isRoom &&
                                _orderType == _OrderType.dineIn) ...[
                              const SizedBox(height: 12),
                              Builder(builder: (_) {
                                final existingId = _activeOrderIdForTable();
                                final table = ref
                                    .watch(tablesProvider)
                                    .where((t) => t.serverId == widget.tableId)
                                    .firstOrNull;
                                final activeOrder = existingId == null
                                    ? null
                                    : ref
                                        .watch(activeOrdersProvider)
                                        .where((o) => o.id == existingId)
                                        .firstOrNull;
                                final draftPax =
                                    ref.watch(draftPaxByTableProvider);
                                final paxCount = effectiveTablePax(
                                  tablePaxEnabled: flags.tablePax,
                                  draftPaxByTable: draftPax,
                                  tableId: widget.tableId,
                                  orderPersonsCount: activeOrder?.personsCount,
                                  tableCoverCount: table?.coverCount,
                                );
                                return AppCard(
                                  onTap: flags.tablePaxEdit
                                      ? () => _editReviewPax(
                                            paxCount,
                                            table,
                                            existingId,
                                          )
                                      : null,
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.people_outline,
                                        color: context.palette.terraText,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Guest Count · $paxCount PAX',
                                          style: AppTypography.bodyMd.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (flags.tablePaxEdit)
                                        Icon(
                                          Icons.chevron_right,
                                          color: context.palette.ink30,
                                          size: 20,
                                        ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                            if (flags.customers && flags.customerLink) ...[
                              const SizedBox(height: 12),
                              AppCard(
                                onTap: () async {
                                  final result = await ref
                                      .read(customerLinkServiceProvider)
                                      .pickAndLinkCustomer(context);
                                  if (result != null && mounted) {
                                    setState(() => _customer = result);
                                  }
                                },
                                child: Row(
                                  children: [
                                    Icon(
                                      _customer != null
                                          ? Icons.person
                                          : Icons.person_add_outlined,
                                      color: _customer != null
                                          ? context.palette.terraText
                                          : context.palette.ink70,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _customer != null
                                          ? Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _customer!['name']
                                                          ?.toString() ??
                                                      'Customer',
                                                  style: AppTypography.bodyMd
                                                      .copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (_customer!['phone'] !=
                                                        null &&
                                                    _customer!['phone']
                                                        .toString()
                                                        .isNotEmpty)
                                                  Text(
                                                    _customer!['phone']
                                                        .toString(),
                                                    style:
                                                        AppTypography.caption,
                                                  ),
                                              ],
                                            )
                                          : const Text(
                                              'Add Customer',
                                              style: AppTypography.bodyMd,
                                            ),
                                    ),
                                    if (_customer != null) ...[
                                      if (flags.customerEdit)
                                        GestureDetector(
                                          onTap: _editCustomer,
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                                right: 12),
                                            child: Icon(
                                              Icons.edit_outlined,
                                              color: context.palette.ink50,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      GestureDetector(
                                        onTap: () =>
                                            setState(() => _customer = null),
                                        child: Icon(
                                          Icons.close,
                                          color: context.palette.ink50,
                                          size: 18,
                                        ),
                                      ),
                                    ] else
                                      Icon(
                                        Icons.chevron_right,
                                        color: context.palette.ink30,
                                        size: 20,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'ITEMS',
                                    style: AppTypography.micro.copyWith(
                                      letterSpacing: 1.4,
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    foregroundColor: context.palette.terraText,
                                  ),
                                  onPressed: _showAllItemsNoteDialog,
                                  icon: const Icon(Icons.edit_note, size: 16),
                                  label: const Text('Note all items'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            AppCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (int i = 0; i < cart.length; i++) ...[
                                    Dismissible(
                                      key: ValueKey(cart[i].uid),
                                      direction: DismissDirection.endToStart,
                                      background: Container(
                                        alignment: Alignment.centerRight,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                        ),
                                        color: AppColors.danger.withValues(
                                          alpha: 0.85,
                                        ),
                                        child: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.white,
                                        ),
                                      ),
                                      onDismissed: (_) {
                                        ref
                                            .read(feedbackServiceProvider)
                                            .fire(const FeedbackMedium());
                                        final deleted = cart[i];
                                        final uid = deleted.uid;
                                        final current = ref.read(cartProvider);
                                        final idx = current.indexWhere(
                                          (l) => l.uid == uid,
                                        );
                                        if (idx >= 0) {
                                          ref
                                              .read(cartProvider.notifier)
                                              .removeAt(idx);
                                        }

                                        DynamicToast.show(
                                          context,
                                          message:
                                              '${deleted.item.name} removed',
                                          duration: const Duration(seconds: 4),
                                          actionLabel: 'Undo',
                                          onAction: () => _undoDelete(deleted),
                                        );
                                      },
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => ItemDetailSheet.show(
                                          context,
                                          cart[i].item,
                                          editing: cart[i],
                                        ),
                                        onLongPress: () => _showCartLineMenu(
                                          context,
                                          cart[i],
                                          i,
                                        ),
                                        child: CartRow(line: cart[i], index: i),
                                      ),
                                    ),
                                    if (i < cart.length - 1)
                                      Divider(
                                        height: 1,
                                        color: context.palette.ink10,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'KOT PREVIEW',
                              style: AppTypography.micro.copyWith(
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            AppCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (int i = 0;
                                      i < byKitchen.entries.length;
                                      i++) ...[
                                    _KotRow(
                                      icon: _kitchenIcon(
                                        byKitchen.keys.elementAt(i),
                                      ),
                                      label: _kitchenLabel(
                                        byKitchen.keys.elementAt(i),
                                      ),
                                      lines: byKitchen.values.elementAt(i),
                                    ),
                                    if (i < byKitchen.entries.length - 1)
                                      Divider(
                                        height: 1,
                                        color: context.palette.ink10,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            if (flags.orderNotes) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'ORDER NOTES',
                                      style: AppTypography.micro.copyWith(
                                        letterSpacing: 1.4,
                                      ),
                                    ),
                                  ),
                                  ValueListenableBuilder<TextEditingValue>(
                                    valueListenable: _notes,
                                    builder: (_, val, __) {
                                      final note = val.text.trim();
                                      if (note.isEmpty || cart.isEmpty) {
                                        return const SizedBox.shrink();
                                      }
                                      return TextButton.icon(
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          foregroundColor:
                                              context.palette.terraText,
                                        ),
                                        onPressed: () {
                                          ref
                                              .read(cartProvider.notifier)
                                              .applyNoteToAll(note);
                                          DynamicToast.show(
                                            context,
                                            message:
                                                'Note applied to all items',
                                            kind: ToastKind.success,
                                            duration:
                                                const Duration(seconds: 2),
                                          );
                                        },
                                        icon: const Icon(Icons.done_all,
                                            size: 15),
                                        label: const Text('Apply to all items'),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              AppCard(
                                child: TextField(
                                  controller: _notes,
                                  maxLines: 2,
                                  cursorColor: context.palette.terraText,
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    hintText: 'Allergies, urgency, etc.',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Builder(
                              builder: (_) {
                                var foodTotal = Money.zero;
                                var liquorTotal = Money.zero;
                                var bevTotal = Money.zero;
                                for (final l in cart) {
                                  final type =
                                      l.item.kitchenSection.toLowerCase();
                                  final lineAmt = l.lineTotal;
                                  if (type == 'beverages') {
                                    bevTotal += lineAmt;
                                  } else if (type == 'liquor' ||
                                      type == 'bar') {
                                    liquorTotal += lineAmt;
                                  } else {
                                    foodTotal += lineAmt;
                                  }
                                }
                                final showLiquor = liquorTotal.isPositive &&
                                    flags.liquorBilling;
                                final showBev = bevTotal.isPositive &&
                                    flags.beveragesBilling;

                                return AppCard(
                                  child: Column(
                                    children: [
                                      if (showLiquor || showBev) ...[
                                        Row(
                                          children: [
                                            const Text(
                                              'Food',
                                              style: AppTypography.bodyMd,
                                            ),
                                            const Spacer(),
                                            Text(
                                              formatRupeesCompact(foodTotal),
                                              style: AppTypography.bodyMd,
                                            ),
                                          ],
                                        ),
                                        if (showLiquor) ...[
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Text(
                                                'Liquor',
                                                style: AppTypography.bodyMd,
                                              ),
                                              const Spacer(),
                                              Text(
                                                formatRupeesCompact(
                                                    liquorTotal),
                                                style: AppTypography.bodyMd,
                                              ),
                                            ],
                                          ),
                                        ],
                                        if (showBev) ...[
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Text(
                                                'Beverages',
                                                style: AppTypography.bodyMd,
                                              ),
                                              const Spacer(),
                                              Text(
                                                formatRupeesCompact(bevTotal),
                                                style: AppTypography.bodyMd,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ] else ...[
                                        Row(
                                          children: [
                                            const Text(
                                              'Subtotal',
                                              style: AppTypography.bodyMd,
                                            ),
                                            const Spacer(),
                                            Text(
                                              formatRupeesCompact(total),
                                              style: AppTypography.bodyMd,
                                            ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(
                                        serverTotal != null
                                            ? 'Includes GST & service charge'
                                            : 'Calculating final total…',
                                        style: AppTypography.caption,
                                        textAlign: TextAlign.right,
                                      ),
                                      const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 10),
                                        child: _DashedDivider(),
                                      ),
                                      Row(
                                        children: [
                                          Text(
                                            'Total',
                                            style: AppTypography.title.copyWith(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15.5),
                                          ),
                                          const Spacer(),
                                          Hero(
                                            tag: HeroTags.orderTotal,
                                            child: Material(
                                              color: Colors.transparent,
                                              child: KineticRupeeCounter(
                                                amount: serverTotal ??
                                                    total.asRupeesForDisplay,
                                                fontSize: 24,
                                                color: context.palette.ink,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                ),
                if (cart.isNotEmpty && !wide) actionControls,
              ],
            );

            if (!wide) return mainColumn;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: mainColumn),
                Container(width: 1, color: context.palette.hairline),
                SizedBox(
                  width: 356,
                  child: SingleChildScrollView(child: actionControls),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _KotRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<CartLine> lines;
  const _KotRow({required this.icon, required this.label, required this.lines});
  @override
  Widget build(BuildContext context) {
    final qty = lines.fold<int>(0, (s, l) => s + l.qty);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: context.palette.terraSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: context.palette.onTerraSoft),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.bodyMd.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${lines.length} ${lines.length == 1 ? "item" : "items"} · '
                  '$qty units',
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: context.palette.ink05,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '1 KOT',
              style: AppTypography.micro.copyWith(letterSpacing: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCartGuard extends ConsumerWidget {
  final VoidCallback onBackToMenu;
  const _EmptyCartGuard({
    required this.onBackToMenu,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _showEmptyCartDialog(context);
      },
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shopping_basket_outlined,
              color: context.palette.ink30,
              size: 48,
            ),
            const SizedBox(height: 12),
            const Text(
              'Cart is empty',
              style: AppTypography.title,
            ),
            const SizedBox(height: 4),
            const Text(
              'Go back and add items',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 20),
            LiquidPrimaryButton(
              label: 'Add Items',
              fullWidth: true,
              leadingIcon: Icons.add,
              onPressed: () => context.pop(),
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (_) {
                final history = ref.watch(historyProvider);
                final lastOrder = history
                    .where(
                      (o) =>
                          o.lines.isNotEmpty &&
                          o.status != OrderStatus.cancelled,
                    )
                    .firstOrNull;
                if (lastOrder == null) {
                  return const SizedBox.shrink();
                }
                return LiquidSecondaryButton(
                  label: 'Repeat Last Order (${lastOrder.id})',
                  leadingIcon: Icons.replay,
                  onPressed: () {
                    final menu = ref.read(menuProvider);
                    int added = 0;
                    final skipped = <String>[];
                    for (final line in lastOrder.lines) {
                      final menuItem = menu
                          .where((m) => line.itemId.isNotEmpty
                              ? m.id == line.itemId
                              : m.name == line.name)
                          .firstOrNull;
                      if (menuItem != null) {
                        final modsExtra = line.price - menuItem.price;
                        ref.read(cartProvider.notifier).addCustom(
                              item: menuItem,
                              qty: line.qty,
                              mods: line.mods,
                              modsExtra: modsExtra,
                              itemNote: '',
                              variationId: line.variationId,
                              variationName: line.variationName,
                            );
                        added++;
                      } else {
                        skipped.add(line.name);
                      }
                    }
                    ref
                        .read(feedbackServiceProvider)
                        .fire(const FeedbackMedium());
                    final summary = skipped.isEmpty
                        ? '$added item${added == 1 ? '' : 's'} added from ${lastOrder.id}'
                        : '$added item${added == 1 ? '' : 's'} added, '
                            '${skipped.length} item${skipped.length == 1 ? '' : 's'} '
                            'skipped: '
                            '${skipped.take(3).join(', ')}'
                            '${skipped.length > 3 ? ' (+${skipped.length - 3} more)' : ''}';
                    DynamicToast.show(context,
                        message: summary,
                        kind: ToastKind.success,
                        duration: const Duration(seconds: 4));
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showEmptyCartDialog(BuildContext context) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nothing to review'),
        content: const Text(
          'Your cart is empty. Go back and add items to place an order.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Go to Menu'),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true) onBackToMenu();
    });
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      child: LayoutBuilder(builder: (_, constraints) {
        const dashWidth = 5.0;
        const gap = 4.0;
        final count = (constraints.maxWidth / (dashWidth + gap)).floor();
        return Row(
          children: List.generate(
            count,
            (_) => Container(
              width: dashWidth,
              height: 1,
              margin: const EdgeInsets.only(right: gap),
              color: context.palette.hairline,
            ),
          ),
        );
      }),
    );
  }
}
