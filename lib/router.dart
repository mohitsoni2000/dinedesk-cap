import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/home_route.dart';
import 'data/providers.dart';
import 'screens/splash_screen.dart';
import 'screens/qr_scan_screen.dart';
import 'screens/qr_camera_scan_screen.dart';
import 'screens/connecting_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/tables_screen.dart';
import 'screens/rooms_screen.dart';
import 'screens/counter_checkout_screen.dart';
import 'screens/counter_screen.dart';
import 'screens/gate_scan_screen.dart';
import 'screens/gate_screen.dart';
import 'screens/order_builder_screen.dart';
import 'screens/order_review_screen.dart';
import 'screens/order_success_screen.dart';
import 'screens/order_detail_screen.dart';
import 'screens/printer_settings_screen.dart';
import 'screens/history_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/ticket_issue_result_screen.dart';
import 'screens/ticket_issue_screen.dart';
import 'screens/ticket_recent_screen.dart';
import 'screens/token_result_screen.dart';
import 'screens/change_pin_screen.dart';
import 'screens/disconnected_screen.dart';
import 'screens/recovery_login_screen.dart';
import 'screens/force_disconnected_screen.dart';
import 'services/connection_bootstrap.dart';
import 'theme/tokens.dart';
import 'widgets/connection_banner.dart';
import 'widgets/page_transitions.dart';
import 'widgets/ready_orders_banner.dart';
import 'widgets/rejected_kots_banner.dart';
import 'widgets/root_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(isAuthenticatedProvider, (_, __) => notifyListeners());
    ref.listen(forceDisconnectedProvider, (_, __) => notifyListeners());
    // Only the edge into / out of "the desk refused this device" matters to
    // routing; every other bootstrap change (connecting, resumed…) must not
    // re-run the redirect.
    ref.listen<bool>(
      connectionBootstrapProvider.select((o) => o is BootstrapPairingRejected),
      (_, __) => notifyListeners(),
    );
    // QSR mode on/off opens and closes the Counter (Tables stay open: QSR
    // is hybrid); gate rights open and close the Gate. Re-run the guard on
    // those edges only.
    ref.listen<bool>(
        qsrConfigProvider.select((q) => q.isQsr), (_, __) => notifyListeners());
    ref.listen<bool>(
        flagsProvider.select((f) => f.hasGate), (_, __) => notifyListeners());
    // Also starts the start-screen restore now, at boot, so the stored choice
    // is in place before the first "go home".
    ref.listen<String>(homeRouteProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authed = ref.read(isAuthenticatedProvider);
      final forceDisconnected = ref.read(forceDisconnectedProvider);
      final loc = state.matchedLocation;
      const authFlow = ['/splash', '/scan', '/connecting', '/auth'];
      final onAuthFlow = authFlow.any((p) => loc.startsWith(p));
      final onDisconnect =
          loc == '/disconnected' || loc == '/force-disconnected';
      if (forceDisconnected && loc != '/force-disconnected') {
        return '/force-disconnected';
      }
      // The one connection state that ends in a screen of its own: the desk has
      // refused this device's token repeatedly. Anything weaker (a dropped or
      // slow link) is only ever a banner — see ConnectionBanner.
      final pairingRejected =
          ref.read(connectionBootstrapProvider) is BootstrapPairingRejected;
      if (pairingRejected &&
          !onAuthFlow &&
          !onDisconnect &&
          !loc.startsWith('/recovery-login')) {
        return '/disconnected';
      }
      final closed = routeGuard(
        location: loc,
        flags: ref.read(flagsProvider),
        qsr: ref.read(qsrConfigProvider),
        pref: ref.read(startScreenProvider),
      );
      if (closed != null) return closed;
      if (!authed && !onAuthFlow && !onDisconnect) return '/auth';
      if (authed && onAuthFlow) return ref.read(homeRouteProvider);
      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: context.palette.paper,
      body: Center(
        child: Text(
          'Page not found',
          style: AppTypography.title.copyWith(color: context.palette.ink70),
        ),
      ),
    ),
    routes: [
      GoRoute(
          path: '/splash',
          pageBuilder: (_, s) =>
              liquidPage(key: s.pageKey, child: const SplashScreen())),
      GoRoute(
          path: '/scan',
          pageBuilder: (_, s) =>
              liquidPage(key: s.pageKey, child: const QrScanScreen()),
          routes: [
            GoRoute(
              path: 'camera',
              pageBuilder: (_, s) =>
                  liquidPage(key: s.pageKey, child: const QrCameraScanScreen()),
            ),
          ]),
      GoRoute(
          path: '/connecting',
          pageBuilder: (_, s) =>
              liquidPage(key: s.pageKey, child: const ConnectingScreen())),
      GoRoute(
          path: '/auth',
          pageBuilder: (_, s) =>
              liquidPage(key: s.pageKey, child: const AuthScreen())),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => Material(
          type: MaterialType.transparency,
          child: ColoredBox(
            color: context.palette.paper,
            child: SizedBox.expand(
              child: ConnectionBanner(
                child: ReadyOrdersBanner(
                  child: RejectedKotsBanner(
                    child: RootShell(navigationShell: navigationShell),
                  ),
                ),
              ),
            ),
          ),
        ),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/tables', builder: (_, __) => const TablesScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/rooms', builder: (_, __) => const RoomsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/history', builder: (_, __) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/profile', builder: (_, __) => const ProfileScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/settings', builder: (_, __) => const SettingsScreen()),
          ]),
          // Appended, never inserted: RootShell addresses branches by index
          // (ShellBranch), so existing indices must not move.
          StatefulShellBranch(routes: [
            GoRoute(path: '/gate', builder: (_, __) => const GateScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/counter', builder: (_, __) => const CounterScreen()),
          ]),
        ],
      ),
      // The counter's order flow, outside the shell like a table's. The
      // guard keeps '/counter…' to QSR mode.
      GoRoute(
          path: '/counter/order',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child:
                  const ConnectionBanner(child: OrderBuilderScreen.counter()))),
      GoRoute(
          path: '/counter/order/checkout',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: const ConnectionBanner(child: CounterCheckoutScreen()))),
      GoRoute(
          path: '/counter/order/token',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: const ConnectionBanner(child: TokenResultScreen()))),
      // The gate's flows, outside the shell like the counter's. The guard
      // keeps '/gate…' to users with gate rights.
      GoRoute(
          path: '/gate/issue',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: const ConnectionBanner(child: TicketIssueScreen()))),
      GoRoute(
          path: '/gate/issue/result',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: const ConnectionBanner(child: TicketIssueResultScreen()))),
      GoRoute(
          path: '/gate/scan',
          pageBuilder: (_, s) =>
              liquidPage(key: s.pageKey, child: const GateScanScreen())),
      GoRoute(
          path: '/gate/recent',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: const ConnectionBanner(child: TicketRecentScreen()))),
      GoRoute(
          path: '/order/:tableId',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: ConnectionBanner(
                  child: OrderBuilderScreen(
                      tableId: s.pathParameters['tableId']!)))),
      GoRoute(
          path: '/order/:tableId/review',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: ConnectionBanner(
                  child: OrderReviewScreen(
                      tableId: s.pathParameters['tableId']!,
                      autoSend: s.extra == true)))),
      GoRoute(
          path: '/order/:tableId/success',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: ConnectionBanner(
                  child: OrderSuccessScreen(
                      tableId: s.pathParameters['tableId']!)))),
      GoRoute(
          path: '/order/room/:roomId',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: ConnectionBanner(
                  child: OrderBuilderScreen(
                      tableId: s.pathParameters['roomId']!, isRoom: true)))),
      GoRoute(
          path: '/order/room/:roomId/review',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: ConnectionBanner(
                  child: OrderReviewScreen(
                      tableId: s.pathParameters['roomId']!,
                      isRoom: true,
                      autoSend: s.extra == true)))),
      GoRoute(
          path: '/order/room/:roomId/success',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: ConnectionBanner(
                  child: OrderSuccessScreen(
                      tableId: s.pathParameters['roomId']!, isRoom: true)))),
      GoRoute(
          path: '/history/:orderId',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: ConnectionBanner(
                  child: OrderDetailScreen(
                      orderId: s.pathParameters['orderId']!)))),
      GoRoute(
          path: '/change-pin',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: const ConnectionBanner(child: ChangePinScreen()))),
      GoRoute(
          path: '/printer-settings',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              fromBottom: true,
              child: const PrinterSettingsScreen())),
      GoRoute(
          path: '/disconnected',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey,
              child: DisconnectedScreen(
                  reason: DisconnectedScreen.reasonFromQuery(
                      s.uri.queryParameters['reason'])))),
      GoRoute(
          path: '/recovery-login',
          pageBuilder: (_, s) =>
              liquidPage(key: s.pageKey, child: const RecoveryLoginScreen())),
      GoRoute(
          path: '/force-disconnected',
          pageBuilder: (_, s) => liquidPage(
              key: s.pageKey, child: const ForceDisconnectedScreen())),
    ],
  );
});
