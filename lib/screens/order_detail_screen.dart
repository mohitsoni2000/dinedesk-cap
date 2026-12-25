import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/currency.dart';
import '../data/money.dart';
import '../data/providers.dart';
import '../models/customer_field_rules.dart';
import '../models/server_models.dart';
import '../models/token.dart';
import '../models/wire.dart';
import '../motion/motion.dart';
import '../services/log.dart';
import '../services/offline_guard.dart';
import '../services/pin_guard.dart';
import '../theme/tokens.dart';
import '../services/app_messenger.dart';
import '../utils/ack_message.dart';
import '../utils/pax_helper.dart';
import '../utils/print_bill_result.dart';
import '../utils/socket_helpers.dart';
import '../widgets/app_card.dart';
import '../widgets/dynamic_toast.dart';
import '../widgets/liquid_chrome.dart';
import '../widgets/payment_sheet.dart';
import '../widgets/token_badge.dart';
import '../widgets/discount_sheet.dart';
import '../widgets/coupon_sheet.dart';
import '../widgets/offers_sheet.dart';
import '../widgets/redeem_points_sheet.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  final String orderId;

  final bool embedded;

  final VoidCallback? onClose;

  const OrderDetailScreen({
    super.key,
    required this.orderId,
    this.embedded = false,
    this.onClose,
  });

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  String get orderId => widget.orderId;

  List<ServerBill> _bills = [];

  /// What payment sheets recorded on [_bills]: reopened after a part
  /// payment, the sheet offers only what each bill still owes (the desk
  /// refuses a settled bill), instead of the stale generated totals.
  final BillDues _billDues = BillDues();
  String? _billId;
  String? _billNumber;
  Money? _billTotal;
  Money? _billGst;
  Money? _billServiceCharge;
  Money? _discountAmount;
  String? _discountLabel;
  bool _billGenerated = false;
  bool _paymentCollected = false;
  bool _generatingBill = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDeskBill());
  }

  /// The desk already billed this order (its table or room carries a bill):
  /// load that bill now, as the desk's own Bill screen does on open, so
  /// payment and printing are offered without a Generate Bill tap.
  /// `bill:generate` hands back the bills an order already has, adding any
  /// items sent since, which is exactly the desk's open-time resync.
  Future<void> _loadDeskBill() async {
    if (!mounted || _billGenerated || _generatingBill) return;
    final order = ref
        .read(historyProvider)
        .where((o) => o.id == orderId || o.orderId == orderId)
        .firstOrNull;
    if (order == null || !_billedOnDesk(order.orderId)) return;
    final flags = ref.read(flagsProvider);
    if (!flags.generateBill && !flags.directBill) return;
    if (isDeskOffline(ref)) return;

    setState(() => _generatingBill = true);
    final response = await ref.read(socketServiceProvider).emitAckIdempotent(
        'bill:generate', <String, dynamic>{'order_id': order.orderId},
        timeout: const Duration(seconds: 15));
    if (!mounted) return;
    if (response['kind'] == 'error') {
      setState(() => _generatingBill = false);
      DynamicToast.show(context,
          message: response['message']?.toString() ?? 'Could not load the bill',
          kind: ToastKind.error);
      return;
    }
    _applyGeneratedBills(response, order, announce: false);
  }

  bool _billedOnDesk(String orderId) =>
      ref
          .read(tablesProvider)
          .any((t) => t.activeOrderId == orderId && t.activeBillCount > 0) ||
      ref
          .read(roomsProvider)
          .any((r) => r.activeOrderId == orderId && r.activeBillCount > 0) ||
      ref.read(activeOrdersProvider).any((o) => o.id == orderId && o.hasBills);

  /// A bill always reports its discount, ₹0 included; only a real amount
  /// means a discount is on the order.
  bool get _hasDiscount => _discountAmount?.isPositive ?? false;

  bool _hasLinkedCustomer(HistoryOrder order) =>
      order.customerId != null && order.customerId!.isNotEmpty;

  Future<void> _linkCustomer(HistoryOrder order) async {
    await ref
        .read(customerLinkServiceProvider)
        .pickAndLinkCustomer(context, orderId: order.orderId);
  }

  Future<void> _redeemPoints(HistoryOrder order) async {
    final customerId = order.customerId;
    if (customerId == null || customerId.isEmpty) return;
    await RedeemPointsSheet.show(
      context,
      orderId: order.orderId,
      customerId: customerId,
      customerName: order.customerName,
    );
  }

  Future<void> _addCoGuest(HistoryOrder order) async {
    final isAdmin =
        (ref.read(operatorProvider)?.role ?? '').toLowerCase() == 'admin';
    await ref.read(customerLinkServiceProvider).addCoGuest(
          context,
          orderId: order.orderId,
          allowBlacklistOverride: isAdmin,
        );
  }

  Future<void> _removeCoGuest(HistoryOrder order, String customerId) async {
    await ref
        .read(customerLinkServiceProvider)
        .removeCoGuest(context, orderId: order.orderId, customerId: customerId);
  }

  Future<void> _editPax(HistoryOrder order) async {
    final matched = ref
        .read(tablesProvider)
        .where((t) => t.id == order.tableId || t.serverId == order.tableId)
        .firstOrNull;
    final table = matched ??
        RestaurantTable(
          id: order.tableId.isNotEmpty ? order.tableId : 'Table',
          serverId: order.tableId,
          seats: 4,
          floor: '',
          state: TableState.mine,
        );
    await editLiveOrderPax(
      context,
      ref,
      table: table,
      orderId: order.orderId,
      currentCount: order.personsCount ?? kMinPaxCount,
    );
  }

  static String _kitchenLabel(String key) => switch (key) {
        'tandoor' => 'Tandoor',
        'curry' => 'Curry / Main',
        'south' => 'South',
        'chinese' => 'Chinese',
        'beverages' => 'Beverages & Desserts',
        _ => key[0].toUpperCase() + key.substring(1),
      };

  static IconData _kitchenIcon(String key) => switch (key) {
        'tandoor' => Icons.local_fire_department_outlined,
        'curry' => Icons.soup_kitchen_outlined,
        'south' => Icons.ramen_dining_outlined,
        'chinese' => Icons.takeout_dining_outlined,
        'beverages' => Icons.local_cafe_outlined,
        _ => Icons.restaurant_menu,
      };

  Future<void> _reprintKot(BuildContext context, {String? kotNumber}) async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'kot_reprint');
    if (!pinOk || !context.mounted) return;

    unawaited(HapticFeedback.mediumImpact());
    final socketService = ref.read(socketServiceProvider);

    final order = ref
        .read(historyProvider)
        .where((o) => o.id == orderId || o.orderId == orderId)
        .firstOrNull;
    bool acked = false;
    socketService.emit(
      'print:kot',
      <String, dynamic>{
        'order_id': order?.orderId ?? orderId,
        if (kotNumber != null && kotNumber.isNotEmpty) 'kot_number': kotNumber,
      },
      onAck: (response) {
        acked = true;
        if (!mounted) return;
        if (response['kind'] == 'error') {
          DynamicToast.show(context,
              message: ackFailureText(response,
                  fallback: 'Reprint failed',
                  noAnswer: 'No answer from the desk — check the kitchen '
                      'printer before reprinting'),
              kind: ToastKind.error);
        } else if (response['queued'] == false) {
          // The desk drops a reprint of the same KOT asked for seconds ago;
          // the slip is already on its way.
          DynamicToast.show(context,
              message: 'This KOT was just sent to the printer',
              kind: ToastKind.info,
              duration: const Duration(seconds: 2));
        } else {
          // Desk KOT numbers already read "KOT-007".
          final label = kotNumber ?? 'KOT';
          DynamicToast.show(context,
              message: 'Reprint queued ($label) · admin desktop',
              kind: ToastKind.success,
              duration: const Duration(seconds: 2));
        }
      },
    );
    scheduleSocketTimeout(
      // Longer than the ack itself (the adaptive timeout reaches 24s):
      // emitAck always answers, so this is only a backstop, never a
      // second, earlier verdict.
      duration: const Duration(seconds: 30),
      isMounted: () => mounted,
      isStillWaiting: () => !acked,
      onTimeout: () {
        DynamicToast.show(context,
            message: 'Reprint request timed out — please retry',
            kind: ToastKind.error);
      },
    );
  }

  Future<void> _handleReprintKotPress(
      BuildContext context, HistoryOrder order) async {
    final kotNumbers = order.lines
        .map((l) => l.kotNumber)
        .where((k) => k != null && k.isNotEmpty)
        .cast<String>()
        .toSet()
        .toList();

    if (kotNumbers.length <= 1) {
      await _reprintKot(context, kotNumber: kotNumbers.firstOrNull);
      return;
    }

    // Multiple KOT rounds! Show dialog to let waiter pick which KOT to reprint or Latest
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Pick KOT to Reprint', style: AppTypography.title),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop('latest'),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Latest KOT Round', style: AppTypography.bodyMd),
            ),
          ),
          for (final kn in kotNumbers)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(kn),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(kn, style: AppTypography.bodyMd),
              ),
            ),
        ],
      ),
    );

    if (picked == null || !context.mounted) return;
    await _reprintKot(context, kotNumber: picked == 'latest' ? null : picked);
  }

  Future<void> _printBill(BuildContext context) async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'bill_reprint');
    if (!pinOk || !context.mounted) return;

    final socketService = ref.read(socketServiceProvider);
    final billIds =
        _bills.isNotEmpty ? _bills.map((b) => b.id).toList() : [_billId!];
    final acks = <Map<String, dynamic>>[];
    for (final id in billIds) {
      socketService.emit('print:bill', <String, dynamic>{
        'bill_id': id,
      }, onAck: (response) {
        if (!mounted) return;
        acks.add(response);
        if (acks.length != billIds.length) return;
        final result = summarizePrintBillAcks(acks);
        final refusal = result.refusal;
        if (refusal != null) {
          DynamicToast.show(context, message: refusal, kind: ToastKind.error);
          return;
        }
        DynamicToast.show(context,
            message:
                '${billIds.length} bill${billIds.length > 1 ? "s" : ""} queued · admin desktop',
            kind: ToastKind.success);
      });
    }
  }

  Future<void> _confirmCancel(BuildContext context, HistoryOrder order) async {
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'cancel_order');
    if (!pinOk || !context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.palette.elevated,
        title: Text('Cancel order ${order.id}?', style: AppTypography.title),
        content: const Text(
            'The kitchen will be notified to stop preparation. This cannot be undone.',
            style: AppTypography.bodyMd),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep order'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Cancel order',
                style: TextStyle(color: context.palette.dangerText)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    unawaited(HapticFeedback.heavyImpact());

    final socketService = ref.read(socketServiceProvider);
    unawaited(socketService.emitAckIdempotent('order:cancel', {
      'order_id': order.orderId,
      'reason': 'Cancelled by waiter',
    }).then((response) {
      if (!mounted || !context.mounted) return;
      if (response['kind'] == 'error') {
        DynamicToast.show(context,
            message: response['message']?.toString() ?? 'Cancel failed',
            kind: ToastKind.error);
        return;
      }

      final list = ref.read(historyProvider);
      ref.read(historyProvider.notifier).state = [
        for (final o in list)
          if (o.id == order.id)
            o.copyWith(status: OrderStatus.cancelled)
          else
            o,
      ];
      if (mounted) {
        DynamicToast.show(context,
            message: 'Order ${order.id} cancelled', kind: ToastKind.warning);

        _close();
      }
    }));
  }

  Future<void> _generateBill(HistoryOrder order) async {
    if (_generatingBill) return;
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'generate_bill');
    if (!pinOk || !mounted) return;
    _generatingBill = true;
    setState(() {});
    unawaited(HapticFeedback.heavyImpact());

    final socketService = ref.read(socketServiceProvider);
    unawaited(socketService
        .emitAckIdempotent(
            'bill:generate',
            {
              'order_id': order.orderId,
            },
            timeout: const Duration(seconds: 15))
        .then((response) {
      if (!mounted) return;
      if (response['kind'] == 'error') {
        setState(() => _generatingBill = false);
        DynamicToast.show(context,
            message: ackFailureText(response,
                fallback: 'Bill generation failed',
                noAnswer: 'No answer from the desk — reopen the order to see '
                    'whether the bill was made'),
            kind: ToastKind.error);
      } else {
        _applyGeneratedBills(response, order);
      }
    }));

    scheduleSocketTimeout(
      // Longer than the ack itself (the adaptive timeout reaches 24s):
      // emitAck always answers, so this is only a backstop, never a
      // second, earlier verdict.
      duration: const Duration(seconds: 30),
      isMounted: () => mounted,
      isStillWaiting: () => _generatingBill,
      onTimeout: () {
        setState(() => _generatingBill = false);
        DynamicToast.show(context,
            message: 'Bill generation timed out — please retry',
            kind: ToastKind.error);
      },
    );
  }

  /// Takes the bills a `bill:generate` ack carries onto the screen.
  void _applyGeneratedBills(Map<String, dynamic> response, HistoryOrder order,
      {bool announce = true}) {
    final billsRaw = response['bills'];
    final parsedBills = <ServerBill>[];
    if (billsRaw is List) {
      for (final b in billsRaw) {
        if (b is Map) {
          try {
            parsedBills.add(ServerBill.fromMap(Map<String, dynamic>.from(b)));
          } on WireFormatException catch (e) {
            logE('[OrderDetail]', 'dropped a malformed bill', e);
          }
        }
      }
    }
    final bill = (billsRaw is List && billsRaw.isNotEmpty && billsRaw[0] is Map)
        ? Map<String, dynamic>.from(billsRaw[0] as Map)
        : null;

    final grandTotal = parsedBills.map((b) => b.totalAmount).sumMoney();

    setState(() {
      _generatingBill = false;
      _billGenerated = true;
      _bills = parsedBills;
      _billDues.clear();
      _billId = bill?['id']?.toString() ?? response['bill_id']?.toString();
      _billNumber = bill?['bill_number']?.toString() ??
          response['bill_number']?.toString();

      _billTotal = parsedBills.isNotEmpty ? grandTotal : order.total;
      _billGst =
          Money.fromWire(bill?['total_gst']) ?? Money.fromWire(response['gst']);
      _billServiceCharge = Money.fromWire(bill?['service_charge']) ??
          Money.fromWire(response['service_charge']);
      _discountAmount = Money.fromWire(bill?['discount_amount']) ??
          Money.fromWire(response['discount']);
      _discountLabel = response['discount_label']?.toString();
    });
    // A bill loaded on open is not a new bill: no auto-print, no toast.
    if (!announce) return;
    if (ref.read(flagsProvider).autoPrintBillOnGenerate) {
      final socketService = ref.read(socketServiceProvider);
      final billIds = _bills.isNotEmpty
          ? _bills.map((b) => b.id).toList()
          : (_billId != null ? [_billId!] : const <String>[]);
      requestBillPrints(socketService, billIds, showAppToast);
    }
    DynamicToast.show(context,
        message:
            'Bill generated${_billNumber != null ? ' · $_billNumber' : ''}',
        kind: ToastKind.success);
  }

  /// A counter order (takeaway or standing) is not a table to bill at the
  /// end of a meal: its payment is one tap. It bills the order if this
  /// screen has no bills for it yet (the desk hands back the bills it
  /// already has), then opens the payment sheet, cover tickets included.
  Future<void> _collect(HistoryOrder order) async {
    if (_generatingBill) return;
    if (_bills.isNotEmpty) {
      await _openPayment();
      return;
    }
    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'generate_bill');
    if (!pinOk || !mounted) return;
    setState(() => _generatingBill = true);
    final response = await ref.read(socketServiceProvider).emitAckIdempotent(
        'bill:generate', <String, dynamic>{'order_id': order.orderId},
        timeout: const Duration(seconds: 15));
    if (!mounted) return;
    if (response['kind'] == 'error') {
      setState(() => _generatingBill = false);
      DynamicToast.show(context,
          message: response['message']?.toString() ?? 'Bill generation failed',
          kind: ToastKind.error);
      return;
    }
    _applyGeneratedBills(response, order);
    await _openPayment();
  }

  Future<void> _openPayment() async {
    if (_bills.isEmpty && _billId == null) return;
    final billsToPass = _bills.isNotEmpty
        ? _bills
        : [
            ServerBill(
                id: _billId!,
                billNumber: _billNumber ?? '',
                totalAmount: _billTotal ?? Money.zero,
                billType: 'food',
                isPaid: false)
          ];

    final currentOrder =
        ref.read(historyProvider).where((o) => o.id == orderId).firstOrNull;
    final paid = await PaymentSheet.show(
      context,
      bills: billsToPass,
      hasCustomer: currentOrder != null && _hasLinkedCustomer(currentOrder),
      dues: _billDues,
    );
    if (paid == true && mounted) {
      setState(() => _paymentCollected = true);
      DynamicToast.show(context,
          message: 'Payment collected', kind: ToastKind.success);
    }
  }

  Future<void> _openDiscount(HistoryOrder order) async {
    final result = await DiscountSheet.show(
      context,
      orderId: order.orderId,
      orderTotal: order.total,
    );
    if (result != null && mounted) {
      final orderMap = result['order'];
      if (orderMap is Map) {
        setState(() {
          _discountAmount = Money.fromWire(orderMap['discount_amount']) ??
              Money.fromWire(result['discount_amount']);
          _discountLabel = orderMap['discount_label']?.toString() ??
              result['discount_label']?.toString();
        });
      } else {
        setState(() {
          _discountAmount = Money.fromWire(result['discount_amount']) ??
              Money.fromWire(result['amount']);
          _discountLabel = result['discount_label']?.toString() ??
              result['label']?.toString();
        });
      }

      _remakeBill(order);
      DynamicToast.show(context,
          message:
              'Discount applied${_discountLabel != null ? ' · $_discountLabel' : ''}',
          kind: ToastKind.success);
    }
  }

  /// The desk resyncs an order's bill whenever its discount changes; the bill
  /// is made again here so this screen shows the new total.
  void _remakeBill(HistoryOrder order) {
    if (!_billGenerated) return;
    _billGenerated = false;
    _bills = [];
    _billId = null;
    unawaited(_generateBill(order));
  }

  /// The desk's "Remove Discount": discount:remove takes it off the order
  /// (same Discounts permission as applying one) and the bill is made again.
  Future<void> _removeDiscount(HistoryOrder order) async {
    if (!requireDesk(context, ref)) return;
    final amount = _discountAmount;
    final label = _discountLabel;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: dialogContext.palette.elevated,
        title: const Text('Remove the discount?', style: AppTypography.title),
        content: Text(
            '${amount != null ? '${formatRupeesCompact(amount)} off' : 'The discount'}'
            '${label != null ? ' ($label)' : ''} comes off this order and the '
            'bill is made again at the full total.',
            style: AppTypography.bodyMd),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Remove discount',
                style: TextStyle(color: dialogContext.palette.dangerText)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final response = await ref.read(socketServiceProvider).emitAckIdempotent(
        'discount:remove', <String, dynamic>{'order_id': order.orderId},
        timeout: const Duration(seconds: 15));
    if (!mounted) return;
    if (response['kind'] == 'error') {
      DynamicToast.show(context,
          message: ackFailureText(response,
              fallback: 'Could not remove the discount',
              noAnswer: 'No answer from the desk — an older desk cannot '
                  'remove a discount from Crew; remove it at the desk'),
          kind: ToastKind.error);
      return;
    }
    setState(() {
      _discountAmount = null;
      _discountLabel = null;
    });
    _remakeBill(order);
    DynamicToast.show(context,
        message: 'Discount removed', kind: ToastKind.success);
  }

  Future<void> _openCoupon(HistoryOrder order) async {
    final result = await CouponSheet.show(context, orderId: order.orderId);
    if (result != null && mounted) {
      final orderMap = result['order'];
      if (orderMap is Map) {
        setState(() {
          _discountAmount = Money.fromWire(orderMap['discount_amount']);
          _discountLabel = orderMap['discount_label']?.toString() ?? 'Coupon';
        });
      }
      _remakeBill(order);
      DynamicToast.show(context,
          message:
              'Coupon applied${_discountLabel != null ? ' · $_discountLabel' : ''}',
          kind: ToastKind.success);
    }
  }

  Future<void> _openOffers(HistoryOrder order) async {
    final result = await OffersSheet.show(context, orderId: order.orderId);
    if (result != null && mounted) {
      setState(() {
        _discountAmount = Money.fromWire(result['discount_amount']);
        _discountLabel = result['discount_label']?.toString() ?? 'Offer';
      });
      _remakeBill(order);
      DynamicToast.show(context,
          message:
              'Offer applied${_discountLabel != null ? ' · $_discountLabel' : ''}',
          kind: ToastKind.success);
    }
  }

  void _close() {
    if (widget.onClose != null) {
      widget.onClose!();
    } else if (context.canPop()) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(historyProvider);
    final flags = ref.watch(flagsProvider);
    final order = orders
        .where((o) => o.id == orderId || o.orderId == orderId)
        .firstOrNull;
    // A room order is a guest's stay: the desk never offers Cancel on it,
    // because cancelling releases the room and voids its bills.
    final isRoomOrder = order != null &&
        (ref.watch(roomsProvider.select(
                (rs) => rs.any((r) => r.activeOrderId == order.orderId))) ||
            ref.watch(activeOrdersProvider.select(
                (os) => os.any((o) => o.id == order.orderId && o.isRoom))));

    ref.listen<List<ServerOrder>>(activeOrdersProvider, (_, activeOrders) {
      if (_billGenerated || order == null) return;
      for (final active in activeOrders) {
        if (active.id != order.orderId) continue;
        if (active.hasBills) setState(() => _billGenerated = true);
        break;
      }
    });

    if (order == null) {
      return ColoredBox(
        color: context.palette.paper,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Column(
              children: [
                _DetailHeader(title: 'Order', onBack: _close),
                const Spacer(),
                Icon(Icons.error_outline,
                    color: context.palette.ink30, size: 48),
                const SizedBox(height: 12),
                const Text('Order not found', style: AppTypography.title),
                const SizedBox(height: 4),
                const Text('It may have been removed',
                    style: AppTypography.caption),
                const Spacer(),
              ],
            ),
          ),
        ),
      );
    }

    final byKitchen = <String, List<HistoryOrderLine>>{};
    for (final l in order.lines) {
      byKitchen.putIfAbsent(l.kitchenSection, () => []).add(l);
    }

    final isCancelled = order.status == OrderStatus.cancelled;
    final isSent = order.status == OrderStatus.sent ||
        order.status == OrderStatus.modified;
    // Takeaway / standing from the counter: billed and paid in one tap.
    final isCounterOrder =
        order.tokenLabel != null || order.fulfillmentType != null;

    return DragToDismiss.overscroll(
      onDismiss: _close,
      child: ColoredBox(
        color: context.palette.paper,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Column(
              children: [
                _DetailHeader(
                  title: order.id,
                  onBack: _close,
                  trailing: _StatusBadge(status: order.status),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      AppCard(
                        child: Row(
                          children: [
                            if (order.tokenLabel case final token?)
                              TokenBadge(
                                label: token,
                                status:
                                    order.tokenStatus ?? TokenStatus.unknown,
                                showStatus: true,
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: context.palette.tableMineBg,
                                  borderRadius:
                                      const BorderRadius.all(AppRadii.xs),
                                  border: Border.all(
                                      color: AppColors.terra400
                                          .withValues(alpha: 0.4)),
                                ),
                                child: Text(order.tableId,
                                    style: AppTypography.caption
                                        .copyWith(fontWeight: FontWeight.w700)),
                              ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${order.itemCount} items · ${order.time}',
                                      style: AppTypography.bodyMd),
                                  const SizedBox(height: 2),
                                  Text(
                                      _paymentCollected
                                          ? 'Payment collected'
                                          : _billGenerated
                                              ? 'Bill generated'
                                              : order.status ==
                                                      OrderStatus.cancelled
                                                  ? 'Order cancelled'
                                                  : order.status ==
                                                          OrderStatus.modified
                                                      ? 'Modified after sending'
                                                      : 'Sent to kitchen',
                                      style: AppTypography.caption),
                                ],
                              ),
                            ),
                            Text(formatRupeesCompact(order.total),
                                style: AppTypography.headline),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (flags.tablePax &&
                          order.orderType != 'takeaway' &&
                          order.orderType != 'room' &&
                          (order.orderType == 'dine_in' ||
                              (order.tokenLabel == null &&
                                  (order.personsCount ?? 0) > 0))) ...[
                        Builder(builder: (_) {
                          final canEditPax = flags.tablePaxEdit &&
                              order.status != OrderStatus.cancelled;
                          final paxCount = (order.personsCount != null &&
                                  order.personsCount! > 0)
                              ? order.personsCount!
                              : 1;
                          return AppCard(
                            onTap: canEditPax ? () => _editPax(order) : null,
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
                                    style: AppTypography.bodyMd
                                        .copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                if (canEditPax)
                                  Icon(Icons.chevron_right,
                                      color: context.palette.ink30, size: 18),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 12),
                      ],
                      // Changing the customer needs its own permission on the
                      // desk (customer:link_order), not just the module.
                      if (flags.customers) ...[
                        if (flags.customerLink) ...[
                          AppCard(
                            onTap: () => _linkCustomer(order),
                            child: Row(
                              children: [
                                Icon(
                                  _hasLinkedCustomer(order)
                                      ? Icons.person
                                      : Icons.person_add_outlined,
                                  color: _hasLinkedCustomer(order)
                                      ? context.palette.terraText
                                      : context.palette.ink70,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _hasLinkedCustomer(order)
                                      ? Text(
                                          order.customerName?.isNotEmpty == true
                                              ? order.customerName!
                                              : 'Customer',
                                          style: AppTypography.bodyMd.copyWith(
                                              fontWeight: FontWeight.w600),
                                        )
                                      : const Text('Link Customer',
                                          style: AppTypography.bodyMd),
                                ),
                                Icon(Icons.chevron_right,
                                    color: context.palette.ink30, size: 18),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (flags.loyalty &&
                            _hasLinkedCustomer(order) &&
                            !isDeskOffline(ref) &&
                            !_paymentCollected &&
                            order.status != OrderStatus.paid &&
                            order.status != OrderStatus.cancelled) ...[
                          AppCard(
                            onTap: () => _redeemPoints(order),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.stars_rounded,
                                  color: context.palette.terraText,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Redeem Loyalty Points',
                                    style: AppTypography.bodyMd.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  'No OTP',
                                  style: AppTypography.micro.copyWith(
                                    color: context.palette.ink50,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.chevron_right,
                                    color: context.palette.ink30, size: 18),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        _TableCoGuestsCard(
                          order: order,
                          canEdit: flags.customerLink &&
                              !isDeskOffline(ref) &&
                              !_paymentCollected &&
                              order.status != OrderStatus.paid &&
                              order.status != OrderStatus.cancelled,
                          showPreferencesBanner: flags.guestPreferencesBanner,
                          onAddGuest: () => _addCoGuest(order),
                          onRemoveGuest: (customerId) =>
                              _removeCoGuest(order, customerId),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_billGenerated) ...[
                        AppCard(
                          background:
                              context.palette.successBg.withValues(alpha: 0.65),
                          border: Border.all(
                              color: context.palette.successText
                                  .withValues(alpha: 0.35)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.receipt_long_outlined,
                                      color: context.palette.successText,
                                      size: 18),
                                  const SizedBox(width: 8),
                                  Text('Bill Details',
                                      style: AppTypography.title.copyWith(
                                          color: context.palette.successText)),
                                  const Spacer(),
                                  if (_billNumber != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: context.palette.successBg,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(_billNumber!,
                                          style: AppTypography.micro.copyWith(
                                              color:
                                                  context.palette.successText,
                                              letterSpacing: 0.6)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  const Text('Subtotal',
                                      style: AppTypography.bodyMd),
                                  const Spacer(),
                                  Text(formatRupeesCompact(order.total),
                                      style: AppTypography.bodyMd),
                                ],
                              ),
                              if (_hasDiscount) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(
                                        'Discount${_discountLabel != null ? ' ($_discountLabel)' : ''}',
                                        style: AppTypography.bodyMd.copyWith(
                                            color:
                                                context.palette.successText)),
                                    // The ✕ the desk shows on its discount line.
                                    if (flags.discounts && !_paymentCollected)
                                      IconButton(
                                        tooltip: 'Remove discount',
                                        onPressed: () => _removeDiscount(order),
                                        icon: Icon(Icons.cancel_outlined,
                                            size: 18,
                                            color: context.palette.successText),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                            minWidth: 36, minHeight: 36),
                                      ),
                                    const Spacer(),
                                    Text(
                                        '-${formatRupeesCompact(_discountAmount!)}',
                                        style: AppTypography.bodyMd.copyWith(
                                            color:
                                                context.palette.successText)),
                                  ],
                                ),
                              ],
                              if (_billGst != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Expanded(
                                        child: Text('GST',
                                            style: AppTypography.bodyMd)),
                                    Text(formatRupeesCompact(_billGst!),
                                        style: AppTypography.bodyMd),
                                  ],
                                ),
                              ],
                              if (_billServiceCharge != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Expanded(
                                        child: Text('Service Charge',
                                            style: AppTypography.bodyMd)),
                                    Text(
                                        formatRupeesCompact(
                                            _billServiceCharge!),
                                        style: AppTypography.bodyMd),
                                  ],
                                ),
                              ],
                              Divider(height: 16, color: context.palette.ink10),
                              Row(
                                children: [
                                  const Text('Total',
                                      style: AppTypography.title),
                                  const Spacer(),
                                  Text(
                                      formatRupeesCompact(
                                          _billTotal ?? order.total),
                                      style: AppTypography.headline),
                                ],
                              ),
                              if (_paymentCollected) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: context.palette.successBg,
                                    borderRadius:
                                        const BorderRadius.all(AppRadii.xs),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.check_circle,
                                          color: context.palette.successText,
                                          size: 16),
                                      const SizedBox(width: 6),
                                      Text('PAID',
                                          style: AppTypography.micro.copyWith(
                                              color:
                                                  context.palette.successText,
                                              letterSpacing: 0.8)),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      for (final entry in byKitchen.entries) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: context.palette.terraSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(_kitchenIcon(entry.key),
                                    size: 14,
                                    color: context.palette.onTerraSoft),
                              ),
                              const SizedBox(width: 10),
                              Text(_kitchenLabel(entry.key).toUpperCase(),
                                  style: AppTypography.micro
                                      .copyWith(letterSpacing: 1.2)),
                            ],
                          ),
                        ),
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (int i = 0; i < entry.value.length; i++) ...[
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: context.palette.ink05,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Center(
                                          child: Text('${entry.value[i].qty}×',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                      fontWeight:
                                                          FontWeight.w700)),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(entry.value[i].name,
                                                style: AppTypography.bodyMd),
                                            if (entry
                                                .value[i].mods.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                  entry.value[i].mods
                                                      .join(' · '),
                                                  style: AppTypography.caption
                                                      .copyWith(
                                                          color: context
                                                              .palette.ink70)),
                                            ],
                                          ],
                                        ),
                                      ),
                                      Text(
                                          formatRupeesCompact(entry
                                              .value[i].price
                                              .times(entry.value[i].qty)),
                                          style: AppTypography.bodyMd.copyWith(
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                                if (i < entry.value.length - 1)
                                  Divider(
                                      height: 1, color: context.palette.ink10),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (order.notes != null && order.notes!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('NOTES',
                            style: AppTypography.micro
                                .copyWith(letterSpacing: 1.4)),
                        const SizedBox(height: 8),
                        AppCard(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.sticky_note_2_outlined,
                                  color: context.palette.ink70, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(order.notes!,
                                    style: AppTypography.bodyMd),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(
                    children: [
                      if (isSent) ...[
                        Row(
                          children: [
                            if (flags.kotReprint)
                              Expanded(
                                child: LiquidSecondaryButton(
                                  label: 'Reprint KOT',
                                  leadingIcon: Icons.print_outlined,
                                  onPressed: isCancelled
                                      ? null
                                      : () => _handleReprintKotPress(
                                          context, order),
                                ),
                              ),
                            if (!_billGenerated &&
                                !isRoomOrder &&
                                (flags.cancelOrder || flags.voidBills)) ...[
                              if (flags.kotReprint) const SizedBox(width: 8),
                              Expanded(
                                child: LiquidSecondaryButton(
                                  label: isCancelled
                                      ? 'Cancelled'
                                      : 'Cancel Order',
                                  leadingIcon: isCancelled
                                      ? Icons.block
                                      : Icons.cancel_outlined,
                                  onPressed: isCancelled
                                      ? null
                                      : () => _confirmCancel(context, order),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (isSent && !_paymentCollected) ...[
                        // An unpaid bill still takes a discount, as on the
                        // desk: discount:apply resyncs the bill there.
                        if (flags.discounts || flags.offers) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (flags.discounts) ...[
                                Expanded(
                                  child: LiquidSecondaryButton(
                                    // A discount already on the order is
                                    // replaced, as on the desk: discount:apply
                                    // overwrites it. The bill line's ✕ removes it.
                                    label: 'Discount',
                                    leadingIcon: Icons.discount_outlined,
                                    onPressed: () => _openDiscount(order),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: LiquidSecondaryButton(
                                    label: 'Coupon',
                                    leadingIcon:
                                        Icons.confirmation_number_outlined,
                                    onPressed: () => _openCoupon(order),
                                  ),
                                ),
                              ],
                              if (flags.offers) ...[
                                if (flags.discounts) const SizedBox(width: 8),
                                Expanded(
                                  child: LiquidSecondaryButton(
                                    label: 'Offers',
                                    leadingIcon: Icons.local_activity_outlined,
                                    onPressed: () => _openOffers(order),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                        if (isCounterOrder) ...[
                          if (flags.collectPayment &&
                              (flags.generateBill || _bills.isNotEmpty)) ...[
                            const SizedBox(height: 8),
                            LiquidPrimaryButton(
                              label: _generatingBill
                                  ? 'Billing...'
                                  : 'Collect payment',
                              fullWidth: true,
                              leadingIcon: _generatingBill
                                  ? Icons.hourglass_top
                                  : Icons.payments_outlined,
                              onPressed: _generatingBill
                                  ? null
                                  : () => _collect(order),
                            ),
                          ],
                        ] else if (_billGenerated) ...[
                          if (flags.collectPayment) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: LiquidPrimaryButton(
                                    label: 'Collect Payment',
                                    fullWidth: true,
                                    leadingIcon: Icons.payment_outlined,
                                    onPressed: _openPayment,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ] else if (flags.generateBill) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: LiquidPrimaryButton(
                                  label: _generatingBill
                                      ? 'Generating...'
                                      : 'Generate Bill',
                                  fullWidth: true,
                                  leadingIcon: _generatingBill
                                      ? Icons.hourglass_top
                                      : Icons.receipt_long_outlined,
                                  onPressed: _generatingBill
                                      ? null
                                      : () => _generateBill(order),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                      if (_billGenerated &&
                          flags.canPrintBill &&
                          (_bills.isNotEmpty || _billId != null)) ...[
                        const SizedBox(height: 8),
                        LiquidSecondaryButton(
                          label: _bills.length > 1
                              ? 'Print All Bills (${_bills.length})'
                              : 'Print Bill',
                          leadingIcon: Icons.receipt_long_outlined,
                          onPressed: () => _printBill(context),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailHeader extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final Widget? trailing;
  const _DetailHeader(
      {required this.title, required this.onBack, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          Pressable(
            onTap: onBack,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: const BorderRadius.all(AppRadii.sm),
                border: Border.all(color: context.palette.hairline),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.arrow_back,
                  size: 18, color: context.palette.ink70),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title,
                style: AppTypography.sheetTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final OrderStatus status;
  const _StatusBadge({required this.status});

  (Color, Color) _tint(BuildContext context) => switch (status) {
        OrderStatus.sent => (
            context.palette.successBg,
            context.palette.successText
          ),
        OrderStatus.modified => (
            context.palette.warnBg,
            context.palette.warnText
          ),
        OrderStatus.cancelled => (
            context.palette.dangerBg,
            context.palette.dangerText
          ),
        OrderStatus.paid => (context.palette.paidBg, context.palette.paidText),
      };

  String get _label => switch (status) {
        OrderStatus.sent => 'SENT',
        OrderStatus.modified => 'MODIFIED',
        OrderStatus.cancelled => 'CANCELLED',
        OrderStatus.paid => 'PAID',
      };

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _tint(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(_label,
          style: AppTypography.micro.copyWith(
            color: fg,
            letterSpacing: 0.8,
          )),
    );
  }
}

class _TableCoGuestsCard extends StatelessWidget {
  final HistoryOrder order;
  final bool canEdit;
  final bool showPreferencesBanner;
  final VoidCallback onAddGuest;
  final ValueChanged<String> onRemoveGuest;

  const _TableCoGuestsCard({
    required this.order,
    required this.canEdit,
    required this.showPreferencesBanner,
    required this.onAddGuest,
    required this.onRemoveGuest,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasPrimary = order.customerId != null && order.customerId!.isNotEmpty;
    final coGuests = order.coGuests;
    final linkedCount = (hasPrimary ? 1 : 0) + coGuests.length;
    final totalSlots =
        (order.personsCount != null && order.personsCount! > 0)
            ? order.personsCount!
            : 1;

    final specialAlerts = <String>[];
    final prefAlerts = <String>[];
    if (hasPrimary) {
      final pName = order.customerName?.isNotEmpty == true
          ? order.customerName!
          : 'Primary Guest';
      if (isSpecialDayTodayIst(order.customerDob)) {
        specialAlerts.add('Birthday: $pName');
      }
      if (isSpecialDayTodayIst(order.customerAnniversary)) {
        specialAlerts.add('Anniversary: $pName');
      }
      if (showPreferencesBanner) {
        final tags = extractGuestPreferenceTags(order.customerPreferences);
        if (tags.isNotEmpty) {
          prefAlerts.add('$pName: ${tags.join(' · ')}');
        }
      }
    }
    for (final cg in coGuests) {
      if (isSpecialDayTodayIst(cg.dob)) {
        specialAlerts.add('Birthday: ${cg.name}');
      }
      if (isSpecialDayTodayIst(cg.anniversary)) {
        specialAlerts.add('Anniversary: ${cg.name}');
      }
      if (showPreferencesBanner) {
        final tags = extractGuestPreferenceTags(cg.preferences);
        if (tags.isNotEmpty) {
          prefAlerts.add('${cg.name}: ${tags.join(' · ')}');
        }
      }
    }

    if (!canEdit &&
        coGuests.isEmpty &&
        specialAlerts.isEmpty &&
        prefAlerts.isEmpty) {
      return const SizedBox.shrink();
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.groups_outlined, color: palette.terraText, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Table Guests ($linkedCount/$totalSlots)',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: palette.ink70,
                  ),
                ),
              ),
              if (canEdit)
                GestureDetector(
                  onTap: onAddGuest,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: palette.terraSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.terraBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 14, color: palette.terraText),
                        const SizedBox(width: 2),
                        Text(
                          'Add Guest',
                          style: AppTypography.micro.copyWith(
                            color: palette.terraText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (coGuests.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: coGuests.map((cg) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: cg.isVip ? palette.warnText : palette.hairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        cg.name,
                        style: AppTypography.caption.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (cg.phone != null && cg.phone!.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Text(
                          cg.phone!,
                          style: AppTypography.micro
                              .copyWith(color: palette.ink50),
                        ),
                      ],
                      if (cg.discountBlacklisted) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: palette.dangerBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'No Disc',
                            style: AppTypography.micro.copyWith(
                              color: palette.dangerText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      if (canEdit) ...[
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () => onRemoveGuest(cg.customerId),
                          child: Icon(Icons.close,
                              size: 14, color: palette.ink50),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
          ] else if (canEdit) ...[
            const SizedBox(height: 6),
            Text(
              'Optional — tap Add Guest to link companions on this table',
              style: AppTypography.caption.copyWith(color: palette.ink50),
            ),
          ],
          if (specialAlerts.isNotEmpty || prefAlerts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final msg in specialAlerts)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: palette.infoBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      msg,
                      style: AppTypography.micro.copyWith(
                        color: palette.infoText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                for (final msg in prefAlerts)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: palette.warnBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      msg,
                      style: AppTypography.micro.copyWith(
                        color: palette.warnText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
