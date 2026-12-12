import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

/// A waiting animation: a car drives along a road, turns around at the end and
/// drives back, again and again.
class CarShuttle extends StatefulWidget {
  const CarShuttle({super.key, required this.asset, this.caption});

  final String asset;
  final String? caption;

  @override
  State<CarShuttle> createState() => _CarShuttleState();
}

class _CarShuttleState extends State<CarShuttle> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      final carW = math.min(240.0, width * .5);
      final carH = carW * 820 / 1400 * 1.0;
      return SizedBox(
        height: carH + 54,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final forward = t < .5;
            final phase = forward ? t * 2 : (1 - t) * 2; // 0..1 and back
            final eased = Curves.easeInOutCubic.transform(phase);
            final x = (width - carW) * eased;
            final bob = math.sin(t * math.pi * 24) * 1.4;
            return Stack(children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 30,
                child: CustomPaint(size: Size(width, 4), painter: _RoadPainter(offset: t * 160 * (forward ? -1 : 1))),
              ),
              Positioned(
                left: x,
                bottom: 30 + bob,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.diagonal3Values(forward ? 1 : -1, 1, 1),
                  child: Image.asset(widget.asset, width: carW, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(Icons.directions_car_filled_rounded, size: carW * .4, color: AppColors.forest)),
                ),
              ),
              if (widget.caption != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Center(child: Text(widget.caption!, style: const TextStyle(color: AppColors.muted, fontSize: 12, letterSpacing: .4))),
                ),
            ]);
          },
        ),
      );
    });
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter({required this.offset});
  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = AppColors.hairline..strokeWidth = 2;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), base);
    final dash = Paint()..color = AppColors.brass.withValues(alpha: .55)..strokeWidth = 2..strokeCap = StrokeCap.round;
    const step = 40.0;
    final shift = offset % step;
    for (double x = shift - step; x < size.width + step; x += step) {
      canvas.drawLine(Offset(x, size.height / 2 + 9), Offset(x + 16, size.height / 2 + 9), dash);
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.offset != offset;
}
