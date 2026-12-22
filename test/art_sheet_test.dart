import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/tokens.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

void main() {
  test('white text can be read on every coloured tile', () {
    for (final t in TileTone.values) {
      expect(_contrast(Colors.white, t.from), greaterThan(4.5), reason: t.name);
      expect(_contrast(Colors.white, t.to), greaterThan(4.5), reason: t.name);
    }
  });

  testWidgets('every illustration draws', (tester) async {
    const tones = {
      ArtKind.clock: TileTone.time,
      ArtKind.moon: TileTone.sleep,
      ArtKind.steps: TileTone.move,
      ArtKind.mug: TileTone.rest,
      ArtKind.shield: TileTone.guard,
      ArtKind.heart: TileTone.body,
      ArtKind.phone: TileTone.time,
      ArtKind.chart: TileTone.trend,
    };
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          child: Wrap(
            textDirection: TextDirection.ltr,
            children: [
              for (final k in ArtKind.values)
                Container(
                  color: tones[k]!.from,
                  padding: const EdgeInsets.all(10),
                  child: Art(k, size: 180),
                ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final folder = Platform.environment['SCREENSHOTS'];
    if (folder == null) return;
    await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first,
          )
          .toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/art.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
