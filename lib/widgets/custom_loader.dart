import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Drifting car loader: blue bg par car gol ghoomti hai, side se slide karti hai
/// aur peeche smoke chhodti hai.
class CustomLoader extends StatefulWidget {
  final String? message;
  final Color color; // car ka body color
  final Color accent; // car ki windshield ka color
  final Color bg; // poori screen ka background

  const CustomLoader({
    super.key,
    this.message,
    this.color = const Color(0xFFFFC107),
    this.accent = const Color(0xFF1A237E),
    this.bg = Colors.transparent,
  });

  @override
  State<CustomLoader> createState() => _CustomLoaderState();
}

class _CustomLoaderState extends State<CustomLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: widget.bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 200,
              height: 150,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, child) => CustomPaint(
                  painter: _CarPainter(_c.value, widget.color, widget.accent),
                ),
              ),
            ),
            const SizedBox(height: 14),
            AnimatedBuilder(
              animation: _c,
              builder: (context, child) => Opacity(
                opacity: 0.6 + 0.4 * math.sin(_c.value * math.pi * 2).abs(),
                child: Text(
                  widget.message ?? 'LOADING DATA...',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CarPainter extends CustomPainter {
  final double t; // 0..1 = ek poora chakkar
  final Color body;
  final Color glass;

  _CarPainter(this.t, this.body, this.glass);

  static const double _r = 48; // track ka radius

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final a = t * math.pi * 2;

    // Halka track ring
    canvas.drawCircle(
      c,
      _r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..color = Colors.white.withValues(alpha: 0.08),
    );

    // Smoke: car ke peeche purani positions par gol puff, bade hote aur fade hote hue
    for (var k = 12; k >= 1; k--) {
      final ang = a - k * 0.11;
      final rr = _r + k * 0.9;
      final p = c + Offset(math.cos(ang), math.sin(ang)) * rr;
      canvas.drawCircle(
        p,
        3 + k * 0.9,
        Paint()..color = Colors.white.withValues(alpha: (1 - k / 13) * 0.45),
      );
    }

    // Car: tangent par chalti hai, par nose bahar ki taraf (drift)
    final pos = c + Offset(math.cos(a), math.sin(a)) * _r;
    final slip = 0.65 + math.sin(t * math.pi * 2 * 3) * 0.06;
    final heading = a + math.pi / 2 - slip;

    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.rotate(heading);

    // Shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-15, -6, 34, 18),
        const Radius.circular(6),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );

    // Wheels
    final wheel = Paint()..color = const Color(0xFF111111);
    for (final wx in const [-10.0, 10.0]) {
      for (final wy in const [-10.0, 10.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(wx, wy), width: 8, height: 4),
            const Radius.circular(1.5),
          ),
          wheel,
        );
      }
    }

    // Body
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-17, -8, 34, 16),
        const Radius.circular(6),
      ),
      Paint()..color = body,
    );

    // Windshield + roof
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(2, -6, 7, 12),
        const Radius.circular(2),
      ),
      Paint()..color = glass,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-9, -6, 11, 12),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );

    // Headlights
    final lamp = Paint()..color = const Color(0xFFFFF59D);
    canvas.drawCircle(const Offset(16, -4.5), 1.8, lamp);
    canvas.drawCircle(const Offset(16, 4.5), 1.8, lamp);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CarPainter old) =>
      old.t != t || old.body != body || old.glass != glass;
}