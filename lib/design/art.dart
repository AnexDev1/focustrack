import 'dart:math';

import 'package:flutter/material.dart';

/// FocusTrack's own illustrations: soft, glossy objects lit from the top left.
/// Drawn in code, so they are sharp at any size and need no image files.
enum ArtKind { clock, moon, steps, mug, shield, heart, phone, chart }

class Art extends StatelessWidget {
  final ArtKind kind;
  final double size;
  const Art(this.kind, {super.key, this.size = 120});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(size: Size.square(size), painter: _ArtPainter(kind)),
    ),
  );
}

class _ArtPainter extends CustomPainter {
  final ArtKind kind;
  const _ArtPainter(this.kind);

  @override
  void paint(Canvas canvas, Size size) {
    // Everything below is drawn on a 100 by 100 grid.
    canvas.save();
    canvas.scale(size.width / 100);
    switch (kind) {
      case ArtKind.clock:
        _clock(canvas);
      case ArtKind.moon:
        _moon(canvas);
      case ArtKind.steps:
        _steps(canvas);
      case ArtKind.mug:
        _mug(canvas);
      case ArtKind.shield:
        _shield(canvas);
      case ArtKind.heart:
        _heart(canvas);
      case ArtKind.phone:
        _phone(canvas);
      case ArtKind.chart:
        _chart(canvas);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.kind != kind;

  /// A solid with volume: shadow below, light from the top left, a darker
  /// lower edge and a soft shine.
  void _solid(
    Canvas canvas,
    Path path,
    List<Color> colors, {
    double shadow = 5,
    double shine = 0.55,
  }) {
    final box = path.getBounds();
    if (shadow > 0) {
      canvas.drawPath(
        path.shift(Offset(shadow * 0.3, shadow)),
        Paint()
          ..color = const Color(0x55000022)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.7, -1),
          end: const Alignment(0.7, 1),
          colors: colors,
        ).createShader(box),
    );
    canvas.save();
    canvas.clipPath(path);
    // Inner shade along the lower right, light along the upper left.
    final edge = max(1.5, box.shortestSide * 0.08);
    canvas.drawPath(
      path.shift(Offset(-edge * 0.7, -edge * 0.9)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = edge * 1.6
        ..color = Color.lerp(
          colors.last,
          Colors.black,
          0.35,
        )!.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, edge * 0.8),
    );
    canvas.drawPath(
      path.shift(Offset(edge * 0.25, edge * 0.35)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = edge * 0.7
        ..color = Colors.white.withValues(alpha: shine)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, edge * 0.4),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: box.topLeft + Offset(box.width * 0.34, box.height * 0.2),
        width: box.width * 0.5,
        height: box.height * 0.24,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: shine * 0.5)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          box.shortestSide * 0.09,
        ),
    );
    canvas.restore();
  }

  static Path _oval(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static Path _round(double l, double t, double w, double h, double r) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
    );

  void _sparkle(Canvas canvas, double x, double y, double r) {
    final path = Path()..moveTo(x, y - r);
    for (var i = 0; i < 4; i++) {
      final a = -pi / 2 + (i + 1) * pi / 2;
      path.quadraticBezierTo(x, y, x + r * cos(a), y + r * sin(a));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x99FFFFFF)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.4),
    );
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  void _clock(Canvas canvas) {
    _solid(canvas, _oval(50, 50, 42), const [
      Color(0xFFBFD8FF),
      Color(0xFF6C93FF),
      Color(0xFF3B4FE0),
    ]);
    final face = _oval(50, 50, 32);
    canvas.drawPath(
      face,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          radius: 1.1,
          colors: [Colors.white, Color(0xFFDDE6FF), Color(0xFFB4C4FA)],
        ).createShader(face.getBounds()),
    );
    // The part of the hour that has gone by.
    canvas.drawArc(
      const Rect.fromLTRB(25, 25, 75, 75),
      -pi / 2,
      pi * 0.72,
      true,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x66FFB35C), Color(0x99FF7A3D)],
        ).createShader(const Rect.fromLTRB(25, 25, 75, 75)),
    );
    final hand = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5
      ..color = const Color(0xFF26337F);
    canvas.drawLine(const Offset(50, 50), const Offset(50, 29), hand);
    canvas.drawLine(
      const Offset(50, 50),
      const Offset(63.5, 63),
      hand..color = const Color(0xFFFF6A32),
    );
    _solid(
      canvas,
      _oval(50, 50, 4.6),
      const [Colors.white, Color(0xFFD5DDF8)],
      shadow: 1,
      shine: 0.2,
    );
  }

  void _moon(Canvas canvas) {
    final moon = Path.combine(
      PathOperation.difference,
      _oval(50, 54, 38),
      _oval(71, 40, 32),
    );
    _solid(canvas, moon, const [
      Color(0xFFF3ECFF),
      Color(0xFFB7A2FF),
      Color(0xFF6A4FE0),
    ], shadow: 6);
    canvas.save();
    canvas.clipPath(moon);
    for (final (x, y, r) in [
      (27.0, 50.0, 5.0),
      (36.0, 72.0, 6.5),
      (55.0, 82.0, 4.0),
    ]) {
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = const Color(0x33402A9A),
      );
      canvas.drawCircle(
        Offset(x + 1, y + 1.2),
        r * 0.86,
        Paint()..color = const Color(0x55E6DBFF),
      );
    }
    canvas.restore();
    _sparkle(canvas, 70, 30, 13);
    _sparkle(canvas, 88, 55, 6);
    _sparkle(canvas, 52, 14, 5);
  }

  void _steps(Canvas canvas) {
    void sole(double x, double y, double angle, bool left) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      if (!left) canvas.scale(-1, 1);
      final front = Path()
        ..moveTo(-3, 6)
        ..cubicTo(-13, 0, -16, -17, -9, -27)
        ..cubicTo(-3, -35, 11, -33, 13, -20)
        ..cubicTo(14.5, -10, 12, 1, 9, 7)
        ..cubicTo(6, 9, 0, 9, -3, 6)
        ..close();
      final heel = Path()
        ..moveTo(-3.5, 13)
        ..cubicTo(0, 11, 6, 11, 9, 13)
        ..cubicTo(11, 21, 10, 30, 3.5, 30.5)
        ..cubicTo(-3.5, 30.5, -5, 20, -3.5, 13)
        ..close();
      const colors = [Color(0xFFF7FFD9), Color(0xFFB9F07A), Color(0xFF4FB04A)];
      _solid(canvas, front, colors, shadow: 4);
      _solid(canvas, heel, colors, shadow: 4);
      final tread = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x552C7A33);
      for (var i = 0; i < 3; i++) {
        final ty = -20.0 + i * 8;
        canvas.drawPath(
          Path()
            ..moveTo(-6, ty)
            ..quadraticBezierTo(1.5, ty - 4, 8, ty),
          tread,
        );
      }
      canvas.restore();
    }

    sole(32, 63, -0.12, true);
    sole(68, 40, 0.22, false);
  }

  void _mug(Canvas canvas) {
    final steam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xAAFFFFFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
    for (final x in [34.0, 50.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, 30)
          ..cubicTo(x - 9, 22, x + 9, 16, x, 6),
        steam,
      );
    }
    const colors = [Color(0xFFFFF3DE), Color(0xFFFFC98A), Color(0xFFF08A3C)];
    final handle = Path.combine(
      PathOperation.difference,
      _round(58, 46, 30, 32, 15),
      _round(65, 53, 16, 18, 8),
    );
    _solid(canvas, handle, colors);
    final body = Path()
      ..moveTo(14, 40)
      ..lineTo(72, 40)
      ..lineTo(72, 68)
      ..cubicTo(72, 84, 62, 91, 43, 91)
      ..cubicTo(24, 91, 14, 84, 14, 68)
      ..close();
    _solid(canvas, body, colors, shadow: 6);
    const rim = Rect.fromLTRB(14, 32.5, 72, 47.5);
    canvas.drawOval(rim, Paint()..color = const Color(0xFFFFF8EC));
    final coffee = rim.deflate(3.4);
    canvas.drawOval(
      coffee,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF7A3E1E), Color(0xFFB56A35)],
        ).createShader(coffee),
    );
  }

  static Path _shieldPath(double inset) {
    final i = inset;
    return Path()
      ..moveTo(50, 7 + i)
      ..cubicTo(60, 15 + i, 72, 19 + i, 85 - i, 19 + i)
      ..cubicTo(88 - i, 52, 78 - i, 79 - i, 50, 94 - i * 1.2)
      ..cubicTo(22 + i, 79 - i, 12 + i, 52, 15 + i, 19 + i)
      ..cubicTo(28, 19 + i, 40, 15 + i, 50, 7 + i)
      ..close();
  }

  void _shield(Canvas canvas) {
    _solid(canvas, _shieldPath(0), const [
      Color(0xFFFFE3F6),
      Color(0xFFD79BFF),
      Color(0xFF8A46E0),
    ], shadow: 6);
    _solid(
      canvas,
      _shieldPath(9),
      const [Color(0xFFB46CFF), Color(0xFF7B3FE0), Color(0xFF4B22A8)],
      shadow: 0,
      shine: 0.3,
    );
    canvas.drawPath(
      Path()
        ..moveTo(40, 48)
        ..lineTo(40, 41)
        ..arcToPoint(const Offset(60, 41), radius: const Radius.circular(10))
        ..lineTo(60, 48),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFFF3E6FF),
    );
    _solid(
      canvas,
      _round(33, 46, 34, 26, 7),
      const [Colors.white, Color(0xFFEBD8FF), Color(0xFFC49BFA)],
      shadow: 3,
      shine: 0.3,
    );
    final key = Paint()..color = const Color(0xFF5A2BB8);
    canvas.drawCircle(const Offset(50, 56.5), 3.6, key);
    canvas.drawPath(_round(48.3, 57, 3.4, 9, 1.7), key);
  }

  void _heart(Canvas canvas) {
    final heart = Path()
      ..moveTo(50, 90)
      ..cubicTo(30, 75, 8, 58, 8, 35)
      ..cubicTo(8, 18, 21, 10, 31, 10)
      ..cubicTo(40, 10, 47, 15, 50, 23)
      ..cubicTo(53, 15, 60, 10, 69, 10)
      ..cubicTo(79, 10, 92, 18, 92, 35)
      ..cubicTo(92, 58, 70, 75, 50, 90)
      ..close();
    _solid(canvas, heart, const [
      Color(0xFFFFD0E4),
      Color(0xFFFF6FA8),
      Color(0xFFD01F66),
    ], shadow: 6);
    canvas.drawPath(
      Path()
        ..moveTo(20, 47)
        ..lineTo(36, 47)
        ..lineTo(43, 33)
        ..lineTo(53, 62)
        ..lineTo(60, 47)
        ..lineTo(80, 47),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  void _phone(Canvas canvas) {
    canvas.save();
    canvas.translate(50, 50);
    canvas.rotate(0.2);
    canvas.translate(-50, -50);
    _solid(canvas, _round(25, 6, 50, 88, 12), const [
      Color(0xFFE3F8FF),
      Color(0xFF7CC9EA),
      Color(0xFF2B7FB0),
    ], shadow: 6);
    final glass = _round(29.5, 10.5, 41, 79, 8.5);
    canvas.drawPath(
      glass,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF173B78), Color(0xFF0B1636)],
        ).createShader(glass.getBounds()),
    );
    canvas.drawCircle(
      const Offset(50, 17),
      1.8,
      Paint()..color = const Color(0xFF05070F),
    );
    for (final (i, h) in [18.0, 30.0, 24.0, 38.0].indexed) {
      canvas.drawPath(
        _round(35.5 + i * 8, 76 - h, 5, h, 2.5),
        Paint()
          ..color = i == 3 ? const Color(0xFF6BE3FF) : const Color(0x886BE3FF),
      );
    }
    canvas.restore();
  }

  void _chart(Canvas canvas) {
    for (final (x, h, colors) in const [
      (10.0, 40.0, [Color(0xFFD6FFF6), Color(0xFF63DCC4), Color(0xFF16907F)]),
      (39.0, 62.0, [Color(0xFFD9F3FF), Color(0xFF62C1F5), Color(0xFF1B78BE)]),
      (68.0, 84.0, [Color(0xFFFFF4CF), Color(0xFFFFCB57), Color(0xFFEE8F1D)]),
    ]) {
      _solid(canvas, _round(x, 94 - h, 23, h, 9), colors);
    }
  }
}
