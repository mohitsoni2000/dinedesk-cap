import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/home_route.dart';
import '../data/providers.dart';
import '../motion/motion.dart';
import '../services/connection_bootstrap.dart';
import '../theme/tokens.dart';
import '../widgets/app_surface.dart';
import '../widgets/discover_pairing_sheet.dart';

class ConnectingScreen extends ConsumerStatefulWidget {
  const ConnectingScreen({super.key});
  @override
  ConsumerState<ConnectingScreen> createState() => _ConnectingScreenState();
}

class _ConnectingScreenState extends ConsumerState<ConnectingScreen>
    with SingleTickerProviderStateMixin {
  static const _stages = <String>[
    'Reaching the POS server',
    'Securing the session',
    'Loading restaurant data',
  ];

  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  Future<void> _cancelToScan() =>
      ref.read(connectionBootstrapProvider.notifier).cancelToScan();

  Future<void> _confirmCancelToScan() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: dialogContext.palette.elevated,
        title: const Text('Clear saved pairing?', style: AppTypography.title),
        content: const Text(
          'The desktop just is not reachable right now — your saved login is still valid. '
          'Clearing it means you will need to pair this phone again.',
          style: AppTypography.bodyMd,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep waiting'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Pair again',
              style: TextStyle(color: dialogContext.palette.dangerText),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _cancelToScan();
    }
  }

  void _retry() => ref.read(connectionBootstrapProvider.notifier).retry();

  /// The last confirmed session is inside the PIN grace window: the failure
  /// screen may offer "Continue offline" (the boot path tries it on its own,
  /// but a biometric the operator declined leaves them here).
  bool _offlineEligible = false;

  Future<void> _checkOfflineEligible() async {
    final eligible = await ref
        .read(connectionBootstrapProvider.notifier)
        .offlineResumeEligible();
    if (mounted && eligible != _offlineEligible) {
      setState(() => _offlineEligible = eligible);
    }
  }

  Future<void> _continueOffline() async {
    // On success the bootstrap publishes BootstrapOfflineResumed and the
    // listener below navigates.
    await ref.read(connectionBootstrapProvider.notifier).resumeOffline();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_checkOfflineEligible());
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<BootstrapOutcome>(connectionBootstrapProvider, (_, next) {
      if (!mounted) return;
      if (next is BootstrapResumed || next is BootstrapOfflineResumed) {
        goHome(context, ref);
      } else if (next is BootstrapNeedsAuth) {
        context.go('/auth');
      } else if (next is BootstrapNoPairing) {
        context.go('/scan');
      } else if (next is BootstrapFailed) {
        unawaited(_checkOfflineEligible());
      }
    });
    final outcome = ref.watch(connectionBootstrapProvider);

    final pairing = switch (outcome) {
      BootstrapConnecting(:final pairing) => pairing,
      BootstrapRediscovering(:final pairing) => pairing,
      _ => null,
    };
    final stage = outcome is BootstrapConnecting ? outcome.stage : 0;
    final errorMsg = outcome is BootstrapConnecting ? outcome.errorMsg : null;
    final failed =
        outcome is BootstrapFailed || outcome is BootstrapPairingRejected;
    final pairingRejected = outcome is BootstrapPairingRejected;

    final host = pairing?.host ?? '';
    final port = pairing?.port;
    final isDemo = pairing?.token == 'demo-token';

    return ColoredBox(
      color: context.palette.paper,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: AppSurface(
                borderRadius: const BorderRadius.all(AppRadii.lg),
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (!failed) _PulseRing(),
                          RotationTransition(
                            turns: failed
                                ? const AlwaysStoppedAnimation(0)
                                : _spin,
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: failed
                                    ? AppColors.terraDeep
                                    : AppColors.terra500,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                pairingRejected
                                    ? Icons.link_off_rounded
                                    : failed
                                        ? Icons.wifi_off_rounded
                                        : Icons.wifi_tethering,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (failed) ...[
                      Text(
                          pairingRejected
                              ? 'This device needs pairing again'
                              : "Can't reach the server",
                          style: AppTypography.displayMd,
                          textAlign: TextAlign.center),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: pairingRejected
                              ? const [
                                  _ChecklistItem(
                                      text:
                                          'The desk turned this device away — the pairing has expired, was revoked, or the account was switched off.'),
                                  _ChecklistItem(
                                      text:
                                          'Wi-Fi is not the problem. Retrying will not help.'),
                                  _ChecklistItem(
                                      text:
                                          'Scan a fresh QR or sign back in with your Phone / EMP ID.'),
                                ]
                              : const [
                                  _ChecklistItem(
                                      text:
                                          'Is this phone on the same Wi-Fi as the desktop?'),
                                  _ChecklistItem(
                                      text:
                                          'Is the Restro POS app running on the desktop?'),
                                  _ChecklistItem(
                                      text:
                                          'Check if the desktop IP changed or Wi-Fi switched networks.'),
                                ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (pairingRejected) ...[
                        SizedBox(
                          width: double.infinity,
                          child: _CardButton(
                            label: 'Pair with Phone / EMP ID',
                            filled: true,
                            onTap: () =>
                                unawaited(DiscoverPairingSheet.show(context)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: _CardButton(
                            label: 'Scan new QR',
                            filled: false,
                            onTap: _cancelToScan,
                          ),
                        ),
                      ] else
                        Row(
                          children: [
                            Expanded(
                              child: _CardButton(
                                label: 'Scan new QR',
                                filled: false,
                                onTap: () => unawaited(_confirmCancelToScan()),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _CardButton(
                                label: 'Try again',
                                filled: true,
                                onTap: _retry,
                              ),
                            ),
                          ],
                        ),
                      if (failed && !pairingRejected && _offlineEligible) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: _CardButton(
                            label: 'Continue offline',
                            filled: false,
                            onTap: () => unawaited(_continueOffline()),
                          ),
                        ),
                      ],
                    ] else ...[
                      Text('CONNECTING TO',
                          style: AppTypography.micro
                              .copyWith(color: context.palette.ink50)),
                      const SizedBox(height: 4),
                      Text(
                        host.isEmpty ? '—' : (isDemo ? 'Demo Kitchen' : host),
                        style: AppTypography.tableName,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isDemo
                            ? 'Local sandbox · no server needed'
                            : 'Port ${port ?? '—'} · Restro POS',
                        style: context.palette.caption,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 8),
                        Text(errorMsg,
                            style: AppTypography.caption
                                .copyWith(color: context.palette.warnText),
                            textAlign: TextAlign.center),
                      ],
                      const SizedBox(height: 20),
                      Column(
                        children: [
                          for (int i = 0; i < _stages.length; i++) ...[
                            _StageRow(
                              label: _stages[i],
                              done: i < stage,
                              active: i == stage,
                            ),
                            if (i < _stages.length - 1)
                              const SizedBox(height: 6),
                          ],
                        ],
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: _CardButton(
                          label: 'Cancel',
                          filled: false,
                          onTap: _cancelToScan,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChecklistItem extends StatelessWidget {
  final String text;
  const _ChecklistItem({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ',
              style: AppTypography.caption.copyWith(color: AppColors.terra)),
          Expanded(
            child: Text(text,
                style: AppTypography.caption
                    .copyWith(color: context.palette.ink70)),
          ),
        ],
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  final String label;
  final bool filled;
  final VoidCallback onTap;
  const _CardButton(
      {required this.label, required this.filled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AppTouchTargets.minimum,
        ),
        padding: const EdgeInsets.symmetric(vertical: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? context.palette.ink : Colors.transparent,
          borderRadius: const BorderRadius.all(AppRadii.md),
          border: filled ? null : Border.all(color: context.palette.hairline),
        ),
        child: Text(
          label,
          style: AppTypography.bodyMd.copyWith(
            color: filled ? context.palette.onInk : context.palette.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _PulseRing extends StatefulWidget {
  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat();
  late final Animation<double> _curved =
      CurvedAnimation(parent: _c, curve: Curves.easeOut);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curved,
      builder: (_, __) {
        final t = _curved.value;
        return Container(
          width: 96 * (0.6 + t * 0.4),
          height: 96 * (0.6 + t * 0.4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.terra400
                  .withValues(alpha: (1 - t).clamp(0, 1) * 0.6),
              width: 2,
            ),
          ),
        );
      },
    );
  }
}

class _StageRow extends StatelessWidget {
  final String label;
  final bool done;
  final bool active;
  const _StageRow(
      {required this.label, required this.done, required this.active});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done
                ? AppColors.success
                : active
                    ? context.palette.terraSoft
                    : context.palette.ink05,
          ),
          child: done
              ? const Icon(Icons.check, size: 12, color: Colors.white)
              : active
                  ? const Center(
                      child: SizedBox(
                        width: 8,
                        height: 8,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: AppColors.terra,
                        ),
                      ),
                    )
                  : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: AppTypography.bodyMd.copyWith(
              color: done ? context.palette.ink70 : context.palette.ink,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
