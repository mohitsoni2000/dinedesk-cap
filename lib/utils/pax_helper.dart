import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../services/offline_guard.dart';
import '../utils/ack_message.dart';
import '../widgets/customer_count_sheet.dart';
import '../widgets/dynamic_toast.dart';

const int kMinPaxCount = 1;
const int kMaxPaxCount = 100;

int clampPaxCount(int count) => count.clamp(kMinPaxCount, kMaxPaxCount);

void setDraftPax(WidgetRef ref, String tableId, int count) {
  final current = ref.read(draftPaxByTableProvider);
  ref.read(draftPaxByTableProvider.notifier).state = <String, int>{
    ...current,
    tableId: clampPaxCount(count),
  };
}

void clearDraftPax(WidgetRef ref, String tableId) {
  final current = ref.read(draftPaxByTableProvider);
  if (!current.containsKey(tableId)) return;
  final next = Map<String, int>.from(current)..remove(tableId);
  ref.read(draftPaxByTableProvider.notifier).state = next;
}

/// Resolves the live or draft PAX count for a dine-in table slot.
int effectiveTablePax({
  required bool tablePaxEnabled,
  required Map<String, int> draftPaxByTable,
  required String tableId,
  int? orderPersonsCount,
  int? tableCoverCount,
}) {
  if (!tablePaxEnabled) return 1;
  if (orderPersonsCount != null && orderPersonsCount > 0) {
    return clampPaxCount(orderPersonsCount);
  }
  if (tableCoverCount != null && tableCoverCount > 0) {
    return clampPaxCount(tableCoverCount);
  }
  final draft = draftPaxByTable[tableId];
  if (draft != null && draft > 0) return clampPaxCount(draft);
  return 1;
}

/// Emits `order:update_covers` to the desk, updates local stores from the ACK,
/// and surfaces toast feedback cleanly.
Future<bool> editLiveOrderPax(
  BuildContext context,
  WidgetRef ref, {
  required RestaurantTable table,
  required String orderId,
  required int currentCount,
}) async {
  if (!requireDesk(context, ref)) return false;
  final chosen = await CustomerCountSheet.show(
    context,
    table,
    initialCount: clampPaxCount(currentCount),
    title: 'Edit guest count',
    confirmLabel: 'Update PAX',
  );
  if (chosen == null || !context.mounted) return false;
  if (chosen == currentCount) return true;

  final response = await ref.read(socketServiceProvider).emitAck(
    'order:update_covers',
    <String, dynamic>{
      'order_id': orderId,
      'persons_count': clampPaxCount(chosen),
    },
  );
  if (!context.mounted) return false;
  if (response['kind'] == 'error') {
    DynamicToast.show(
      context,
      message: ackFailureText(
        response,
        fallback: 'Could not update guest count — please try again',
      ),
      kind: ToastKind.error,
    );
    return false;
  }

  ref.read(syncServiceProvider).applyOrderAck(response, includeHistory: true);
  clearDraftPax(ref, table.serverId);
  DynamicToast.show(
    context,
    message: 'Guest count updated to $chosen PAX',
    kind: ToastKind.success,
    duration: const Duration(seconds: 2),
  );
  return true;
}
