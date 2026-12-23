import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A horizontal moving sine wave used as a compact loading placeholder.
class LoadingWave extends StatefulWidget {
  const LoadingWave({
    super.key,
    required this.color,
    required this.width,
    required this.height,
    this.strokeWidth,
    this.periods = 1.0,
  });

  final Color color;
  final double width;
  final double height;
  final double? strokeWidth;
  final double periods;

  @override
  State<LoadingWave> createState() => _LoadingWaveState();
}

class _LoadingWaveState extends State<LoadingWave>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _animation.value = 0;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(widget.width, widget.height),
      painter: _LoadingWavePainter(
        color: widget.color,
        phase: _animation,
        strokeWidth: widget.strokeWidth ?? widget.height * 0.09,
        periods: widget.periods,
      ),
    );
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }
}

class _LoadingWavePainter extends CustomPainter {
  _LoadingWavePainter({
    required this.color,
    required this.phase,
    required this.strokeWidth,
    required this.periods,
  }) : super(repaint: phase);

  final Color color;
  final Animation<double> phase;
  final double strokeWidth;
  final double periods;

  @override
  void paint(Canvas canvas, Size size) {
    final segments = (20 * periods).round().clamp(24, 128);
    final path = Path();
    for (var i = 0; i <= segments; i++) {
      final t = i / segments;
      final x = size.width * t;
      final y =
          size.height *
          (0.5 + 0.12 * math.sin(2 * math.pi * (t * periods - phase.value)));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _LoadingWavePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.phase != phase ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.periods != periods;
}
