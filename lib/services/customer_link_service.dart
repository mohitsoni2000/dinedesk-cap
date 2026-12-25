import 'package:flutter/material.dart';

import '../widgets/customer_sheet.dart';
import '../widgets/dynamic_toast.dart';
import 'socket_service.dart';
import 'sync_service.dart';

class CustomerLinkService {
  final SocketService _socket;
  final SyncService _sync;

  CustomerLinkService(this._socket, this._sync);

  Future<Map<String, dynamic>?> pickAndLinkCustomer(
    BuildContext context, {
    String? orderId,
  }) async {
    final customer = await CustomerSheet.show(context);
    if (customer == null) return null;
    if (orderId == null) return customer;

    final customerId = customer['id']?.toString();
    if (customerId == null || customerId.isEmpty) return customer;

    final response = await _socket.emitAckIdempotent('customer:link_order', {
      'order_id': orderId,
      'customer_id': customerId,
    });

    if (response['kind'] == 'error') {
      if (context.mounted) {
        DynamicToast.show(context,
            message:
                response['message']?.toString() ?? 'Could not link customer',
            kind: ToastKind.error);
      }
      return null;
    }

    _sync.applyOrderAck(response, includeHistory: true);
    return customer;
  }

  Future<Map<String, dynamic>?> addCoGuest(
    BuildContext context, {
    required String orderId,
    String? overrideReason,
    bool allowBlacklistOverride = false,
  }) async {
    final customer = await CustomerSheet.show(context, coGuestMode: true);
    if (customer == null) return null;

    final customerId = customer['id']?.toString();
    if (customerId == null || customerId.isEmpty) return customer;

    var reason = overrideReason?.trim();
    for (var attempt = 0; attempt < 2; attempt++) {
      final response = await _socket.emitAckIdempotent('order:co_guest:add', {
        'order_id': orderId,
        'customer_id': customerId,
        if (reason != null && reason.isNotEmpty) 'override_reason': reason,
      });

      if (response['kind'] != 'error') {
        _sync.applyOrderAck(response, includeHistory: true);
        return customer;
      }

      final rawMsg = response['message']?.toString() ?? '';
      if (rawMsg.contains('CUSTOMER_BLACKLISTED')) {
        final cleanMsg = rawMsg
            .replaceFirst(RegExp(r'^CUSTOMER_BLACKLISTED:\s*'), '')
            .trim();
        if (attempt == 0 && allowBlacklistOverride && context.mounted) {
          final typed = await _promptBlacklistOverride(
            context,
            guestName: customer['name']?.toString() ?? 'Guest',
            reasonMessage: cleanMsg,
          );
          if (typed != null && typed.isNotEmpty) {
            reason = typed;
            continue;
          }
          return null;
        }
        if (context.mounted) {
          DynamicToast.show(
            context,
            message: cleanMsg.isNotEmpty
                ? cleanMsg
                : 'This guest is blocked from being added.',
            kind: ToastKind.error,
          );
        }
        return null;
      }

      if (context.mounted) {
        DynamicToast.show(context,
            message: rawMsg.isNotEmpty ? rawMsg : 'Could not add table guest',
            kind: ToastKind.error);
      }
      return null;
    }
    return null;
  }

  Future<String?> _promptBlacklistOverride(
    BuildContext context, {
    required String guestName,
    required String reasonMessage,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Override Blocked Guest ($guestName)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reasonMessage.isNotEmpty
                  ? reasonMessage
                  : 'This guest is marked as do-not-serve. Enter an admin reason to continue.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Override reason',
                hintText: 'Required reason for audit log',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Override & Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<bool> removeCoGuest(
    BuildContext context, {
    required String orderId,
    required String customerId,
  }) async {
    final response = await _socket.emitAckIdempotent('order:co_guest:remove', {
      'order_id': orderId,
      'customer_id': customerId,
    });

    if (response['kind'] == 'error') {
      if (context.mounted) {
        DynamicToast.show(context,
            message: response['message']?.toString() ??
                'Could not remove table guest',
            kind: ToastKind.error);
      }
      return false;
    }

    _sync.applyOrderAck(response, includeHistory: true);
    return true;
  }

  Future<Map<String, dynamic>?> editCustomer(
    BuildContext context,
    Map<String, dynamic> customer,
  ) {
    return CustomerSheet.showEdit(context, customer);
  }
}
