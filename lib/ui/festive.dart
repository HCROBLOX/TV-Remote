import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/season.dart';

/// Chiều cao dải trang trí dưới AppBar.
const kFestiveStripHeight = 30.0;

class _Flake {
  _Flake(this.x, this.phase, this.r, this.k, this.m, this.o, this.c);
  final double x, phase, r, o;
  final int k, m, c; // số vòng rơi / số lần lắc trong 60 giây (số nguyên để lặp mượt), chỉ số màu
}

/// Tuyết (Giáng sinh) hoặc cánh hoa mai (Tết) rơi nhẹ phủ lên toàn app, không chặn cảm ứng.
class SnowLayer extends StatefulWidget {
  const SnowLayer({super.key, this.kind = Festive.christmas});
  final Festive kind;
  @override
  State<SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<SnowLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  late final List<_Flake> _flakes = () {
    final r = math.Random(2026);
    return [
      for (var i = 0; i < 70; i++)
        _Flake(r.nextDouble(), r.nextDouble(), 1.4 + r.nextDouble() * 2.8, 3 + r.nextInt(5), 1 + r.nextInt(4),
            .45 + r.nextDouble() * .5, r.nextInt(3)),
    ];
  }();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SnowPainter(_c, _flakes, widget.kind == Festive.tet),
        ),
      );
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.t, this.flakes, this.petals) : super(repaint: t);
  final Animation<double> t;
  final List<_Flake> flakes;
  final bool petals;
  static const _petalColors = [Color(0xFFFFC857), Color(0xFFFF8FB1), Color(0xFFFFE08A)];

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    final time = t.value;
    for (final f in flakes) {
      final y = ((time * f.k + f.phase) % 1.0) * (size.height + 20) - 10;
      final x = (f.x + math.sin(2 * math.pi * (time * f.m + f.phase)) * .015) * size.width;
      p.color = (petals ? _petalColors[f.c] : Colors.white).withValues(alpha: f.o);
      if (petals) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(2 * math.pi * (time * f.m + f.phase));
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: f.r * 2.6, height: f.r * 1.6), p);
        canvas.restore();
      } else {
        canvas.drawCircle(Offset(x, y), f.r, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => old.petals != petals;
}

/// Dây đèn Giáng sinh nhấp nháy hoặc đèn lồng đỏ đung đưa (Tết), đặt dưới AppBar.
class FestiveStrip extends StatefulWidget {
  const FestiveStrip({super.key, required this.kind});
  final Festive kind;
  @override
  State<FestiveStrip> createState() => _FestiveStripState();
}

class _FestiveStripState extends State<FestiveStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: kFestiveStripHeight,
        width: double.infinity,
        child: CustomPaint(
          painter: widget.kind == Festive.tet ? _LanternPainter(_c) : _LightsPainter(_c),
        ),
      );
}

class _LightsPainter extends CustomPainter {
  _LightsPainter(this.t) : super(repaint: t);
  final Animation<double> t;
  static const _colors = [Color(0xFFFF4D5E), Color(0xFF2ECC71), Color(0xFFFFC857), Color(0xFF4F8CFF)];

  @override
  void paint(Canvas canvas, Size size) {
    const n = 14;
    final wire = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()..moveTo(0, 3);
    for (var i = 0; i < n; i++) {
      final x0 = size.width * i / n;
      final x1 = size.width * (i + 1) / n;
      path.quadraticBezierTo((x0 + x1) / 2, 11, x1, 3);
    }
    canvas.drawPath(path, wire);

    for (var i = 0; i < n; i++) {
      final cx = size.width * (i + .5) / n;
      final c = _colors[i % _colors.length];
      final glow = .45 + .55 * (.5 + .5 * math.sin(2 * math.pi * (t.value + i / n)));
      canvas.drawCircle(
        Offset(cx, 12),
        7,
        Paint()
          ..color = c.withValues(alpha: glow * .35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(Offset(cx, 11), 3.6, Paint()..color = c.withValues(alpha: .35 + .65 * glow));
    }
  }

  @override
  bool shouldRepaint(covariant _LightsPainter old) => false;
}

class _LanternPainter extends CustomPainter {
  _LanternPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 6;
    final gold = Paint()..color = const Color(0xFFFFC857);
    final string = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1;
    for (var i = 0; i < n; i++) {
      final cx = size.width * (i + .5) / n;
      final sway = math.sin(2 * math.pi * (t.value + i / n)) * 2.5;
      final lx = cx + sway;
      canvas.drawLine(Offset(cx, 0), Offset(lx, 6), string);
      canvas.drawCircle(
        Offset(lx, 16),
        11,
        Paint()
          ..color = const Color(0xFFFF3B30).withValues(alpha: .28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(lx, 16), width: 15, height: 17), const Radius.circular(7)),
        Paint()..color = const Color(0xFFE02B20),
      );
      canvas.drawRect(Rect.fromCenter(center: Offset(lx, 7.5), width: 7, height: 2.5), gold);
      canvas.drawRect(Rect.fromCenter(center: Offset(lx, 25), width: 7, height: 2.5), gold);
      canvas.drawLine(Offset(lx, 25), Offset(lx, 29), gold..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(covariant _LanternPainter old) => false;
}
