import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_blocker.dart';
import 'package:focustrack/services/desktop_blocker.dart';
import 'package:focustrack/services/windows_desktop.dart';

/// The phone's apps that can be blocked: package -> name.
final phoneAppsProvider = FutureProvider<Map<String, String>>(
  (ref) async => ref.watch(isAndroidProvider)
      ? await AndroidBlocker.launchableApps()
      : const {},
);

/// The icon of an app by name, or null if there is none. The paired device
/// has sent its own; the one on screen goes first, as some names are on both.
final appIconProvider = FutureProvider.family<ui.Image?, String>((
  ref,
  app,
) async {
  final own = ref.watch(isAndroidProvider) ? 'mobile' : 'desktop';
  final fromOther = ref.watch(_otherIconProvider(app).future);
  final fromHere = ref.watch(_ownIconProvider(app).future);
  return ref.watch(deviceProvider) == own
      ? await fromHere ?? await fromOther
      : await fromOther ?? await fromHere;
});

final _otherIconProvider = FutureProvider.family<ui.Image?, String>((
  ref,
  app,
) async {
  ref.watch(iconRevisionProvider);
  final store = ref.watch(iconStoreProvider.future);
  try {
    final png = await (await store).read(app);
    return png == null ? null : await decodeImageFromList(png);
  } on Exception {
    // A damaged picture is no reason to show less than the first letter.
    return null;
  }
});

final _ownIconProvider = FutureProvider.family<ui.Image?, String>((
  ref,
  app,
) async {
  if (ref.watch(isAndroidProvider)) {
    final apps = await ref.watch(phoneAppsProvider.future);
    for (final e in apps.entries) {
      if (e.value != app) continue;
      final png = await AndroidBlocker.icon(e.key);
      return png == null ? null : await decodeImageFromList(png);
    }
    return null;
  }
  final path = ref.watch(appPathsProvider.select((p) => p[app]));
  return path == null ? null : WindowsDesktop.icon(path);
});

/// An app's own icon, or its first letter where there is none.
class AppIcon extends ConsumerWidget {
  final String app;
  final double size;
  const AppIcon(this.app, {super.key, this.size = 32});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image = ref.watch(appIconProvider(app)).valueOrNull;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: image != null
            ? RawImage(image: image, filterQuality: FilterQuality.medium)
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: context.colors.raised,
                  borderRadius: BorderRadius.circular(size / 4),
                ),
                child: Center(
                  child: Text(
                    app.isEmpty ? '' : app.characters.first.toUpperCase(),
                    textScaler: TextScaler.noScaling,
                    style: context.text.bodyStrong.copyWith(
                      fontSize: size * 0.44,
                      height: 1,
                      color: context.colors.inkMuted,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
