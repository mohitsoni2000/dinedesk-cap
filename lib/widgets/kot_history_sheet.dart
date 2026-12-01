import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/currency.dart';
import '../theme/tokens.dart';
import 'app_surface.dart';
import 'kot_edit_sheet.dart';
import 'kot_shift_sheet.dart';
import 'liquid_chrome.dart';
import 'sheet_handle.dart';

class KotHistorySheet extends ConsumerWidget {
  final String tableServerId;
  const KotHistorySheet({super.key, required this.tableServerId});

  static Future<void> show(BuildContext context, String tableServerId) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => KotHistorySheet(tableServerId: tableServerId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allOrders = ref.watch(historyProvider);
    final tables = ref.watch(tablesProvider);

    final table = tables.where((t) => t.serverId == tableServerId).firstOrNull;
    final tableDisplay = table?.id ?? tableServerId;
    final activeOrderId = table?.activeOrderId;

    final tableOrders = allOrders.where((o) {
      if (o.status == OrderStatus.paid || o.status == OrderStatus.cancelled) {
        return false;
      }
      if (activeOrderId != null && o.orderId == activeOrderId) return true;
      if (o.tableId == tableDisplay) return true;
      if (o.tableId == tableServerId) return true;
      return false;
    }).toList()
      ..sort((a, b) {
        final aKey = '${a.date}T${a.time}';
        final bKey = '${b.date}T${b.time}';
        return bKey.compareTo(aKey);
      });

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      expand: false,
      builder: (_, scroll) => AppSurface(
        borderRadius: const BorderRadius.vertical(top: AppRadii.xl),
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            const SizedBox(height: 8),
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.history, color: AppColors.terra, size: 20),
                  const SizedBox(width: 8),
                  Text('KOT History · $tableDisplay',
                      style: AppTypography.sheetTitle),
                  const Spacer(),
                  Text('${tableOrders.length} orders',
                      style: AppTypography.caption),
                ],
              ),
            ),
            Divider(height: 1, color: context.palette.ink10),
            Expanded(
              child: tableOrders.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long,
                              color: context.palette.ink30, size: 48),
                          const SizedBox(height: 12),
                          const Text('No orders yet',
                              style: AppTypography.title),
                          const SizedBox(height: 4),
                          const Text('KOTs sent to this table will appear here',
                              style: AppTypography.caption),
                        ],
                      ),
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: const EdgeInsets.all(16),
                      itemCount: tableOrders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final order = tableOrders[i];
                        return _KotCard(
                            order: order,
                            index: tableOrders.length - i,
                            tableServerId: tableServerId);
                      },
                    ),
            ),
            Padding(
              padding:
                  EdgeInsets.fromLTRB(16, 8, 16, 16 + context.sheetBottomInset),
              child: LiquidPrimaryButton(
                label: 'Close',
                fullWidth: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Whether a KOT round can be shifted from the phone. The desk shifts rounds
/// between tables only, and never a billed item.
bool kotShiftOffered({
  required bool permitted,
  required bool editable,
  required bool hasRounds,
  required bool onRoom,
  required bool billed,
}) =>
    permitted && editable && hasRounds && !onRoom && !billed;

class _KotCard extends ConsumerWidget {
  final HistoryOrder order;
  final int index;
  final String tableServerId;
  const _KotCard({
    required this.order,
    required this.index,
    required this.tableServerId,
  });

  (Color, Color) _statusTints(BuildContext context) => switch (order.status) {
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

  String get _statusLabel => switch (order.status) {
        OrderStatus.sent => 'SENT',
        OrderStatus.modified => 'MODIFIED',
        OrderStatus.cancelled => 'CANCELLED',
        OrderStatus.paid => 'PAID',
      };

  bool get _isEditable =>
      order.status == OrderStatus.sent || order.status == OrderStatus.modified;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(flagsProvider);
    final canEdit = flags.kotEdit && _isEditable;

    final table = ref.watch(tablesProvider
        .select((ts) => ts.where((t) => t.serverId == tableServerId).firstOrNull));
    final room = ref.watch(roomsProvider
        .select((rs) => rs.where((r) => r.serverId == tableServerId).firstOrNull));
    final billCount = table?.activeOrderId == order.orderId
        ? table!.activeBillCount
        : room?.activeOrderId == order.orderId
            ? room!.activeBillCount
            : 0;
    final canShift = kotShiftOffered(
      permitted: flags.kotShift,
      editable: _isEditable,
      hasRounds: KotShiftSheet.hasShiftableRounds(order),
      onRoom: table == null && room != null,
      billed: billCount > 0,
    );
    final myId = ref.watch(operatorProvider)?.id;
    final isMine = order.createdBy != null && order.createdBy == myId;
    final (statusBg, statusFg) = _statusTints(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: context.palette.hairline),
        boxShadow: AppShadows.cardFor(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 32,
                decoration: BoxDecoration(
                  color: statusFg,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('KOT #$index',
                            style: AppTypography.bodyMd
                                .copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(_statusLabel,
                              style: AppTypography.micro.copyWith(
                                  color: statusFg, letterSpacing: 0.6)),
                        ),
                        if (isMine) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: context.palette.terraSoft,
                              borderRadius: const BorderRadius.all(AppRadii.pill),
                            ),
                            child: Text('YOU',
                                style: AppTypography.pill
                                    .copyWith(color: context.palette.onTerraSoft)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                        isMine || order.createdBy == null
                            ? '${order.time} · ${order.itemCount} items'
                            : '${order.createdBy} · ${order.time} · ${order.itemCount} items',
                        style: AppTypography.caption),
                  ],
                ),
              ),
              Text(formatRupeesCompact(order.total),
                  style: AppTypography.title
                      .copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          if (order.lines.isNotEmpty) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: context.palette.ink10),
            const SizedBox(height: 8),
            for (final line in order.lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    SizedBox(
                        width: 24,
                        child: Text('${line.qty}×',
                            style: AppTypography.caption
                                .copyWith(fontWeight: FontWeight.w600))),
                    Expanded(
                        child: Text(line.name,
                            style: AppTypography.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis)),
                    Text(formatRupeesCompact(line.price.times(line.qty)),
                        style: AppTypography.caption),
                  ],
                ),
              ),
          ],
          if (canEdit || canShift) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: context.palette.ink10),
            const SizedBox(height: 6),
            Row(
              children: [
                if (canEdit)
                  _KotCardAction(
                    icon: Icons.edit_note,
                    label: 'Edit KOT',
                    tint: context.palette.warnText,
                    onTap: () => KotEditSheet.show(context, order),
                  ),
                if (canEdit && canShift) const SizedBox(width: 16),
                if (canShift)
                  _KotCardAction(
                    icon: Icons.swap_horiz,
                    label: 'Shift KOT',
                    tint: context.palette.terraText,
                    onTap: () =>
                        KotShiftSheet.show(context, order, tableServerId),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _KotCardAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback onTap;

  const _KotCardAction({
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: tint),
          const SizedBox(width: 4),
          Text(label,
              style: AppTypography.caption
                  .copyWith(color: tint, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
