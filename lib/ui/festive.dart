import 'dart:math' as math;

import 'package:flutter/material.dart';

class _Flake {
  const _Flake(this.x, this.phase, this.radius, this.speed, this.sway, this.opacity);
  final double x, phase, radius, opacity;
  final int speed, sway;
}

class SnowLayer extends StatefulWidget {
  const SnowLayer({super.key});
  @override
  State<SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<SnowLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  late final List<_Flake> _flakes = () {
    final random = math.Random(2026);
    return [
      for (var index = 0; index < 70; index++)
        _Flake(random.nextDouble(), random.nextDouble(), 1.2 + random.nextDouble() * 2.6,
            3 + random.nextInt(5), 1 + random.nextInt(4), .35 + random.nextDouble() * .55),
    ];
  }();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _SnowPainter(_controller, _flakes)),
      );
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.animation, this.flakes) : super(repaint: animation);
  final Animation<double> animation;
  final List<_Flake> flakes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final flake in flakes) {
      final time = animation.value;
      final y = ((time * flake.speed + flake.phase) % 1) * (size.height + 20) - 10;
      final x = (flake.x + math.sin(2 * math.pi * (time * flake.sway + flake.phase)) * .015) * size.width;
      paint.color = Colors.white.withValues(alpha: flake.opacity);
      canvas.drawCircle(Offset(x, y), flake.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => false;
}

class ChristmasLights extends StatefulWidget {
  const ChristmasLights({super.key});
  @override
  State<ChristmasLights> createState() => _ChristmasLightsState();
}

class _ChristmasLightsState extends State<ChristmasLights> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 22,
        width: double.infinity,
        child: CustomPaint(painter: _LightsPainter(_controller)),
      );
}

class _LightsPainter extends CustomPainter {
  _LightsPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  static const _colors = [Color(0xFFFF4D5E), Color(0xFF2ECC71), Color(0xFFFFC857), Color(0xFF4F8CFF)];

  @override
  void paint(Canvas canvas, Size size) {
    const count = 14;
    final wire = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()..moveTo(0, 3);
    for (var index = 0; index < count; index++) {
      final start = size.width * index / count;
      final end = size.width * (index + 1) / count;
      path.quadraticBezierTo((start + end) / 2, 11, end, 3);
    }
    canvas.drawPath(path, wire);
    for (var index = 0; index < count; index++) {
      final center = size.width * (index + .5) / count;
      final color = _colors[index % _colors.length];
      final glow = .45 + .55 * (.5 + .5 * math.sin(2 * math.pi * (animation.value + index / count)));
      canvas.drawCircle(
        Offset(center, 12),
        7,
        Paint()
          ..color = color.withValues(alpha: glow * .35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(Offset(center, 11), 3.6, Paint()..color = color.withValues(alpha: .35 + .65 * glow));
    }
  }

  @override
  bool shouldRepaint(covariant _LightsPainter oldDelegate) => false;
}
