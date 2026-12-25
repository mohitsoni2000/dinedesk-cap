import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../services/offline_guard.dart';
import '../theme/tokens.dart';
import 'app_input_box.dart';
import 'app_surface.dart';
import 'dynamic_toast.dart';
import 'liquid_chrome.dart';
import 'sheet_handle.dart';

class _RedeemSlab {
  final String id;
  final int pointsRequired;
  final double discountValue;
  final String? label;

  const _RedeemSlab({
    required this.id,
    required this.pointsRequired,
    required this.discountValue,
    this.label,
  });

  factory _RedeemSlab.fromMap(Map<String, dynamic> m) => _RedeemSlab(
        id: m['id']?.toString() ?? '',
        pointsRequired: (m['pointsRequired'] as num?)?.toInt() ?? 0,
        discountValue: (m['discountValue'] as num?)?.toDouble() ?? 0,
        label: m['label']?.toString().trim().isNotEmpty == true
            ? m['label']!.toString().trim()
            : null,
      );
}

class RedeemPointsSheet {
  static Future<bool> show(
    BuildContext context, {
    required String orderId,
    required String customerId,
    String? customerName,
  }) async {
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => _RedeemPointsSheet(
        orderId: orderId,
        customerId: customerId,
        customerName: customerName,
      ),
    );
    return res == true;
  }
}

class _RedeemPointsSheet extends ConsumerStatefulWidget {
  final String orderId;
  final String customerId;
  final String? customerName;

  const _RedeemPointsSheet({
    required this.orderId,
    required this.customerId,
    this.customerName,
  });

  @override
  ConsumerState<_RedeemPointsSheet> createState() => _RedeemPointsSheetState();
}

class _RedeemPointsSheetState extends ConsumerState<_RedeemPointsSheet> {
  final TextEditingController _pointsCtrl = TextEditingController();
  bool _loading = true;
  bool _submitting = false;
  bool _programEnabled = true;
  int _balance = 0;
  int _minPoints = 0;
  double _ratePerPoint = 1;
  double _maxPercent = 50;
  List<_RedeemSlab> _slabs = const <_RedeemSlab>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBalance();
  }

  @override
  void dispose() {
    _pointsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBalance() async {
    final resp = await ref.read(socketServiceProvider).emitAck(
          'points:balance',
          {'customer_id': widget.customerId},
          timeout: const Duration(seconds: 6),
        );
    if (!mounted) return;
    if (resp['kind'] == 'error') {
      setState(() {
        _loading = false;
        _error = resp['message']?.toString() ?? 'Could not load points balance';
      });
      return;
    }
    final rawSlabs = resp['redeem_slabs'];
    final parsedSlabs = <_RedeemSlab>[];
    if (rawSlabs is List) {
      for (final item in rawSlabs) {
        if (item is Map) {
          final slab = _RedeemSlab.fromMap(Map<String, dynamic>.from(item));
          if (slab.id.isNotEmpty &&
              slab.pointsRequired > 0 &&
              slab.discountValue > 0) {
            parsedSlabs.add(slab);
          }
        }
      }
    }
    setState(() {
      _loading = false;
      _programEnabled = resp['enabled'] != false;
      _balance = (resp['total'] as num?)?.toInt() ?? 0;
      _minPoints = (resp['minimum_points_to_redeem'] as num?)?.toInt() ?? 0;
      _ratePerPoint = (resp['redeem_rate_per_point'] as num?)?.toDouble() ?? 1;
      _maxPercent = (resp['maximum_percent_of_bill'] as num?)?.toDouble() ?? 50;
      _slabs = parsedSlabs;
    });
  }

  int get _enteredPoints => int.tryParse(_pointsCtrl.text.trim()) ?? 0;

  double get _previewAmount => _enteredPoints * _ratePerPoint;

  Future<void> _redeem({required int points, String? slabId}) async {
    if (_submitting || _loading) return;
    if (!requireDesk(context, ref)) return;
    if (slabId == null) {
      if (points <= 0) {
        setState(() => _error = 'Enter points to redeem');
        return;
      }
      if (points < _minPoints) {
        setState(() => _error = 'Minimum $_minPoints points required');
        return;
      }
    }
    if (points > _balance) {
      setState(() => _error = 'Only $_balance points available');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    unawaited(HapticFeedback.mediumImpact());

    final resp = await ref.read(socketServiceProvider).emitAckIdempotent(
      'points:redeem',
      {
        'order_id': widget.orderId,
        'customer_id': widget.customerId,
        'points': points,
        if (slabId != null) 'redeem_slab_id': slabId,
      },
    );
    if (!mounted) return;
    if (resp['kind'] == 'error') {
      setState(() {
        _submitting = false;
        _error = resp['message']?.toString() ?? 'Could not redeem points';
      });
      return;
    }
    ref
        .read(syncServiceProvider)
        .applyOrderAck(resp, includeHistory: true);
    DynamicToast.show(context,
        message: 'Points redeemed (no OTP)', kind: ToastKind.success);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: AppSurface(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              8,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(child: SheetHandle()),
                const SizedBox(height: 12),
                Text(
                  'Redeem Loyalty Points',
                  style: AppTypography.sheetTitle.copyWith(color: palette.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.customerName?.isNotEmpty == true
                      ? '${widget.customerName} · No OTP required'
                      : 'No OTP required',
                  style: AppTypography.caption.copyWith(color: palette.ink50),
                ),
                const SizedBox(height: 14),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (!_programEnabled)
                  Text(
                    'Loyalty program is currently disabled on Desk.',
                    style: AppTypography.bodyMd
                        .copyWith(color: palette.dangerText),
                  )
                else ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.hairline),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.stars_rounded,
                            color: palette.terraText, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Available: $_balance pts',
                            style: AppTypography.bodyMd.copyWith(
                              color: palette.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '1 pt = ₹${_ratePerPoint.toStringAsFixed(_ratePerPoint == _ratePerPoint.roundToDouble() ? 0 : 2)} · Max ${_maxPercent.toStringAsFixed(0)}%',
                          style: AppTypography.micro
                              .copyWith(color: palette.ink50),
                        ),
                      ],
                    ),
                  ),
                  if (_slabs.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Quick Milestone Offers',
                      style: AppTypography.caption.copyWith(
                        color: palette.ink70,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _slabs.map((slab) {
                        final eligible = _balance >= slab.pointsRequired;
                        final label =
                            '${slab.label != null ? '${slab.label} · ' : ''}${slab.pointsRequired} pts → ₹${slab.discountValue.toStringAsFixed(0)} off';
                        return OutlinedButton(
                          onPressed: (!eligible || _submitting)
                              ? null
                              : () => _redeem(
                                    points: slab.pointsRequired,
                                    slabId: slab.id,
                                  ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: eligible
                                  ? palette.terraBorder
                                  : palette.hairline,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: Text(label),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 14),
                  AppInputBox(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: TextField(
                      controller: _pointsCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: _minPoints > 0
                            ? 'Points to redeem (min $_minPoints)'
                            : 'Points to redeem',
                        icon: Icon(Icons.redeem_outlined,
                            color: palette.ink50, size: 20),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_enteredPoints > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      '≈ ₹${_previewAmount.toStringAsFixed(2)} discount',
                      style: AppTypography.caption
                          .copyWith(color: palette.successText),
                    ),
                  ],
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: AppTypography.caption
                        .copyWith(color: palette.dangerText),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: LiquidSecondaryButton(
                        label: 'Cancel',
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LiquidPrimaryButton(
                        label: _submitting ? 'Redeeming...' : 'Redeem',
                        onPressed: (_loading ||
                                _submitting ||
                                !_programEnabled ||
                                _enteredPoints <= 0)
                            ? null
                            : () => _redeem(points: _enteredPoints),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
