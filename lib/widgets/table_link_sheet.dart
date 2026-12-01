import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../services/offline_guard.dart';
import '../services/pin_guard.dart';
import '../theme/tokens.dart';
import 'app_surface.dart';
import 'dynamic_toast.dart';
import 'liquid_chrome.dart';
import 'sheet_handle.dart';

class TableLinkSheet extends ConsumerStatefulWidget {
  final RestaurantTable origin;
  const TableLinkSheet({super.key, required this.origin});

  @override
  ConsumerState<TableLinkSheet> createState() => _TableLinkSheetState();

  static Future<void> show(BuildContext context, RestaurantTable origin) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => TableLinkSheet(origin: origin),
    );
  }
}

class _TableLinkSheetState extends ConsumerState<TableLinkSheet> {
  String? _pickedServerId;
  bool _submitting = false;

  String? _currentGroupId(Map<String, List<String>> groups) {
    for (final entry in groups.entries) {
      if (entry.value.contains(widget.origin.serverId)) return entry.key;
    }
    return null;
  }

  Future<void> _link() async {
    final picked = _pickedServerId;
    if (picked == null || _submitting) return;

    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'table_shift');
    if (!pinOk || !mounted) return;

    setState(() => _submitting = true);
    unawaited(HapticFeedback.heavyImpact());

    final response = await ref.read(socketServiceProvider).emitAckIdempotent(
      'table:link',
      {
        'table_a_id': widget.origin.serverId,
        'table_b_id': picked,
      },
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (response['kind'] == 'error') {
      DynamicToast.show(context,
          message: response['message']?.toString() ?? 'Link failed',
          kind: ToastKind.error);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _unlink() async {
    if (_submitting) return;

    if (!requireDesk(context, ref)) return;
    final pinOk = await requirePinIfNeeded(context, ref, 'table_shift');
    if (!pinOk || !mounted) return;

    setState(() => _submitting = true);
    unawaited(HapticFeedback.heavyImpact());

    final response = await ref.read(socketServiceProvider).emitAckIdempotent(
      'table:unlink',
      {'table_id': widget.origin.serverId},
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (response['kind'] == 'error') {
      DynamicToast.show(context,
          message: response['message']?.toString() ?? 'Unlink failed',
          kind: ToastKind.error);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tables = ref.watch(tablesProvider);
    final linkGroups = ref.watch(linkGroupsProvider);
    final currentGroupId = _currentGroupId(linkGroups);
    final isLinked = currentGroupId != null;

    final linkedPeerIds = isLinked
        ? (linkGroups[currentGroupId] ?? [])
            .where((id) => id != widget.origin.serverId)
            .toList()
        : <String>[];
    final linkedPeers =
        tables.where((t) => linkedPeerIds.contains(t.serverId)).toList();

    final candidates = tables
        .where((t) =>
            t.serverId != widget.origin.serverId &&
            (t.state == TableState.mine || t.state == TableState.other) &&
            !linkedPeerIds.contains(t.serverId))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      minChildSize: 0.5,
      expand: false,
      builder: (_, scroll) => AppSurface(
        borderRadius: const BorderRadius.vertical(top: AppRadii.xl),
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            const SizedBox(height: 8),
            const SheetHandle(),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Link ${widget.origin.id}',
                            style: AppTypography.sheetTitle),
                        const SizedBox(height: 2),
                        Text(
                          isLinked
                              ? 'Linked with ${linkedPeers.map((t) => t.id).join(", ")}'
                              : 'Connect to another occupied table',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  if (isLinked)
                    LiquidPill(
                      tint: context.palette.infoBg,
                      child: Text('Linked',
                          style: TextStyle(color: context.palette.infoText)),
                    )
                  else if (_pickedServerId != null)
                    LiquidPill(
                      tint: context.palette.successBg,
                      child: Text('Selected',
                          style: TextStyle(color: context.palette.successText)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: context.palette.hairline),
            if (isLinked && linkedPeers.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, 12, AppSpacing.lg, 0),
                child: Row(
                  children: [
                    Icon(Icons.link,
                        size: 14, color: context.palette.infoText),
                    const SizedBox(width: 6),
                    Text('Currently linked',
                        style: AppTypography.caption
                            .copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              for (final peer in linkedPeers)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg, 0, AppSpacing.lg, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: context.palette.infoBg,
                      borderRadius: const BorderRadius.all(AppRadii.md),
                      border: Border.all(
                          color: context.palette.infoText
                              .withValues(alpha: 0.28)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: context.palette.infoText
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.table_restaurant_outlined,
                              size: 16, color: context.palette.infoText),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(peer.id,
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.w600,
                                  )),
                              Text('${peer.seats} seats · ${peer.floor}',
                                  style: AppTypography.caption),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Divider(height: 1, color: context.palette.hairline),
            ],
            Expanded(
              child: candidates.isEmpty && !isLinked
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No occupied tables available to link.',
                            style: AppTypography.caption,
                            textAlign: TextAlign.center),
                      ),
                    )
                  : candidates.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('No more tables to link.',
                                style: AppTypography.caption,
                                textAlign: TextAlign.center),
                          ),
                        )
                      : ListView.separated(
                          controller: scroll,
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg, vertical: 8),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemCount: candidates.length,
                          itemBuilder: (_, i) {
                            final t = candidates[i];
                            final on = _pickedServerId == t.serverId;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() =>
                                    _pickedServerId = on ? null : t.serverId);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                                decoration: BoxDecoration(
                                  color: on
                                      ? context.palette.terraSoft
                                      : palette.surface,
                                  borderRadius:
                                      const BorderRadius.all(AppRadii.md),
                                  border: Border.all(
                                      color: on
                                          ? AppColors.terra
                                          : context.palette.hairline,
                                      width: on ? 1.5 : 1),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: (on
                                                ? AppColors.terra
                                                : palette.infoText)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                          Icons.table_restaurant_outlined,
                                          size: 18,
                                          color: on
                                              ? palette.onTerraSoft
                                              : palette.infoText),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(t.id,
                                              style:
                                                  AppTypography.bodyMd.copyWith(
                                                color: on
                                                    ? palette.onTerraSoft
                                                    : palette.ink,
                                                fontWeight: FontWeight.w600,
                                              )),
                                          Text('${t.seats} seats · ${t.floor}',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                color: on
                                                    ? palette.onTerraSoft
                                                    : palette.ink70,
                                              )),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      on
                                          ? Icons.check_circle
                                          : Icons.radio_button_unchecked,
                                      color:
                                          on ? AppColors.terra : palette.ink30,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg + context.sheetBottomInset,
              ),
              child: isLinked
                  ? Row(
                      children: [
                        Expanded(
                          child: LiquidSecondaryButton(
                            label: 'Cancel',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LiquidPrimaryButton(
                            label: _submitting ? 'Unlinking…' : 'Unlink',
                            fullWidth: true,
                            leadingIcon: Icons.link_off,
                            onPressed: _submitting ? null : _unlink,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: LiquidSecondaryButton(
                            label: 'Cancel',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LiquidPrimaryButton(
                            label: _submitting ? 'Linking…' : 'Link Tables',
                            fullWidth: true,
                            leadingIcon: Icons.link,
                            onPressed: (_pickedServerId == null || _submitting)
                                ? null
                                : _link,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
