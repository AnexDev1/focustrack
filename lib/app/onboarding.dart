import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/health_screen.dart';
import 'package:focustrack/app/phone_settings.dart';
import 'package:focustrack/app/settings_screen.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_health.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';
import 'package:focustrack/services/windows_desktop.dart';

const _onboardedKey = 'onboarded';

/// Whether the first-run steps are done.
final onboardedProvider = StateProvider<bool>(
  (ref) => ref.read(sharedPreferencesProvider).getBool(_onboardedKey) ?? false,
);

typedef _Step = ({
  ArtKind art,
  TileTone tone,
  String title,
  String text,
  Widget? child,
});

/// The first run: what FocusTrack does, and the few things only the user can
/// switch on. Everything can be skipped and is in Settings later.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _at = 0;
  bool _startWithWindows = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Back from Android's settings, where something may have been allowed.
      onResume: () {
        ref.invalidate(usagePermissionProvider);
        ref.invalidate(healthAccessProvider);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (!ref.read(isAndroidProvider)) {
      WindowsDesktop.startsWithWindows = _startWithWindows;
    }
    await ref.read(sharedPreferencesProvider).setBool(_onboardedKey, true);
    if (mounted) ref.read(onboardedProvider.notifier).state = true;
  }

  List<_Step> _steps(bool android) => [
    (
      art: ArtKind.clock,
      tone: TileTone.time,
      title: 'See where your time goes',
      text:
          'FocusTrack shows how long you use each app, and helps you stop '
          'when you want to.',
      child: Column(
        children: [
          for (final (icon, title, text) in [
            (
              AppIcons.today,
              'Every app, every hour',
              'Counted for you in the background.',
            ),
            (
              AppIcons.blocker,
              'Blocks that hold',
              'A friend can set the password, so you can\'t undo them.',
            ),
            (
              AppIcons.lock,
              'Yours alone',
              'No account and no cloud. It stays on your own devices.',
            ),
          ])
            _Point(icon: icon, title: title, text: text),
        ],
      ),
    ),
    if (android) ...[
      (
        art: ArtKind.phone,
        tone: TileTone.trend,
        title: 'Let it see which app is open',
        text:
            'Android asks you to allow this. In the list that opens, choose '
            'FocusTrack and switch it on. It never sees what is inside your '
            'apps.',
        child: const PhoneAccessSettings(others: false),
      ),
      (
        art: ArtKind.shield,
        tone: TileTone.guard,
        title: 'Keep it running',
        text:
            'FocusTrack starts with your phone and works while it is closed. '
            'These make sure Android lets it, and that the blocker works.',
        child: const PhoneAccessSettings(usage: false),
      ),
      (
        art: ArtKind.heart,
        tone: TileTone.body,
        title: 'Add your health',
        text: healthHelp,
        child: const _HealthStep(),
      ),
      (
        art: ArtKind.chart,
        tone: TileTone.time,
        title: 'See it on your PC too',
        text: 'With FocusTrack on your PC, both show the same, live.',
        child: const PhoneSyncSettings(),
      ),
    ] else ...[
      (
        art: ArtKind.shield,
        tone: TileTone.guard,
        title: 'Always on',
        text:
            'It only counts what it sees, so let it start with your PC. It '
            'stays out of the way, near the clock.',
        child: SettingGroup(
          title: 'This PC',
          children: [
            SettingRow(
              title: 'Start with Windows',
              trailing: Switch(
                value: _startWithWindows,
                onChanged: (on) => setState(() => _startWithWindows = on),
              ),
            ),
            const DailyLimitRow(),
          ],
        ),
      ),
      (
        art: ArtKind.phone,
        tone: TileTone.time,
        title: 'Bring your phone',
        text:
            'Install FocusTrack on your phone, turn this on, and type the code '
            'on the phone. Its screen time, walks and sleep show up here, live.',
        child: const PcPhoneSettings(),
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final android = ref.watch(isAndroidProvider);
    final steps = _steps(android);
    final step = steps[_at];
    final last = _at == steps.length - 1;
    final wide = MediaQuery.sizeOf(context).width >= Breakpoint.sidebar;

    final page = SafeArea(
      child: Padding(
        padding: EdgeInsets.all(wide ? 48 : Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Progress(at: _at, count: steps.length),
            const SizedBox(height: Space.xxl),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.normal),
                switchInCurve: Motion.curve,
                switchOutCurve: const Threshold(1),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                child: SingleChildScrollView(
                  key: ValueKey(_at),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!wide) ...[
                        _ArtCard(step, height: 190),
                        const SizedBox(height: Space.xl),
                      ],
                      Semantics(
                        header: true,
                        child: Text(
                          step.title,
                          style: context.text.title.copyWith(fontSize: 30),
                        ),
                      ),
                      const SizedBox(height: Space.s),
                      Text(
                        step.text,
                        style: context.text.muted.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: Space.xxl),
                      ?step.child,
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.l),
            Row(
              children: [
                if (_at > 0)
                  TextButton(
                    onPressed: () => setState(() => _at--),
                    child: const Text('Back'),
                  ),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(128, 46),
                  ),
                  onPressed: last ? _finish : () => setState(() => _at++),
                  child: Text(
                    last
                        ? 'Finish'
                        : _at == 0
                        ? 'Get started'
                        : 'Continue',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: _at == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _at--);
      },
      child: Scaffold(
        body: Backdrop(
          child: wide
              ? Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.l,
                          Space.xs,
                          0,
                          Space.l,
                        ),
                        child: _ArtCard(step),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: page,
                        ),
                      ),
                    ),
                  ],
                )
              : page,
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  final IconData icon;
  final String title, text;
  const _Point({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xl),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.all(Radius.circular(13)),
            ),
            child: Icon(icon, size: 22, color: c.accentText),
          ),
          const SizedBox(width: Space.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.heading),
                Text(text, style: context.text.muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HealthStep extends ConsumerWidget {
  const _HealthStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(healthAccessProvider).valueOrNull;
    return SettingGroup(
      title: 'Health Connect',
      children: [
        SettingRow(
          title: 'Steps, sleep and heart rate',
          detail: 'You choose what to share on the next screen.',
          trailing: access == HealthAccess.ready
              ? Text(
                  'On',
                  style: context.text.bodyStrong.copyWith(
                    color: context.colors.good,
                  ),
                )
              : OutlinedButton(
                  onPressed: () => requestHealth(context),
                  child: Text(
                    access == HealthAccess.missing ? 'Install' : 'Turn on',
                  ),
                ),
        ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  final int at, count;
  const _Progress({required this.at, required this.count});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step ${at + 1} of $count',
    child: Row(
      children: [
        for (var i = 0; i < count; i++)
          Expanded(
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.normal),
              height: 4,
              margin: EdgeInsets.only(right: i == count - 1 ? 0 : 6),
              decoration: BoxDecoration(
                color: i <= at
                    ? context.colors.accent
                    : context.colors.ink.withValues(alpha: 0.12),
                borderRadius: const BorderRadius.all(Radius.circular(2)),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The step's illustration on its colour.
class _ArtCard extends StatelessWidget {
  final _Step step;
  final double? height;
  const _ArtCard(this.step, {this.height});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: Corner.card,
    child: AnimatedContainer(
      duration: Motion.of(context, const Duration(milliseconds: 400)),
      curve: Motion.curve,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [step.tone.from, step.tone.to],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: Ripples()),
          Center(
            child: AnimatedSwitcher(
              duration: Motion.of(context, const Duration(milliseconds: 400)),
              transitionBuilder: (child, t) => FadeTransition(
                opacity: t.drive(CurveTween(curve: const Interval(0, 0.6))),
                child: ScaleTransition(
                  // Only the size may spring past its end, not the opacity.
                  scale: t.drive(
                    Tween(
                      begin: 0.8,
                      end: 1.0,
                    ).chain(CurveTween(curve: Curves.easeOutBack)),
                  ),
                  child: child,
                ),
              ),
              child: Art(
                step.art,
                key: ValueKey(step.art),
                size: height == null ? 260 : 136,
              ),
            ),
          ),
          if (height == null)
            Positioned(
              left: 32,
              top: 32,
              child: Row(
                children: [
                  Image.asset('assets/logo.png', width: 32, height: 32),
                  const SizedBox(width: Space.m),
                  Text(
                    'FocusTrack',
                    style: context.text.title.copyWith(
                      color: Colors.white,
                      fontSize: 22,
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
