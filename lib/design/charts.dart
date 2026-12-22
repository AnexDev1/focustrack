import 'dart:math';

import 'package:flutter/material.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/usage_group.dart';

/// Parts of a whole around a total. Always shown next to a list that names
/// the parts, so colour never carries the meaning alone.
class Donut extends StatelessWidget {
  final List<(Color, int)> parts;
  final Widget child;
  final double size;
  const Donut({
    super.key,
    required this.parts,
    required this.child,
    this.size = 148,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Motion.of(context, const Duration(milliseconds: 500)),
    curve: Motion.curve,
    builder: (context, t, child) => CustomPaint(
      size: Size.square(size),
      painter: _ArcPainter(parts, context.colors.raised, 16, t),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    ),
    child: child,
  );
}

/// How much of a limit is used, or of a goal is reached.
class LimitRing extends StatelessWidget {
  final double value;
  final Widget child;
  final double size;

  /// Reaching the end is good.
  final bool isGoal;

  /// On a coloured card, where only white can be read.
  final bool onTone;
  const LimitRing({
    super.key,
    required this.value,
    required this.child,
    this.size = 92,
    this.isGoal = false,
    this.onTone = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0.0, 1.0)),
      duration: Motion.of(context, const Duration(milliseconds: 500)),
      curve: Motion.curve,
      builder: (context, v, child) => CustomPaint(
        painter: _ArcPainter(
          [
            (
              onTone
                  ? Colors.white
                  : isGoal
                  ? (value >= 1 ? c.good : c.accent)
                  : (value > 1 ? c.bad : c.accent),
              (v * 10000).round(),
            ),
            (Colors.transparent, ((1 - v) * 10000).round()),
          ],
          onTone ? Colors.white.withValues(alpha: 0.24) : c.raised,
          9,
          1,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(child: child),
        ),
      ),
      child: child,
    );
  }
}

class _ArcPainter extends CustomPainter {
  final List<(Color, int)> parts;
  final Color track;
  final double width, progress;
  const _ArcPainter(this.parts, this.track, this.width, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawArc(rect, 0, 2 * pi, false, brush..color = track);

    final shown = [
      for (final p in parts)
        if (p.$2 > 0) p,
    ];
    final total = shown.fold(0, (sum, p) => sum + p.$2);
    if (total == 0) return;
    brush.strokeCap = StrokeCap.round;
    // Round ends reach past the arc by half its width, so each part gives up
    // that much, and a little more to leave a gap.
    final cap = width / (rect.width);
    final gap = shown.length == 1 ? 0.0 : cap + 1.5 / rect.width;
    var from = -pi / 2;
    for (final (color, value) in shown) {
      final sweep = 2 * pi * value / total * progress;
      if (color.a > 0) {
        if (shown.length == 1) {
          canvas.drawArc(rect, from, sweep, false, brush..color = color);
        } else {
          canvas.drawArc(
            rect,
            from + min(gap, sweep / 2),
            max(0.001, sweep - 2 * gap),
            false,
            brush..color = color,
          );
        }
      }
      from += sweep;
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.parts != parts || old.progress != progress || old.track != track;
}

/// A change in percent: an arrow, a number, and a colour that only repeats
/// what they say.
class DeltaChip extends StatelessWidget {
  final int percent;
  final String meaning;

  /// For steps more is good; for screen time less is.
  final bool moreIsGood;
  final bool onTone;
  const DeltaChip(
    this.percent, {
    super.key,
    required this.meaning,
    this.moreIsGood = false,
    this.onTone = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = onTone
        ? Colors.white
        : (percent > 0) == moreIsGood
        ? c.good
        : c.bad;
    return Tooltip(
      message: meaning,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: onTone ? 0.2 : 0.11),
          borderRadius: const BorderRadius.all(Radius.circular(20)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              percent > 0 ? AppIcons.up : AppIcons.down,
              size: 13,
              color: color,
              semanticLabel: percent > 0 ? 'Up' : 'Down',
            ),
            const SizedBox(width: 3),
            Text(
              '${percent.abs()}%',
              style: context.text.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row of rounded bars to pick from, one of them chosen.
class PillBars extends StatelessWidget {
  final List<String> labels;
  final List<int> values;
  final int selected;
  final String Function(int i) describe;
  final ValueChanged<int> onTap;

  /// The accent colour when left out.
  final Color? color;
  final double width;
  const PillBars({
    super.key,
    required this.labels,
    required this.values,
    required this.selected,
    required this.describe,
    required this.onTap,
    this.color,
    this.width = 26,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = this.color ?? c.accent;
    final peak = max(1, values.reduce(max));
    const height = 104.0;
    return Row(
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            child: Tooltip(
              message: describe(i),
              child: Semantics(
                button: true,
                selected: i == selected,
                child: InkWell(
                  borderRadius: Corner.control,
                  onTap: () => onTap(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        Container(
                          width: width,
                          height: height,
                          alignment: Alignment.bottomCenter,
                          decoration: BoxDecoration(
                            color: c.raised,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(9),
                            ),
                          ),
                          child: AnimatedContainer(
                            duration: Motion.of(context, Motion.normal),
                            curve: Motion.curve,
                            width: width,
                            height: values[i] == 0
                                ? 0
                                : max(10, height * values[i] / peak),
                            decoration: BoxDecoration(
                              color: i == selected
                                  ? color
                                  : Color.lerp(c.raised, color, 0.4),
                              borderRadius: const BorderRadius.all(
                                Radius.circular(9),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          style: context.text.caption.copyWith(
                            color: i == selected ? c.ink : null,
                            fontWeight: i == selected ? FontWeight.w600 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The span from low to high in each hour, for heart rate.
class RangeBars extends StatelessWidget {
  final Map<int, (int, int)> hours;
  final String unit;
  const RangeBars(this.hours, {super.key, required this.unit});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final low = hours.values.map((v) => v.$1).reduce(min) ~/ 10 * 10;
    final high = (hours.values.map((v) => v.$2).reduce(max) + 9) ~/ 10 * 10;
    const height = 96.0;
    double y(int v) => height * (high - v) / max(1, high - low);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 34,
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$high', style: context.text.caption),
              Text('$low', style: context.text.caption),
            ],
          ),
        ),
        for (var h = 0; h < 24; h++)
          Expanded(
            child: Tooltip(
              message: hours[h] == null
                  ? ''
                  : '${formatMinute(context, h * 60)}: '
                        '${hours[h]!.$1} to ${hours[h]!.$2} $unit',
              child: Column(
                children: [
                  SizedBox(
                    height: height,
                    width: double.infinity,
                    child: hours[h] == null
                        ? null
                        : Stack(
                            alignment: Alignment.topCenter,
                            children: [
                              Positioned(
                                top: min(y(hours[h]!.$2), height - 6),
                                child: Container(
                                  width: 6,
                                  height: max(
                                    6,
                                    y(hours[h]!.$1) - y(hours[h]!.$2),
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.group(UsageGroup.leisure),
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(3),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  SizedBox(
                    height: 20,
                    child: h % 6 == 0
                        ? OverflowBox(
                            maxWidth: 60,
                            child: Text(
                              formatMinute(context, h * 60),
                              maxLines: 1,
                              style: context.text.caption,
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Goals as rings inside each other, like the target in the logo.
class GoalRings extends StatelessWidget {
  final List<(Color, double)> rings;
  final double size;
  const GoalRings(this.rings, {super.key, this.size = 124});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Motion.of(context, const Duration(milliseconds: 700)),
    curve: Motion.curve,
    builder: (context, t, _) =>
        CustomPaint(size: Size.square(size), painter: _RingsPainter(rings, t)),
  );
}

class _RingsPainter extends CustomPainter {
  final List<(Color, double)> rings;
  final double progress;
  const _RingsPainter(this.rings, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * 0.105;
    for (final (i, (color, value)) in rings.indexed) {
      final rect = (Offset.zero & size).deflate(
        width / 2 + i * (width + size.width * 0.03),
      );
      final brush = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width;
      canvas.drawArc(
        rect,
        0,
        2 * pi,
        false,
        brush..color = color.withValues(alpha: 0.2),
      );
      final sweep = 2 * pi * value.clamp(0.0, 1.0) * progress;
      if (sweep <= 0) continue;
      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(-pi / 2);
      final own = Rect.fromCircle(center: Offset.zero, radius: rect.width / 2);
      canvas.drawArc(
        own,
        0,
        sweep,
        false,
        brush
          ..color = color
          ..shader = SweepGradient(
            colors: [Color.lerp(color, Colors.black, 0.18)!, color, color],
            stops: [0, (sweep / (2 * pi)).clamp(0.01, 1.0), 1],
          ).createShader(own),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) =>
      old.progress != progress || old.rings != rings;
}
