import 'dart:math';

import 'package:flutter/material.dart';
import 'package:focustrack/design/tokens.dart';

/// One bar per day or hour, split into coloured parts from the bottom up.
class DayBars extends StatefulWidget {
  /// Under each bar. Leave some empty to choose which show; otherwise they
  /// are thinned to fit, always keeping the last.
  final List<String> labels;

  /// For each bar, the parts and their colours.
  final List<List<(Color, int)>> parts;
  final double height;

  /// The values are plain numbers, such as steps, not milliseconds.
  final bool count;

  /// A dashed line across the chart.
  final int? targetMs;
  final void Function(int index)? onTap;

  /// Shown under the chart until a bar is pointed at.
  final String hint;
  final String Function(int index) describe;

  const DayBars({
    super.key,
    required this.labels,
    required this.parts,
    required this.describe,
    this.hint = '',
    this.height = 200,
    this.targetMs,
    this.onTap,
    this.count = false,
  });

  @override
  State<DayBars> createState() => _DayBarsState();
}

class _DayBarsState extends State<DayBars> {
  int? _hover;

  @override
  Widget build(BuildContext context) {
    final peak = widget.parts
        .map((p) => p.fold(0, (sum, part) => sum + part.$2))
        .followedBy([widget.targetMs ?? 0])
        .reduce(max);
    final (top, step) = widget.count ? countAxisFor(peak) : axisFor(peak);
    final count = widget.labels.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            const axis = 40.0;
            final slot = (box.maxWidth - axis) / count;
            return SizedBox(
              height: widget.height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BarsPainter(
                        labels: widget.labels,
                        parts: widget.parts,
                        topMs: top,
                        stepMs: step,
                        axisWidth: axis,
                        colors: context.colors,
                        style: context.text.caption.copyWith(
                          fontSize: 12,
                          fontFamily: DefaultTextStyle.of(
                            context,
                          ).style.fontFamily,
                        ),
                        targetMs: widget.targetMs,
                        hover: _hover,
                        isCount: widget.count,
                      ),
                    ),
                  ),
                  for (var i = 0; i < count; i++)
                    Positioned(
                      left: axis + slot * i,
                      width: slot,
                      top: 0,
                      bottom: 0,
                      child: Semantics(
                        button: widget.onTap != null,
                        label: widget.describe(i),
                        child: MouseRegion(
                          cursor: widget.onTap == null
                              ? MouseCursor.defer
                              : SystemMouseCursors.click,
                          onEnter: (_) => setState(() => _hover = i),
                          onExit: (_) => setState(
                            () => _hover = _hover == i ? null : _hover,
                          ),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              // On a touch screen the first tap reads the
                              // bar, the second opens the day.
                              if (_hover == i) {
                                widget.onTap?.call(i);
                              } else {
                                setState(() => _hover = i);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: Space.xs),
        SizedBox(
          height: 20,
          child: Text(
            _hover == null || _hover! >= count
                ? widget.hint
                : widget.describe(_hover!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.caption.copyWith(
              color: _hover == null ? null : context.colors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

/// A round axis top and step (both ms) for a peak value.
(int, int) axisFor(int peakMs) {
  const minute = 60000, hour = 3600000;
  for (final step in [
    minute * 5,
    minute * 15,
    minute * 30,
    hour,
    hour * 2,
    hour * 4,
    hour * 6,
  ]) {
    if (peakMs <= step * 4) {
      return (max(1, (peakMs / step).ceil()) * step, step);
    }
  }
  return (hour * 24, hour * 6);
}

/// The same for plain numbers.
(int, int) countAxisFor(int peak) {
  for (var unit = 25; ; unit *= 10) {
    for (final step in [unit, unit * 2, unit * 4]) {
      if (peak <= step * 4) return (max(1, (peak / step).ceil()) * step, step);
    }
  }
}

class _BarsPainter extends CustomPainter {
  final List<String> labels;
  final List<List<(Color, int)>> parts;
  final int topMs, stepMs;
  final double axisWidth;
  final FtColors colors;
  final TextStyle style;
  final int? targetMs;
  final int? hover;
  final bool isCount;

  _BarsPainter({
    required this.isCount,
    required this.labels,
    required this.parts,
    required this.topMs,
    required this.stepMs,
    required this.axisWidth,
    required this.colors,
    required this.style,
    required this.targetMs,
    required this.hover,
  });

  TextPainter _text(String s, {TextStyle? as}) => TextPainter(
    text: TextSpan(text: s, style: as ?? style),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const top = 10.0;
    final base = size.height - 24;
    double yOf(num ms) => base - (base - top) * ms / topMs;
    final grid = Paint()
      ..color = colors.line
      ..strokeWidth = 1;

    for (var ms = 0; ms <= topMs; ms += stepMs) {
      final y = yOf(ms).roundToDouble() + 0.5;
      canvas.drawLine(Offset(axisWidth, y), Offset(size.width, y), grid);
      final hours = ms / 3600000;
      final label = _text(
        isCount
            ? (ms >= 1000
                  ? '${(ms / 1000).toStringAsFixed(ms % 1000 == 0 ? 0 : 1)}k'
                  : '$ms')
            : topMs <= 3600000
            ? '${ms ~/ 60000}m'
            : '${hours == hours.roundToDouble() ? hours.round() : hours}h',
      );
      label.paint(canvas, Offset(0, y - label.height / 2));
    }

    final slot = (size.width - axisWidth) / labels.length;
    final thin = !labels.contains('');
    final barWidth = min(24.0, slot * 0.62);
    final every = (44 / slot).ceil();
    for (var i = 0; i < labels.length; i++) {
      final centre = axisWidth + slot * (i + 0.5);
      if (hover == i) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              centre - slot / 2 + 1,
              top - 6,
              centre + slot / 2 - 1,
              base,
            ),
            const Radius.circular(6),
          ),
          Paint()..color = colors.raised.withValues(alpha: 0.7),
        );
      }
      final shown = parts[i].where((p) => p.$2 > 0).toList();
      var sum = 0;
      for (final (n, part) in shown.indexed) {
        final bottomY = yOf(sum) - (n == 0 ? 0 : 1);
        sum += part.$2;
        final isTop = n == shown.length - 1;
        final topY = yOf(sum) + (isTop ? 0 : 1);
        if (bottomY - topY < 0.5) continue;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(
              centre - barWidth / 2,
              topY,
              centre + barWidth / 2,
              bottomY,
            ),
            topLeft: isTop ? Corner.mark : Radius.zero,
            topRight: isTop ? Corner.mark : Radius.zero,
          ),
          Paint()..color = part.$1,
        );
      }
      if (labels[i].isNotEmpty &&
          (!thin || (labels.length - 1 - i) % every == 0)) {
        final label = _text(labels[i]);
        final x = min(centre - label.width / 2, size.width - label.width);
        label.paint(canvas, Offset(x, base + 6));
      }
    }

    final target = targetMs;
    if (target != null && target > 0 && target <= topMs) {
      final y = yOf(target);
      final paint = Paint()
        ..color = colors.inkMuted
        ..strokeWidth = 1.5;
      for (var x = axisWidth; x < size.width; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(min(x + 6, size.width), y), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.parts != parts ||
      old.hover != hover ||
      old.colors != colors ||
      old.targetMs != targetMs;
}
