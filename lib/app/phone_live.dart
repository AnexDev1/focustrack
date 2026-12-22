import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/other_device.dart';
import 'package:focustrack/app/ticker_text.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/usage_views.dart';

/// Whether the other device's numbers are live, and what it shows now.
class OtherLiveLine extends ConsumerWidget {
  /// White, on a coloured card.
  final bool onTone;
  const OtherLiveLine({super.key, this.onTone = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = onTone ? Colors.white : context.colors.ink;
    final soft = context.text.caption.copyWith(
      color: onTone ? Colors.white : null,
    );
    final other = ref.watch(otherDeviceProvider);
    if (other == null || !other.live) {
      final seen = other?.seen;
      return Text(
        seen == null
            ? 'Not connected'
            : 'Last update ${ago(context, seen, DateTime.now())}',
        style: soft,
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LiveDot(),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            other.app ??
                (other.idle == 'In use'
                    ? 'Live'
                    : 'Live, ${other.idle.toLowerCase()}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.caption.copyWith(
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (other.since != null) ...[
          const SizedBox(width: 6),
          TickerText(other.since!, style: soft),
        ],
      ],
    );
  }
}

/// What the connected device is doing. Opens its day.
class OtherLiveCard extends ConsumerWidget {
  final Color? color;
  final BorderRadius radius;
  final EdgeInsets padding;
  const OtherLiveCard({
    super.key,
    this.color,
    this.radius = Corner.control,
    this.padding = const EdgeInsets.all(Space.m),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final other = ref.watch(otherDeviceProvider);
    if (other == null || !other.live) return const SizedBox.shrink();
    final phone = ref.watch(isAndroidProvider);
    return Material(
      color: color ?? c.raised,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          ref.read(deviceProvider.notifier).state = phone
              ? 'desktop'
              : 'mobile';
          ref.read(selectedDayProvider.notifier).state = null;
          ref.read(tabProvider.notifier).state = AppTab.today;
        },
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      other.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption,
                    ),
                  ),
                  const SizedBox(width: Space.s),
                  const LiveDot(),
                ],
              ),
              const SizedBox(height: Space.xs),
              Row(
                children: [
                  if (other.app != null)
                    AppIcon(other.app!, size: 20)
                  else
                    Icon(
                      phone ? AppIcons.computer : AppIcons.phone,
                      size: 18,
                      color: c.inkMuted,
                    ),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text(
                      other.app ?? other.idle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyStrong,
                    ),
                  ),
                  if (other.since != null)
                    TickerText(other.since!, style: context.text.duration),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LiveDot extends StatelessWidget {
  const LiveDot({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Live',
    child: Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: context.colors.good,
        shape: BoxShape.circle,
      ),
    ),
  );
}
