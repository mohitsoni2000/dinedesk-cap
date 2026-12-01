import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/home_route.dart';
import '../data/order_target.dart';
import '../data/providers.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../widgets/liquid_chrome.dart';
import '../widgets/animated_check_draw.dart';
import '../widgets/confetti_burst.dart';
import '../widgets/token_badge.dart';

class OrderSuccessScreen extends ConsumerStatefulWidget {
  final String tableId;
  final bool isRoom;
  const OrderSuccessScreen(
      {super.key, required this.tableId, this.isRoom = false});
  @override
  ConsumerState<OrderSuccessScreen> createState() => _OrderSuccessScreenState();
}

class _OrderSuccessScreenState extends ConsumerState<OrderSuccessScreen> {
  bool _showText = false;
  Timer? _autoNav;
  String? _tableDisplayName;

  static const int _autoNavSeconds = 4;
  int _countdown = _autoNavSeconds;

  /// Back to the tab the order began from (Tables), never blindly home: on a
  /// QSR desk home is the Counter, and a waiter serving tables must not be
  /// bounced there.
  String get _origin => (widget.isRoom
          ? OrderTarget.room(widget.tableId)
          : OrderTarget.table(widget.tableId))
      .originRoute;

  void _back() => context.go(_origin);

  @override
  void initState() {
    super.initState();
    ref.read(feedbackServiceProvider).fire(const FeedbackSuccess());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final display = widget.isRoom
          ? ref
              .read(roomsProvider)
              .where((r) => r.serverId == widget.tableId)
              .map((r) => r.id)
              .firstOrNull
          : ref
              .read(tablesProvider)
              .where((t) => t.serverId == widget.tableId)
              .map((t) => t.id)
              .firstOrNull;
      if (mounted) setState(() => _tableDisplayName = display);
    });
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _showText = true);
    });
    _startAutoNav();
  }

  void _startAutoNav() {
    setState(() => _countdown = _autoNavSeconds);
    _autoNav?.cancel();
    _autoNav = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_countdown > 1) {
          _countdown--;
        } else {
          timer.cancel();
          _back();
        }
      });
    });
  }

  @override
  void dispose() {
    _autoNav?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _autoNav?.cancel();
        _back();
      },
      child: DragToDismiss.gesture(
        onDismiss: () {
          if (mounted) _back();
        },
        child: ColoredBox(
        color: context.palette.paper,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              const Positioned.fill(child: ConfettiBurst(count: 90)),
              SafeArea(
                child: Column(
                  children: [
                    const Spacer(),
                    const GravityDrop(
                      dropHeight: 110,
                      child: Hero(
                        tag: HeroTags.kotBadge,
                        child: AnimatedCheckDraw(size: 132),
                      ),
                    ),
                    const SizedBox(height: 28),
                    SpringBuilder(
                      from: 0.0,
                      to: _showText ? 1.0 : 0.0,
                      spring: RestroSprings.soft,
                      builder: (BuildContext _, double t, Widget? child) {
                        return Opacity(
                          opacity: t.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, 20.0 * (1.0 - t)),
                            child: child,
                          ),
                        );
                      },
                      child: Column(children: [
                        Text('Sent to Kitchen',
                            style: AppTypography.displayMd
                                .copyWith(color: context.palette.ink)),
                        const SizedBox(height: 24),
                        // A takeaway with a token (desk with tokens on): the
                        // guest is called by it, so it comes first.
                        if (ref.watch(lastTokenProvider) case final token?) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 32, vertical: 12),
                            decoration: BoxDecoration(
                              color: context.palette.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: context.palette.terraBorder,
                                  width: 1.5),
                            ),
                            child: Column(children: [
                              Text('TOKEN',
                                  style: TextStyle(
                                    fontFamily: AppTypography.inter,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 2.5,
                                    color: context.palette.terraText,
                                  )),
                              const SizedBox(height: 4),
                              TokenNumber(label: token.label, fontSize: 72),
                            ]),
                          ),
                          const SizedBox(height: 16),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 32, vertical: 16),
                          decoration: BoxDecoration(
                            color: context.palette.warnBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: context.palette.warnText
                                    .withValues(alpha: 0.35),
                                width: 1.5),
                          ),
                          child: Column(
                            children: [
                              Text('KOT NUMBER',
                                  style: TextStyle(
                                    fontFamily: AppTypography.inter,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 2.5,
                                    color: context.palette.warnText,
                                  )),
                              const SizedBox(height: 8),
                              KineticKotNumber(
                                number: int.tryParse(
                                        (ref.watch(lastKotIdProvider) ?? '')
                                            .replaceAll(
                                                RegExp(r'[^0-9]'), '')) ??
                                    0,
                                fontSize: 64,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                                '${widget.isRoom ? 'Room' : 'Table'} ${_tableDisplayName ?? widget.tableId}',
                                style: context.palette.caption),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Printing on admin desktop',
                            style: AppTypography.micro.copyWith(
                              letterSpacing: 1.4,
                              color: context.palette.successText,
                            )),
                      ]),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: SpringBuilder(
                        from: 0.0,
                        to: _showText ? 1.0 : 0.0,
                        spring: RestroSprings.soft,
                        builder: (BuildContext _, double t, Widget? child) {
                          return Opacity(
                            opacity: t.clamp(0.0, 1.0),
                            child: child,
                          );
                        },
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () {
                                  _autoNav?.cancel();
                                  _back();
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: context.palette.warnText,
                                  side: BorderSide(
                                      color: context.palette.warnText,
                                      width: 1.5),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                ),
                                child: const Text(
                                  "I've noted the KOT",
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.3),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            LiquidPrimaryButton(
                              label: 'Back to ${homeLabelFor(_origin)} '
                                  '($_countdown)',
                              fullWidth: true,
                              onPressed: () {
                                _autoNav?.cancel();
                                _back();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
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
