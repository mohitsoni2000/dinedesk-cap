import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/home_route.dart';
import '../data/providers.dart';
import '../services/biometric_service.dart';
import '../services/bt_printer_service.dart';
import '../services/network_keepalive.dart';
import '../services/offline_kot_coordinator.dart';
import '../services/trace.dart';
import '../theme/perf_mode.dart';
import '../theme/theme_mode_provider.dart';
import '../theme/tokens.dart';
import '../widgets/page_content_clamp.dart';
import '../widgets/app_card.dart';
import '../widgets/app_surface.dart';
import '../widgets/dynamic_toast.dart';
import '../widgets/liquid_chrome.dart';

class _SettingsState {
  final bool soundEnabled;
  final bool hapticEnabled;
  const _SettingsState({
    this.soundEnabled = true,
    this.hapticEnabled = true,
  });
  _SettingsState copyWith({bool? soundEnabled, bool? hapticEnabled}) =>
      _SettingsState(
        soundEnabled: soundEnabled ?? this.soundEnabled,
        hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      );
}

class _SettingsNotifier extends StateNotifier<_SettingsState> {
  _SettingsNotifier(this._ref) : super(const _SettingsState()) {
    _load();
  }

  final Ref _ref;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = _SettingsState(
      soundEnabled: prefs.getBool('setting_sound') ?? true,
      hapticEnabled: prefs.getBool('setting_haptic') ?? true,
    );
    _ref.read(hapticEnabledProvider.notifier).state =
        prefs.getBool('setting_haptic') ?? true;
  }

  Future<void> setSoundEnabled(bool v) async {
    state = state.copyWith(soundEnabled: v);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('setting_sound', v);
  }

  Future<void> setHapticEnabled(bool v) async {
    state = state.copyWith(hapticEnabled: v);
    _ref.read(hapticEnabledProvider.notifier).state = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('setting_haptic', v);
  }
}

final _settingsProvider =
    StateNotifierProvider<_SettingsNotifier, _SettingsState>(
  (ref) => _SettingsNotifier(ref),
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conn = ref.watch(connectionProvider);
    final restaurant = ref.watch(restaurantProvider);
    final restaurantName = restaurant?.name ?? 'Restaurant';
    final settings = ref.watch(_settingsProvider);
    final flags = ref.watch(flagsProvider);
    final qsr = ref.watch(qsrConfigProvider);
    // Offered only when this user has more than one screen to start from.
    final canPickStart =
        availableStartScreens(flags: flags, qsr: qsr).length > 1;
    final startPref = ref.watch(startScreenProvider);
    final startPinned = startPref != StartScreen.auto &&
        isStartScreenAvailable(startPref, flags: flags, qsr: qsr);
    final startLabel = homeLabelFor(ref.watch(homeRouteProvider));

    return ColoredBox(
      color: context.palette.paper,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
            child: PageContentClamp(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Settings', style: AppTypography.displayLg),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    Text('FEEDBACK',
                        style:
                            AppTypography.micro.copyWith(letterSpacing: 1.4)),
                    const SizedBox(height: 8),
                    AppSurface(
                      padding: EdgeInsets.zero,
                      child: Column(children: [
                        _SettingsRow(
                          icon: Icons.notifications_outlined,
                          title: 'Notifications',
                          subtitle:
                              settings.soundEnabled && settings.hapticEnabled
                                  ? 'Sound & haptics on'
                                  : !settings.soundEnabled &&
                                          !settings.hapticEnabled
                                      ? 'All notifications off'
                                      : settings.soundEnabled
                                          ? 'Sound on, haptics off'
                                          : 'Haptics on, sound off',
                          onTap: () =>
                              _showNotificationsSheet(context, ref, settings),
                        ),
                        Divider(height: 1, color: context.palette.hairline),
                        _SettingsRow(
                          icon: Icons.palette_outlined,
                          title: 'Appearance',
                          subtitle: switch (ref.watch(themeModeProvider)) {
                            ThemeMode.system => 'System · follows device',
                            ThemeMode.light => 'Light theme',
                            ThemeMode.dark => 'Dark theme',
                          },
                          onTap: () => _showAppearanceSheet(context),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 24),
                    Text('DEVICE',
                        style:
                            AppTypography.micro.copyWith(letterSpacing: 1.4)),
                    const SizedBox(height: 8),
                    AppSurface(
                      padding: EdgeInsets.zero,
                      child: Column(children: [
                        if (canPickStart) ...[
                          _SettingsRow(
                            icon: Icons.home_outlined,
                            title: 'Start screen',
                            subtitle: startPinned
                                ? 'Always opens on $startLabel'
                                : 'Automatic · opens on $startLabel',
                            onTap: () => _showStartScreenSheet(context),
                          ),
                          Divider(height: 1, color: context.palette.hairline),
                        ],
                        // Entry slips at the gate: only for those who sell
                        // or check tickets.
                        if (flags.hasGate) ...[
                          _SettingsRow(
                            icon: Icons.print_outlined,
                            title: 'Slip printer',
                            subtitle: switch (ref.watch(btPrinterSettingsProvider)) {
                              BtPrinterSettings(printer: final printer?,
                                      :final paper) =>
                                '${printer.name} · ${paper.wire} mm',
                              _ => 'Not set up · Bluetooth, for entry slips',
                            },
                            onTap: () => context.push('/printer-settings'),
                          ),
                          Divider(height: 1, color: context.palette.hairline),
                        ],
                        _SettingsRow(
                          icon: Icons.lock_reset_outlined,
                          title: 'Change PIN',
                          subtitle: 'Update your operator PIN',
                          onTap: () => context.push('/change-pin'),
                        ),
                        Divider(height: 1, color: context.palette.hairline),
                        const _BiometricRow(),
                        Divider(height: 1, color: context.palette.hairline),
                        // Hidden until the keep-alive service ships (see
                        // NetworkKeepAlive.isServiceShipped).
                        if (NetworkKeepAlive.isServiceShipped) ...[
                          const _KeepAliveRow(),
                          Divider(height: 1, color: context.palette.hairline),
                        ],
                        const _DirectPrintRow(),
                        Divider(height: 1, color: context.palette.hairline),
                        _SettingsRow(
                          icon: Icons.speed_outlined,
                          title: 'Performance mode',
                          subtitle: switch (ref
                              .watch(perfStateProvider.select((p) => p.mode))) {
                            PerfMode.auto => AppPerf.reduceEffects(context)
                                ? 'Auto · effects reduced for this device'
                                : 'Auto · full effects',
                            PerfMode.performance => 'Performance · effects off',
                            PerfMode.full => 'Full effects · always on',
                          },
                          onTap: () => _showPerformanceSheet(context),
                        ),
                        Divider(height: 1, color: context.palette.hairline),
                        _SettingsRow(
                          icon: Icons.info_outline,
                          title: 'About Command.Crew',
                          subtitle: 'v2.0 · $restaurantName',
                          onTap: () => _showAboutSheet(context, restaurantName),
                        ),
                        Divider(height: 1, color: context.palette.hairline),
                        _SettingsRow(
                          icon: Icons.speed_outlined,
                          title: 'Connect Diagnostics',
                          subtitle: 'Timing for this session\'s last connect',
                          onTap: () => _showDiagnosticsSheet(context),
                        ),
                      ]),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 24),
                      Text('DANGER ZONE',
                          style: AppTypography.micro.copyWith(
                              letterSpacing: 1.4,
                              color: context.palette.dangerText)),
                      const SizedBox(height: 8),
                      AppSurface(
                        padding: EdgeInsets.zero,
                        border: Border.all(
                            color: context.palette.dangerText
                                .withValues(alpha: 0.30)),
                        child: Column(children: [
                          SwitchListTile(
                            value: !conn.online,
                            title: const Text('Simulate offline',
                                style: AppTypography.bodyMd),
                            subtitle: Text(
                              conn.online
                                  ? 'Tap to drop the WS connection'
                                  : 'Offline pill shows after 2.5s · no countdown',
                              style: AppTypography.caption,
                            ),
                            onChanged: (v) {
                              final restaurant = ref.read(restaurantProvider);
                              ref.read(connectionProvider.notifier).state = v
                                  ? const ConnectionStatus(
                                      online: false,
                                      label: 'Last sync 12s ago')
                                  : ConnectionStatus(
                                      online: true,
                                      label:
                                          'Connected · ${restaurant?.name ?? 'Restaurant'}');
                            },
                          ),
                          Divider(height: 1, color: context.palette.hairline),
                          _SettingsRow(
                            icon: Icons.wifi_off_rounded,
                            title: 'Disconnected screen',
                            subtitle: 'Preview the pairing-lost state',
                            danger: true,
                            onTap: () => context.push('/disconnected'),
                          ),
                          Divider(height: 1, color: context.palette.hairline),
                          _SettingsRow(
                            icon: Icons.power_off_rounded,
                            title: 'Force-disconnect screen',
                            subtitle: 'Preview the kicked-device blocker',
                            danger: true,
                            onTap: () => context.push('/force-disconnected'),
                          ),
                        ]),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        )),
      ),
    );
  }

  void _showNotificationsSheet(
      BuildContext context, WidgetRef ref, _SettingsState settings) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (ctx) => _NotificationsSheet(settings: settings, ref: ref),
    );
  }

  void _showAppearanceSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Appearance', style: AppTypography.headline),
            const SizedBox(height: 4),
            const Text('Customize how Command.Crew looks.',
                style: AppTypography.caption),
            const SizedBox(height: 24),
            Consumer(builder: (context, ref, _) {
              final mode = ref.watch(themeModeProvider);
              Widget option({
                required ThemeMode value,
                required IconData icon,
                required String label,
                required String subtitle,
              }) {
                final selected = mode == value;
                return ListTile(
                  leading: Icon(icon,
                      color: selected
                          ? context.palette.terraText
                          : context.palette.ink70),
                  title: Text(label, style: AppTypography.bodyMd),
                  subtitle: Text(subtitle, style: AppTypography.caption),
                  trailing: selected
                      ? Icon(Icons.check_circle,
                          color: context.palette.terraText, size: 20)
                      : null,
                  onTap: () {
                    ref.read(themeModeProvider.notifier).set(value);
                    Navigator.of(context).pop();
                  },
                );
              }

              return AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    option(
                      value: ThemeMode.system,
                      icon: Icons.brightness_auto_outlined,
                      label: 'System',
                      subtitle: 'Follow device setting',
                    ),
                    Divider(height: 1, color: context.palette.ink10),
                    option(
                      value: ThemeMode.light,
                      icon: Icons.light_mode_outlined,
                      label: 'Light',
                      subtitle: 'Warm cream · daytime shifts',
                    ),
                    Divider(height: 1, color: context.palette.ink10),
                    option(
                      value: ThemeMode.dark,
                      icon: Icons.dark_mode_outlined,
                      label: 'Dark',
                      subtitle: 'Midnight tandoor · evening service',
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: LiquidSecondaryButton(
                label: 'Done',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(height: context.sheetBottomInset + 8),
          ],
        ),
      ),
    );
  }

  /// Pins the screen the app opens on after the PIN and on every "Back to …".
  /// Only screens this user can open right now are offered; picking one saves
  /// it (Automatic clears it) and navigates nowhere.
  void _showStartScreenSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      // Scrolls on a short screen (a tablet on its side) rather than clip.
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Start screen', style: AppTypography.headline),
            const SizedBox(height: 4),
            const Text(
                'Where Command.Crew opens after your PIN and after each order.',
                style: AppTypography.caption),
            const SizedBox(height: 24),
            Consumer(builder: (context, ref, _) {
              final flags = ref.watch(flagsProvider);
              final qsr = ref.watch(qsrConfigProvider);
              final pref = ref.watch(startScreenProvider);
              final current =
                  isStartScreenAvailable(pref, flags: flags, qsr: qsr)
                      ? pref
                      : StartScreen.auto;
              final autoLabel =
                  homeLabelFor(homeRouteFor(flags: flags, qsr: qsr));
              Widget option({
                required StartScreen value,
                required IconData icon,
                required String subtitle,
              }) {
                final selected = current == value;
                return ListTile(
                  leading: Icon(icon,
                      color: selected
                          ? context.palette.terraText
                          : context.palette.ink70),
                  title: Text(value.label, style: AppTypography.bodyMd),
                  subtitle: Text(subtitle, style: AppTypography.caption),
                  trailing: selected
                      ? Icon(Icons.check_circle,
                          color: context.palette.terraText, size: 20)
                      : null,
                  onTap: () {
                    unawaited(
                        ref.read(startScreenProvider.notifier).set(value));
                    Navigator.of(context).pop();
                  },
                );
              }

              return AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    option(
                      value: StartScreen.auto,
                      icon: Icons.auto_awesome_outlined,
                      subtitle: 'Follows your role · now $autoLabel',
                    ),
                    for (final screen
                        in availableStartScreens(flags: flags, qsr: qsr)) ...[
                      Divider(height: 1, color: context.palette.ink10),
                      option(
                        value: screen,
                        icon: switch (screen) {
                          StartScreen.counter => Icons.storefront_outlined,
                          StartScreen.gate =>
                            Icons.confirmation_number_outlined,
                          _ => Icons.grid_view_rounded,
                        },
                        subtitle: switch (screen) {
                          StartScreen.counter => 'Counter orders with tokens',
                          StartScreen.gate => 'Ticket sales and entry scans',
                          _ => 'Floor plan and table orders',
                        },
                      ),
                    ],
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: LiquidSecondaryButton(
                label: 'Done',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(height: context.sheetBottomInset + 8),
          ],
        ),
      ),
    );
  }

  void _showPerformanceSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Performance mode', style: AppTypography.headline),
            const SizedBox(height: 4),
            const Text(
                'Turn off animations and shorten list prefetch to keep older '
                'devices responsive.',
                style: AppTypography.caption),
            const SizedBox(height: 24),
            Consumer(builder: (context, ref, _) {
              final perf = ref.watch(perfStateProvider);
              Widget option({
                required PerfMode value,
                required IconData icon,
                required String label,
                required String subtitle,
              }) {
                final selected = perf.mode == value;
                return ListTile(
                  leading: Icon(icon,
                      color: selected
                          ? context.palette.terraText
                          : context.palette.ink70),
                  title: Text(label, style: AppTypography.bodyMd),
                  subtitle: Text(subtitle, style: AppTypography.caption),
                  trailing: selected
                      ? Icon(Icons.check_circle,
                          color: context.palette.terraText, size: 20)
                      : null,
                  onTap: () {
                    ref.read(perfStateProvider.notifier).set(value);
                    Navigator.of(context).pop();
                  },
                );
              }

              return AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    option(
                      value: PerfMode.auto,
                      icon: Icons.auto_awesome_outlined,
                      label: 'Auto',
                      subtitle: perf.tier == PerfTier.low
                          ? 'This device was detected as low-powered'
                          : 'Match this device’s capability',
                    ),
                    Divider(height: 1, color: context.palette.ink10),
                    option(
                      value: PerfMode.performance,
                      icon: Icons.bolt_outlined,
                      label: 'Performance',
                      subtitle: 'Fastest · no ambient animation',
                    ),
                    Divider(height: 1, color: context.palette.ink10),
                    option(
                      value: PerfMode.full,
                      icon: Icons.auto_fix_high_outlined,
                      label: 'Full effects',
                      subtitle: 'Every animation on, whatever the device',
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: LiquidSecondaryButton(
                label: 'Done',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(height: context.sheetBottomInset + 8),
          ],
        ),
      ),
    );
  }

  void _showAboutSheet(BuildContext context, String restaurantName) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: AppColors.terra500,
                borderRadius: BorderRadius.all(AppRadii.md),
              ),
              child: const Icon(Icons.restaurant_menu,
                  color: Colors.white, size: 32),
            ),
            const SizedBox(height: 16),
            const Text('Command.Crew', style: AppTypography.headline),
            const SizedBox(height: 4),
            const Text('v2.0', style: AppTypography.caption),
            const SizedBox(height: 2),
            Text('Paired with: $restaurantName', style: AppTypography.caption),
            const SizedBox(height: 20),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  const _AboutRow(
                    icon: Icons.devices_outlined,
                    label: 'Platform',
                    value: 'Mobile Waiter App',
                  ),
                  Divider(height: 1, color: context.palette.ink10),
                  const _AboutRow(
                    icon: Icons.shield_outlined,
                    label: 'Security',
                    value: 'PIN-protected sessions',
                  ),
                  Divider(height: 1, color: context.palette.ink10),
                  const _AboutRow(
                    icon: Icons.sync_outlined,
                    label: 'Sync',
                    value: 'Real-time via Socket.IO',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: LiquidSecondaryButton(
                label: 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(height: context.sheetBottomInset + 8),
          ],
        ),
      ),
    );
  }

  void _showDiagnosticsSheet(BuildContext context) {
    final breakdown = Trace.connectBreakdown();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Connect Diagnostics', style: AppTypography.headline),
            const SizedBox(height: 4),
            const Text(
              'Timing for this session\'s most recent connect attempt. '
              'Nothing here is shared automatically.',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 16),
            if (breakdown.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No connect completed yet this session.',
                  style: AppTypography.caption,
                ),
              )
            else
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final entry in breakdown.entries) ...[
                      _AboutRow(
                        icon: Icons.timer_outlined,
                        label: entry.key,
                        value: '${entry.value}ms',
                      ),
                      if (entry.key != breakdown.entries.last.key)
                        Divider(height: 1, color: context.palette.ink10),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: LiquidSecondaryButton(
                label: 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(height: context.sheetBottomInset + 8),
          ],
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = danger ? context.palette.dangerText : context.palette.ink;
    return ListTile(
      leading: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: danger
              ? context.palette.dangerBg
              : context.palette.terraSoft,
          borderRadius: const BorderRadius.all(AppRadii.xs),
        ),
        child: Icon(icon,
            size: 16,
            color: danger
                ? context.palette.dangerText
                : context.palette.onTerraSoft),
      ),
      title: Text(title, style: AppTypography.bodyMd.copyWith(color: fg)),
      subtitle: Text(subtitle, style: AppTypography.caption),
      trailing: Icon(Icons.chevron_right, color: context.palette.ink30),
      onTap: onTap,
    );
  }
}

class _NotificationsSheet extends StatefulWidget {
  final _SettingsState settings;
  final WidgetRef ref;
  const _NotificationsSheet({required this.settings, required this.ref});

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  late bool _sound;
  late bool _haptic;

  @override
  void initState() {
    super.initState();
    _sound = widget.settings.soundEnabled;
    _haptic = widget.settings.hapticEnabled;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Notifications', style: AppTypography.headline),
          const SizedBox(height: 4),
          const Text('Control how the app alerts you.',
              style: AppTypography.caption),
          const SizedBox(height: 20),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  value: _sound,
                  title:
                      const Text('Sound effects', style: AppTypography.bodyMd),
                  subtitle: const Text('KOT send, item add chimes',
                      style: AppTypography.caption),
                  secondary: Icon(Icons.volume_up_outlined,
                      color: context.palette.ink70),
                  onChanged: (v) {
                    setState(() => _sound = v);
                    widget.ref
                        .read(_settingsProvider.notifier)
                        .setSoundEnabled(v);
                  },
                ),
                Divider(height: 1, color: context.palette.ink10),
                SwitchListTile(
                  value: _haptic,
                  title: const Text('Haptic feedback',
                      style: AppTypography.bodyMd),
                  subtitle: const Text('Vibrations on button press',
                      style: AppTypography.caption),
                  secondary: Icon(Icons.vibration_outlined,
                      color: context.palette.ink70),
                  onChanged: (v) {
                    setState(() => _haptic = v);
                    widget.ref
                        .read(_settingsProvider.notifier)
                        .setHapticEnabled(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: LiquidSecondaryButton(
              label: 'Done',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          SizedBox(height: context.sheetBottomInset + 8),
        ],
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _AboutRow(
      {required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: context.palette.ink50),
          const SizedBox(width: 12),
          Text(label, style: AppTypography.caption),
          const Spacer(),
          Text(value,
              style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.w600, color: context.palette.ink)),
        ],
      ),
    );
  }
}

class _BiometricRow extends ConsumerStatefulWidget {
  const _BiometricRow();
  @override
  ConsumerState<_BiometricRow> createState() => _BiometricRowState();
}

class _BiometricRowState extends ConsumerState<_BiometricRow> {
  bool? _enabled;
  bool _supported = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bio = ref.read(biometricServiceProvider);
    final supported = await bio.canUse();
    final enabled = await bio.isEnabled();
    if (!mounted) return;
    setState(() {
      _supported = supported;
      _enabled = enabled;
    });
  }

  Future<void> _tap() async {
    final bio = ref.read(biometricServiceProvider);
    if (!_supported) return;
    if (_enabled == true) {
      await bio.disable();
      if (!mounted) return;
      DynamicToast.show(context,
          message: 'Biometric unlock off — you\'ll sign in with your PIN');
    } else {
      final pinCtrl = TextEditingController();
      final pin = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: ctx.palette.elevated,
          title: const Text('Enable Biometrics', style: AppTypography.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your 4-digit PIN to enable fingerprint unlock for direct login and actions:',
                style: AppTypography.bodyMd,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pinCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: InputDecoration(
                  hintText: '••••',
                  filled: true,
                  fillColor: ctx.palette.surface,
                  border: OutlineInputBorder(
                    borderRadius: const BorderRadius.all(AppRadii.sm),
                    borderSide: BorderSide(color: ctx.palette.hairline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: const BorderRadius.all(AppRadii.sm),
                    borderSide: BorderSide(color: ctx.palette.hairline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: const BorderRadius.all(AppRadii.sm),
                    borderSide: BorderSide(
                        color: ctx.palette.terraBorder, width: 1.5),
                  ),
                  counterText: '',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(pinCtrl.text.trim()),
              child: const Text('Enable'),
            ),
          ],
        ),
      );
      if (pin != null && pin.length >= 4) {
        await bio.enable(pin);
        if (!mounted) return;
        DynamicToast.show(context,
            message: '✓ Fingerprint unlock enabled for your shift');
      }
    }
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = !_supported
        ? 'Not available on this device'
        : _enabled == null
            ? '…'
            : _enabled!
                ? 'On · Fingerprint starts your shift & unlocks actions'
                : 'Off · tap to enable with PIN';
    return _SettingsRow(
      icon: Icons.fingerprint,
      title: 'Biometric unlock',
      subtitle: subtitle,
      onTap: _tap,
    );
  }
}

/// "Keep connection alive in background" (default ON). Android only; the
/// foreground service behind it is a no-op on iOS, so the row is hidden there.
class _KeepAliveRow extends ConsumerStatefulWidget {
  const _KeepAliveRow();
  @override
  ConsumerState<_KeepAliveRow> createState() => _KeepAliveRowState();
}

class _KeepAliveRowState extends ConsumerState<_KeepAliveRow> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final enabled = await NetworkKeepAlive.isEnabled();
    if (mounted) setState(() => _enabled = enabled);
  }

  Future<void> _toggle(bool v) async {
    setState(() => _enabled = v);
    await NetworkKeepAlive.setEnabled(v,
        restaurant: ref.read(restaurantProvider)?.name);
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return SwitchListTile(
      value: _enabled ?? true,
      secondary: Icon(Icons.wifi_tethering, color: context.palette.ink70),
      title: const Text('Keep connection alive in background',
          style: AppTypography.bodyMd),
      subtitle: const Text(
          'Stays connected to the desk with the screen off. Shows a small '
          'notification and uses a little more battery.',
          style: AppTypography.caption),
      onChanged: _enabled == null ? null : (v) => unawaited(_toggle(v)),
    );
  }
}

/// "Print KOT directly when desk is offline" (default ON). When the desk can't
/// be reached and a KOT would only be queued, the phone prints it itself on the
/// kitchen's LAN printers using the routing the desk last shared. Without that
/// routing (print groups off, or no network printer configured on the desk) it
/// cannot, and this row says so.
class _DirectPrintRow extends ConsumerStatefulWidget {
  const _DirectPrintRow();
  @override
  ConsumerState<_DirectPrintRow> createState() => _DirectPrintRowState();
}

class _DirectPrintRowState extends ConsumerState<_DirectPrintRow> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final enabled = await DirectKotPrintSetting.isEnabled();
    if (mounted) setState(() => _enabled = enabled);
  }

  Future<void> _toggle(bool v) async {
    setState(() => _enabled = v);
    await DirectKotPrintSetting.setEnabled(v);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(kotPrintConfigProvider);
    final available = config != null && config.hasDestinations;
    return SwitchListTile(
      value: _enabled ?? true,
      secondary: Icon(Icons.print_outlined, color: context.palette.ink70),
      title: const Text('Print KOT directly when desk is offline',
          style: AppTypography.bodyMd),
      subtitle: Text(
          available
              ? 'If the desk can\'t be reached, the KOT prints on the kitchen '
                  'printer from this phone and syncs when the desk is back.'
              : 'Not available right now: the desk hasn\'t shared a network '
                  'printer setup (it needs print groups on and a network '
                  'printer).',
          style: AppTypography.caption),
      onChanged: _enabled == null ? null : (v) => unawaited(_toggle(v)),
    );
  }
}
