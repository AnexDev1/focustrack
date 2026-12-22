import 'dart:async';

import 'package:flutter/material.dart';

/// Time since [start], counting up every second.
class TickerText extends StatefulWidget {
  final DateTime start;
  final TextStyle style;
  const TickerText(this.start, {super.key, required this.style});

  @override
  State<TickerText> createState() => _TickerTextState();
}

class _TickerTextState extends State<TickerText> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DateTime.now().difference(widget.start);
    String two(int n) => n.toString().padLeft(2, '0');
    return Text(
      t.inHours > 0
          ? '${t.inHours}:${two(t.inMinutes % 60)}:${two(t.inSeconds % 60)}'
          : '${two(t.inMinutes)}:${two(t.inSeconds % 60)}',
      style: widget.style,
    );
  }
}
