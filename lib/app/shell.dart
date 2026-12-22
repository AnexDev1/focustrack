import 'dart:async';
import 'dart:ui' show AppExitResponse, ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/apps_screen.dart';
import 'package:focustrack/app/blocker_flows.dart';
import 'package:focustrack/app/blocker_screen.dart';
import 'package:focustrack/app/health_screen.dart';
import 'package:focustrack/app/phone_live.dart';
import 'package:focustrack/app/phone_tracking.dart';
import 'package:focustrack/app/settings_screen.dart';
import 'package:focustrack/app/ticker_text.dart';
import 'package:focustrack/app/today_screen.dart';
import 'package:focustrack/app/topic_screen.dart';
import 'package:focustrack/app/trends_screen.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_blocker.dart';
import 'package:focustrack/services/app_usage_service.dart';
import 'package:focustrack/services/desktop_blocker.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';
import 'package:focustrack/services/sync_controller.dart';
import 'package:focustrack/services/tracking_engine.dart';
import 'package:focustrack/services/windows_desktop.dart';

const _tabs = {
  AppTab.today: ('Today', AppIcons.today, AppIcons.todayFilled),
  AppTab.trends: ('Trends', AppIcons.trends, AppIcons.trendsFilled),
  AppTab.apps: ('Apps', AppIcons.apps, AppIcons.appsFilled),
  AppTab.health: ('Health', AppIcons.health, AppIcons.healthFilled),
  AppTab.blocker: ('Blocker', AppIcons.blocker, AppIcons.blockerFilled),
  AppTab.settings: ('Settings', AppIcons.settings, AppIcons.settingsFilled),
};

/// Whether the user paused tracking on this PC.
final trackingPausedProvider = StateProvider<bool>((ref) => false);

Future<void> setTrackingPaused(
  BuildContext context,
  WidgetRef ref,
  bool paused,
) async {
  // Daily limits only count recorded time.
  if (paused && !await askPassword(context, ref, to: 'pause recording')) return;
  ref.read(trackingPausedProvider.notifier).state = paused;
  final service = ref.read(appUsageServiceProvider);
  paused ? service?.stopTracking() : service?.startTracking();
}

/// Navigation around the screens, and the app's lifecycle.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late final AppLifecycleListener _lifecycle;
  Timer? _phoneRefresh;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        // Save the session in progress before the window closes.
        await ref.read(appUsageServiceProvider)?.stopTracking();
        return AppExitResponse.exit;
      },
      // Coming back from Android's settings may have changed the permission.
      onResume: _refreshPhone,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(appUsageServiceProvider)?.startTracking();
      ref.read(desktopBlockerProvider)?.start();
      if (!ref.read(isAndroidProvider)) {
        ref.read(phoneSyncProvider.notifier).resume();
      }
      if (ref.read(isAndroidProvider)) _startPhoneBlocker();
      _refreshPhone();
    });
    if (ref.read(isAndroidProvider)) {
      _phoneRefresh = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _refreshPhone(),
      );
    }
  }

  void _refreshPhone() {
    if (!mounted || !ref.read(isAndroidProvider)) return;
    ref.invalidate(usagePermissionProvider);
    ref.invalidate(healthAccessProvider);
    syncPhone(ref);
    _openUnlockRequest();
  }

  Future<void> _startPhoneBlocker() async {
    final blocker = ref.read(blockerProvider.notifier);
    await blocker.pushToPhone();
    final apps = await ref.read(phoneAppsProvider.future);
    if (mounted) await blocker.importOldLimits(apps);
  }

  /// The user chose to unlock on the phone's block screen.
  Future<void> _openUnlockRequest() async {
    final package = await AndroidBlocker.takeUnlockRequest();
    if (package == null || !mounted) return;
    _go(AppTab.blocker);
    final rule = ref.read(blockerProvider).ruleFor(package);
    if (rule != null) await allowForNow(context, ref, rule);
  }

  @override
  void dispose() {
    _phoneRefresh?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _go(AppTab tab) {
    ref.read(topicProvider.notifier).state = null;
    ref.read(tabProvider.notifier).state = tab;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < Breakpoint.phone;
    final tab = ref.watch(tabProvider);
    final topic = ref.watch(topicProvider);
    void closeTopic() => ref.read(topicProvider.notifier).state = null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blocked = ref.watch(blockNoticeProvider);
    if (!phone) WindowsDesktop.setTitleBar(c.frame, c.inkMuted, dark: dark);

    final screen = AnimatedSwitcher(
      duration: Motion.of(context, Motion.normal),
      switchInCurve: Motion.curve,
      // The old screen goes at once; only the new one fades.
      switchOutCurve: const Threshold(1),
      child: KeyedSubtree(
        key: ValueKey(topic ?? tab),
        child: topic != null
            ? TopicScreen(topic)
            : switch (tab) {
                AppTab.today => const TodayScreen(),
                AppTab.trends => const TrendsScreen(),
                AppTab.apps => const AppsScreen(),
                AppTab.health => const HealthScreen(),
                AppTab.blocker => const BlockerScreen(),
                AppTab.settings => const SettingsScreen(),
              },
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
      child: CallbackShortcuts(
        bindings: {
          for (final (i, t) in AppTab.values.indexed)
            SingleActivator(
              [
                LogicalKeyboardKey.digit1,
                LogicalKeyboardKey.digit2,
                LogicalKeyboardKey.digit3,
                LogicalKeyboardKey.digit4,
                LogicalKeyboardKey.digit5,
                LogicalKeyboardKey.digit6,
              ][i],
              control: true,
            ): () =>
                _go(t),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            extendBody: true,
            body: Backdrop(
              child: blocked != null
                  ? BlockNotice(
                      key: ValueKey(blocked.id),
                      rule: blocked,
                      onDone: () =>
                          ref.read(blockNoticeProvider.notifier).state = null,
                    )
                  : phone
                  ? PopScope(
                      canPop: tab == AppTab.today && topic == null,
                      onPopInvokedWithResult: (popped, _) {
                        if (popped) return;
                        topic != null ? closeTopic() : _go(AppTab.today);
                      },
                      child: ScreenCorner(
                        corner: IconButton(
                          tooltip: 'Settings',
                          style: IconButton.styleFrom(
                            backgroundColor: c.surface,
                            fixedSize: const Size.square(46),
                          ),
                          isSelected: tab == AppTab.settings,
                          icon: const Icon(AppIcons.settings, size: 24),
                          selectedIcon: Icon(
                            AppIcons.settingsFilled,
                            size: 24,
                            color: c.accentText,
                          ),
                          onPressed: () => _go(AppTab.settings),
                        ),
                        child: screen,
                      ),
                    )
                  : Row(
                      children: [
                        _Sidebar(
                          tab: tab,
                          wide: width >= Breakpoint.sidebar,
                          onSelect: _go,
                        ),
                        Expanded(child: screen),
                      ],
                    ),
            ),
            bottomNavigationBar: phone && topic == null
                ? _BottomBar(tab: tab, onSelect: _go)
                : null,
          ),
        ),
      ),
    );
  }
}

/// A pill floating over the page, so the page keeps the whole screen.
class _BottomBar extends StatelessWidget {
  final AppTab tab;
  final ValueChanged<AppTab> onSelect;
  const _BottomBar({required this.tab, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const shape = BorderRadius.all(Radius.circular(36));
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: Space.m),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.l),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: shape,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: shape,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Material(
                // Solid enough to read over any tile passing underneath.
                color: (dark ? const Color(0xFF24272F) : Colors.white)
                    .withValues(alpha: 0.9),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Row(
                    children: [
                      for (final MapEntry(key: t, value: (label, icon, filled))
                          in _tabs.entries)
                        // Settings is in the corner, so the bar keeps five.
                        if (t != AppTab.settings)
                          Expanded(
                            child: _BarItem(
                              label: label,
                              icon: t == tab ? filled : icon,
                              selected: t == tab,
                              onTap: () => onSelect(t),
                              color: t == tab ? c.ink : c.inkMuted,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _BarItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: const BorderRadius.all(Radius.circular(31)),
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.normal),
        curve: Motion.curve,
        height: 58,
        decoration: BoxDecoration(
          color: context.colors.raised.withValues(alpha: selected ? 1 : 0),
          borderRadius: const BorderRadius.all(Radius.circular(31)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 23, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.15),
              style: context.text.caption.copyWith(
                fontSize: 11.5,
                height: 1.2,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Sidebar extends StatelessWidget {
  final AppTab tab;
  final bool wide;
  final ValueChanged<AppTab> onSelect;
  const _Sidebar({
    required this.tab,
    required this.wide,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: wide ? 236 : 80,
      padding: const EdgeInsets.fromLTRB(Space.m, Space.s, 0, Space.m),
      child: Material(
        color: c.surface,
        borderRadius: Corner.card,
        child: Padding(
          padding: const EdgeInsets.all(Space.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 0, Space.xl),
                child: Row(
                  children: [
                    Image.asset(
                      'assets/logo.png',
                      width: 26,
                      height: 26,
                      filterQuality: FilterQuality.medium,
                    ),
                    if (wide) ...[
                      const SizedBox(width: 10),
                      Text('FocusTrack', style: context.text.heading),
                    ],
                  ],
                ),
              ),
              for (final t in _tabs.keys)
                if (t != AppTab.settings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: _item(context, t),
                  ),
              const Spacer(),
              if (wide) ...const [
                _LiveStatus(),
                Padding(
                  padding: EdgeInsets.only(top: Space.s),
                  child: OtherLiveCard(),
                ),
                SizedBox(height: Space.s),
              ],
              _item(context, AppTab.settings),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, AppTab t) {
    final (label, icon, filled) = _tabs[t]!;
    final c = context.colors;
    final selected = t == tab;
    final item = Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: Corner.control,
        onTap: () => onSelect(t),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: c.raised.withValues(alpha: selected ? 1 : 0),
            borderRadius: Corner.control,
          ),
          child: Row(
            children: [
              Icon(
                selected ? filled : icon,
                size: 20,
                color: selected ? c.accentText : c.inkMuted,
              ),
              if (wide) ...[
                const SizedBox(width: Space.m),
                Text(
                  label,
                  style: context.text.body.copyWith(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? c.ink : c.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return wide ? item : Tooltip(message: label, child: item);
  }
}

/// What is being recorded right now, with a way to pause it.
class _LiveStatus extends ConsumerWidget {
  const _LiveStatus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final usage = ref.watch(appUsageNotifierProvider);
    final paused = ref.watch(trackingPausedProvider);
    final app = usage.currentApp;

    final (label, detail) = switch (usage.status) {
      _ when paused => ('Paused', 'Nothing is being recorded'),
      TrackingStatus.active => ('Recording', app ?? ''),
      TrackingStatus.watching => ('Watching or listening', app ?? ''),
      TrackingStatus.away => ('Away', 'Starts again when you are back'),
      TrackingStatus.locked => ('Locked', 'Starts again when you unlock'),
      TrackingStatus.stopped => ('Starting', ''),
    };
    final live = !paused && usage.isTracking;

    return Container(
      padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.xs, Space.m),
      decoration: BoxDecoration(color: c.raised, borderRadius: Corner.control),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: context.text.caption)),
              IconButton(
                tooltip: paused ? 'Start recording' : 'Pause recording',
                iconSize: 18,
                icon: Icon(paused ? AppIcons.play : AppIcons.pause),
                onPressed: () => setTrackingPaused(context, ref, !paused),
              ),
            ],
          ),
          Row(
            children: [
              if (live && app != null) ...[
                AppIcon(app, size: 20),
                const SizedBox(width: Space.s),
              ],
              Expanded(
                child: Text(
                  detail,
                  maxLines: live ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: live
                      ? context.text.bodyStrong
                      : context.text.caption.copyWith(color: c.inkMuted),
                ),
              ),
              if (live && usage.startTime != null)
                Padding(
                  padding: const EdgeInsets.only(left: Space.s, right: Space.s),
                  child: TickerText(
                    usage.startTime!,
                    style: context.text.duration,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
