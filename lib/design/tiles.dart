import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/tokens.dart';

/// The colour behind everything: a slow glow, never behind small text alone.
///
/// Drawn once as a small picture and stretched. On Windows every gradient the
/// size of the window costs over 150 MB of memory, and this has four.
class Backdrop extends StatefulWidget {
  final Widget child;
  const Backdrop({super.key, required this.child});

  @override
  State<Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<Backdrop> {
  ui.Image? _glow;
  (bool, Color, Color, Size)? _drawnFor;

  ui.Image _glowFor(bool dark, Color top, Color base, Size window) {
    // The longer side is 256; the shape follows the window.
    final size = window.isEmpty ? const Size(1, 1) : window;
    final scale = 256 / size.longestSide;
    final small = Size(
      max(1, (size.width * scale).roundToDouble()),
      max(1, (size.height * scale).roundToDouble()),
    );
    final wanted = (dark, top, base, small);
    if (_drawnFor != wanted) {
      final recorder = ui.PictureRecorder();
      _paintGlow(Canvas(recorder), small, dark: dark, top: top, base: base);
      final picture = recorder.endRecording();
      _glow?.dispose();
      _glow = picture.toImageSync(small.width.toInt(), small.height.toInt());
      picture.dispose();
      _drawnFor = wanted;
    }
    return _glow!;
  }

  @override
  void dispose() {
    _glow?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.colors.canvas),
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RawImage(
            image: _glowFor(
              Theme.of(context).brightness == Brightness.dark,
              context.colors.frame,
              context.colors.canvas,
              MediaQuery.sizeOf(context),
            ),
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
        widget.child,
      ],
    ),
  );
}

void _paintGlow(
  Canvas canvas,
  Size size, {
  required bool dark,
  required Color top,
  required Color base,
}) {
  final all = Offset.zero & size;
  canvas.drawRect(
    all,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [top, base],
        stops: const [0, 0.75],
      ).createShader(all),
  );
  for (final (x, y, r, color) in [
    // Below the very top, which has to match the window's title bar.
    (0.0, 0.42, 0.75, dark ? 0x40214E8F : 0x4DBFD3FF),
    (1.0, 0.55, 0.6, dark ? 0x2B8A5A1E : 0x40FFE2BF),
    (0.35, 1.0, 0.7, dark ? 0x330F5C66 : 0x40BDEBE8),
  ]) {
    final spot = Rect.fromCircle(
      center: Offset(size.width * x, size.height * y),
      radius: size.longestSide * r * 0.6,
    );
    canvas.drawRect(
      all,
      Paint()
        ..shader = RadialGradient(
          colors: [Color(color), Color(color).withValues(alpha: 0)],
        ).createShader(spot),
    );
  }
}

/// A coloured card with an illustration in its top right corner.
class ToneCard extends StatelessWidget {
  final TileTone tone;
  final ArtKind? art;
  final double artSize;
  final Widget child;
  final EdgeInsets padding;
  final BorderRadius radius;
  final VoidCallback? onTap;
  const ToneCard({
    super.key,
    required this.tone,
    required this.child,
    this.art,
    this.artSize = 88,
    this.padding = const EdgeInsets.all(Space.card),
    this.radius = Corner.card,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: tone.to,
    borderRadius: radius,
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tone.from, tone.to],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        hoverColor: Colors.white.withValues(alpha: 0.05),
        highlightColor: Colors.white.withValues(alpha: 0.08),
        child: Stack(
          children: [
            if (art != null)
              Positioned(right: 14, top: 14, child: Art(art!, size: artSize)),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    ),
  );
}

/// Text on a [ToneCard].
abstract final class OnTone {
  /// Keeps words clear of the illustration beside them.
  static const besideArt = EdgeInsets.only(right: 90);
  static const ink = Colors.white;
  static final soft = Colors.white.withValues(alpha: 0.88);
  static TextStyle title(BuildContext c) =>
      c.text.bodyStrong.copyWith(color: ink);
  static TextStyle big(BuildContext c, {double size = 44}) =>
      c.text.display.copyWith(color: ink, fontSize: size, letterSpacing: -1);
  static TextStyle body(BuildContext c) => c.text.body.copyWith(color: soft);
}

/// A square of the home grid: name on top, one number, one line under it.
class StatTile extends StatelessWidget {
  final TileTone tone;
  final ArtKind art;
  final String title;

  /// Null before there is any: then [note] says what will come.
  final String? value;
  final String note;
  final VoidCallback onTap;
  const StatTile({
    super.key,
    required this.tone,
    required this.art,
    required this.title,
    required this.value,
    required this.note,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ToneCard(
    tone: tone,
    art: art,
    artSize: 68,
    padding: const EdgeInsets.all(18),
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 130),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 66),
            child: Text(title, style: OnTone.title(context)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),
              if (value != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value!, style: OnTone.big(context, size: 30)),
                ),
              Text(
                note,
                style: context.text.caption.copyWith(color: OnTone.soft),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// A card whose upper part is coloured and holds the number, with the details
/// on the plain surface below.
class ToneHeadCard extends StatelessWidget {
  final TileTone tone;
  final ArtKind art;
  final Widget head;
  final List<Widget> children;

  /// Opens the topic's own page.
  final VoidCallback? onTap;
  const ToneHeadCard({
    super.key,
    required this.tone,
    required this.art,
    required this.head,
    required this.children,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    borderRadius: Corner.card,
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToneCard(
          tone: tone,
          art: art,
          radius: BorderRadius.zero,
          padding: const EdgeInsets.fromLTRB(
            Space.card,
            Space.l,
            Space.card,
            Space.l,
          ),
          onTap: onTap,
          child: head,
        ),
        if (children.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.card,
              Space.l,
              Space.card,
              Space.l,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
      ],
    ),
  );
}

/// Faint rings around the middle, after the target in the logo.
class Ripples extends CustomPainter {
  /// Where the middle is, as a part of the height.
  final double middle;
  const Ripples({this.middle = 0.5});

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(
        Offset(size.width / 2, size.height * middle),
        size.shortestSide * (0.26 + i * 0.17),
        Paint()..color = Colors.white.withValues(alpha: 0.05),
      );
    }
  }

  @override
  bool shouldRepaint(Ripples old) => old.middle != middle;
}

/// The top of a topic's own page: its illustration in the middle, with the
/// goal as a ring around it.
class TopicHero extends StatelessWidget {
  final TileTone tone;
  final ArtKind art;
  final String? value;
  final String note;
  final double? goal;

  /// Above the illustration, such as a way back.
  final Widget? top;

  /// Below the words, such as a button.
  final Widget? bottom;
  final BorderRadius radius;
  final EdgeInsets padding;
  const TopicHero({
    super.key,
    required this.tone,
    required this.art,
    required this.value,
    required this.note,
    this.goal,
    this.top,
    this.bottom,
    this.radius = Corner.card,
    this.padding = const EdgeInsets.all(Space.xl),
  });

  @override
  Widget build(BuildContext context) {
    final slow = Motion.of(context, const Duration(milliseconds: 700));
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tone.from, tone.to],
          ),
        ),
        child: CustomPaint(
          painter: const Ripples(middle: 0.42),
          child: Padding(
            padding: padding,
            child: Column(
              children: [
                ?top,
                const SizedBox(height: Space.s),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: slow,
                  curve: Motion.curve,
                  builder: (context, t, child) => CustomPaint(
                    painter: goal == null
                        ? null
                        : _GoalArc(goal!.clamp(0.0, 1.0) * t),
                    child: Padding(
                      padding: EdgeInsets.all(goal == null ? 6 : 36),
                      child: Transform.scale(
                        scale: 0.85 + 0.15 * t,
                        child: child,
                      ),
                    ),
                  ),
                  child: Art(art, size: goal == null ? 148 : 116),
                ),
                const SizedBox(height: Space.l),
                if (value != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value!, style: OnTone.big(context)),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Text(
                    note,
                    textAlign: TextAlign.center,
                    style: OnTone.body(context),
                  ),
                ),
                if (bottom != null) ...[
                  const SizedBox(height: Space.l),
                  bottom!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoalArc extends CustomPainter {
  final double value;
  const _GoalArc(this.value);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(7);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.2);
    canvas.drawArc(rect, 0, 6.2832, false, brush);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -1.5708,
        6.2832 * value,
        false,
        brush..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(_GoalArc old) => old.value != value;
}

/// A few supporting numbers side by side, each with its icon.
class Facts extends StatelessWidget {
  final TileTone tone;
  final List<(IconData, String label, String value)> facts;
  const Facts(this.tone, this.facts, {super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark ? Color.lerp(tone.from, Colors.white, 0.45)! : tone.from;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (icon, label, value)) in facts.indexed) ...[
            if (i > 0) const SizedBox(width: Space.m),
            Expanded(
              child: Material(
                color: context.colors.surface,
                borderRadius: Corner.card,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: dark ? 0.2 : 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 18, color: color),
                      ),
                      const SizedBox(height: Space.m),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(value, style: context.text.figure),
                      ),
                      Text(label, style: context.text.caption),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
