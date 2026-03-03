import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:jws_alarm/src/services/digital_ink_platform.dart';

class DigitalInkPadController {
  VoidCallback? _clear;

  void clear() => _clear?.call();
}

class DigitalInkPad extends StatefulWidget {
  const DigitalInkPad({
    super.key,
    required this.onChanged,
    this.controller,
    this.strokeWidth = 6,
    this.strokeColor,
    this.backgroundColor,
  });

  final ValueChanged<List<List<DigitalInkPoint>>> onChanged;
  final DigitalInkPadController? controller;
  final double strokeWidth;
  final Color? strokeColor;
  final Color? backgroundColor;

  @override
  State<DigitalInkPad> createState() => _DigitalInkPadState();
}

class _DigitalInkPadState extends State<DigitalInkPad> {
  final List<List<DigitalInkPoint>> _strokes = <List<DigitalInkPoint>>[];
  int? _activePointer;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      widget.controller!._clear = clear;
    }
  }

  @override
  void didUpdateWidget(covariant DigitalInkPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._clear = null;
      widget.controller?._clear = clear;
    }
  }

  @override
  void dispose() {
    widget.controller?._clear = null;
    super.dispose();
  }

  void clear() {
    setState(() {
      _strokes.clear();
      _revision++;
    });
    widget.onChanged(List<List<DigitalInkPoint>>.unmodifiable(_strokes));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final strokeColor = widget.strokeColor ?? cs.onSurface;
    final bg = widget.backgroundColor ?? cs.surface;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: bg,
        child: Listener(
          onPointerDown: (e) {
            if (_activePointer != null) return;
            _activePointer = e.pointer;
            final local = e.localPosition;
            setState(() {
              _strokes.add(<DigitalInkPoint>[
                DigitalInkPoint(x: local.dx, y: local.dy, t: e.timeStamp.inMilliseconds),
              ]);
              _revision++;
            });
            widget.onChanged(List<List<DigitalInkPoint>>.unmodifiable(_strokes));
          },
          onPointerMove: (e) {
            if (_activePointer != e.pointer) return;
            if (_strokes.isEmpty) return;
            final local = e.localPosition;
            final last = _strokes.last.isEmpty ? null : _strokes.last.last;
            if (last != null) {
              final dx = local.dx - last.x;
              final dy = local.dy - last.y;
              // 너무 촘촘한 포인트는 제거(노이즈/과부하 감소)
              if ((dx * dx + dy * dy) < 0.5) return;
            }
            setState(() {
              _strokes.last.add(DigitalInkPoint(x: local.dx, y: local.dy, t: e.timeStamp.inMilliseconds));
              _revision++;
            });
            widget.onChanged(List<List<DigitalInkPoint>>.unmodifiable(_strokes));
          },
          onPointerUp: (e) {
            if (_activePointer != e.pointer) return;
            _activePointer = null;
          },
          onPointerCancel: (e) {
            if (_activePointer != e.pointer) return;
            _activePointer = null;
          },
          child: CustomPaint(
            painter: _InkPainter(
              strokes: _strokes,
              revision: _revision,
              strokeColor: strokeColor,
              strokeWidth: widget.strokeWidth,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter({
    required this.strokes,
    required this.revision,
    required this.strokeColor,
    required this.strokeWidth,
  });

  final List<List<DigitalInkPoint>> strokes;
  final int revision;
  final Color strokeColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.x, stroke.first.y);
      for (var i = 1; i < stroke.length; i++) {
        final prev = stroke[i - 1];
        final cur = stroke[i];
        final dx = cur.x - prev.x;
        final dy = cur.y - prev.y;
        if ((dx * dx + dy * dy) < 0.5) continue;
        path.lineTo(cur.x, cur.y);
      }
      canvas.drawPath(path, p);
    }

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = strokeColor.withValues(alpha: 0.18);
    final rect = Offset.zero & size;
    canvas.drawRect(rect.deflate(math.max(0.5, border.strokeWidth / 2)), border);
  }

  @override
  bool shouldRepaint(covariant _InkPainter oldDelegate) {
    return oldDelegate.revision != revision ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

