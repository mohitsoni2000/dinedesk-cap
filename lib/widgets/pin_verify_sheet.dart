import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../services/biometric_service.dart';
import '../theme/tokens.dart';
import 'app_surface.dart';
import 'pin_pad.dart';
import 'sheet_handle.dart';

class PinVerifySheet {
  static Future<bool?> show(BuildContext context, {required String action}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (_) => _PinVerifySheet(action: action),
    );
  }
}

class _PinVerifySheet extends ConsumerStatefulWidget {
  final String action;
  const _PinVerifySheet({required this.action});
  @override
  ConsumerState<_PinVerifySheet> createState() => _PinVerifySheetState();
}

class _PinVerifySheetState extends ConsumerState<_PinVerifySheet> {
  final List<String> _pin = [];
  String? _error;
  bool _submitting = false;
  bool _bioAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkBio();
  }

  Future<void> _checkBio() async {
    final bio = ref.read(biometricServiceProvider);
    final available = await bio.canUse() && await bio.isEnabled();
    if (!mounted) return;
    setState(() => _bioAvailable = available);
    if (available) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  Future<void> _tryBiometric() async {
    if (_submitting) return;
    final bio = ref.read(biometricServiceProvider);
    final pin = await bio.unlock(reason: 'Verify to $_actionLabel');
    if (pin == null || pin.isEmpty || !mounted) return;
    _submitPin(pin);
  }

  static const _actionLabels = {
    'kot': 'Send KOT',
    'cancel_order': 'Cancel Order',
    'generate_bill': 'Generate Bill',
    'payment': 'Accept Payment',
    'kot_edit': 'Edit KOT',
    'kot_shift': 'Shift KOT Round',
    'quick_settle': 'Quick Settle',
    'hold': 'Hold Order',
    'table_shift': 'Shift Table',
    'table_merge': 'Merge Tables',
    'kot_reprint': 'Reprint KOT',
    'bill_reprint': 'Reprint Bill',
    'rename_table': 'Rename Table',
    'resync': 'Resume Session',
  };

  String get _actionLabel => _actionLabels[widget.action] ?? widget.action;

  void _press(String key) {
    if (_submitting) return;
    setState(() {
      _error = null;
      if (_pin.length < 4) {
        _pin.add(key);
      }
    });
    if (_pin.length == 4) {
      Future.delayed(const Duration(milliseconds: 180), _verify);
    }
  }

  void _delete() {
    if (_submitting) return;
    setState(() {
      _error = null;
      if (_pin.isNotEmpty) _pin.removeLast();
    });
  }

  void _verify() {
    if (_pin.length < 4) return;
    _submitPin(_pin.join());
  }

  void _submitPin(String pin) {
    setState(() {
      _submitting = true;
      _error = null;
    });
    HapticFeedback.mediumImpact();

    // A pure re-auth check — the bundled sync in the reply is not applied
    // here (the 'resync' caller re-requests it once this pops true). Routed
    // through verifyPin anyway rather than a bare emit: it carries the cached
    // menu_version, so the desk leaves the ~277KB menu out of a reply nobody
    // reads, and it gets the sync-sized ack timeout. The plain 4s emit timeout
    // this used to run on was too short for the full initial-sync reply on a
    // slow LAN — and an ack timeout marks the whole socket dead.
    unawaited(ref.read(syncServiceProvider).verifyPin(pin).then((response) {
      if (!mounted) return;
      if (response['kind'] == 'success') {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _submitting = false;
          _error = response['message']?.toString() ?? 'Invalid PIN';
          _pin.clear();
        });
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = context.sheetBottomInset;
    final operatorName = ref.watch(operatorProvider)?.name.trim();

    return AppSurface(
      borderRadius: const BorderRadius.vertical(top: AppRadii.xl),
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Center(
              child: SheetHandle(),
            ),
            const SizedBox(height: 16),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: context.palette.terraSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.lock_outline,
                  color: context.palette.onTerraSoft, size: 24),
            ),
            const SizedBox(height: 12),
            const Text('Verify PIN', style: AppTypography.sheetTitle),
            const SizedBox(height: 4),
            Text(
              'Enter your PIN to $_actionLabel',
              style: AppTypography.caption,
              textAlign: TextAlign.center,
            ),
            if (operatorName != null && operatorName.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: context.palette.terraSoft,
                  borderRadius: const BorderRadius.all(AppRadii.pill),
                  border: Border.all(color: context.palette.terraBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 14,
                      color: context.palette.onTerraSoft,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      operatorName,
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w700,
                        color: context.palette.onTerraSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (i) {
                final filled = i < _pin.length;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? AppColors.terra : Colors.transparent,
                    border: Border.all(
                      color: filled ? AppColors.terra : context.palette.ink30,
                      width: 1.5,
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 6),
            Text('4-digit PIN',
                style: AppTypography.micro.copyWith(letterSpacing: 1.4)),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: AppTypography.caption
                      .copyWith(color: context.palette.dangerText)),
            ],
            if (_bioAvailable) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _submitting ? null : _tryBiometric,
                icon: Icon(Icons.fingerprint_rounded,
                    size: 18, color: context.palette.terraText),
                label: Text(
                  'Use Fingerprint',
                  style: AppTypography.caption.copyWith(
                    color: context.palette.terraText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              ),
            ],
            const SizedBox(height: 12),
            PinPad(
              onKeyPress: _press,
              onForgot: () => showForgotPinDialog(context),
              onDelete: _delete,
              onBiometric: _bioAvailable ? _tryBiometric : null,
              enabled: !_submitting,
              rowVerticalPadding: 5,
              keyVerticalPadding: 16,
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => Navigator.of(context).pop(false),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Cancel',
                    style: AppTypography.bodyMd
                        .copyWith(color: context.palette.ink70)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
