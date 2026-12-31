import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Neon ring loader: ghoomta hua gradient arc aur beech me glass dot.
class CustomLoader extends StatefulWidget {
  final String? message;
  final Color color; // arc ka pehla color
  final Color accent; // arc ka doosra color
  final Color bg; // poori screen ka background

  const CustomLoader({
    super.key,
    this.message,
    this.color = AppTheme.primaryNeon,
    this.accent = AppTheme.secondaryNeon,
    this.bg = Colors.transparent,
  });

  @override
  State<CustomLoader> createState() => _CustomLoaderState();
}

class _CustomLoaderState extends State<CustomLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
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
              width: 72,
              height: 72,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, child) => CustomPaint(
                  painter: _RingPainter(_c.value, widget.color, widget.accent),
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

class _RingPainter extends CustomPainter {
  final double t; // 0..1 = ek poora chakkar
  final Color a;
  final Color b;

  _RingPainter(this.t, this.a, this.b);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final rect = Rect.fromCircle(center: c, radius: r);

    // Halka track
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white.withValues(alpha: 0.08),
    );

    // Ghoomta arc: pehle glow, phir tez line
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * math.pi * 2);
    canvas.translate(-c.dx, -c.dy);

    const sweep = math.pi * 1.5;
    final shader = SweepGradient(
      endAngle: sweep,
      colors: [a.withValues(alpha: 0), a, b],
    ).createShader(rect);

    Paint arc(double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..shader = shader;

    canvas.drawArc(rect, 0, sweep, false,
        arc(9)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawArc(rect, 0, sweep, false, arc(4));
    canvas.drawCircle(
      c + Offset(math.cos(sweep), math.sin(sweep)) * r,
      3,
      Paint()..color = Colors.white,
    );
    canvas.restore();

    // Beech ka glass dot (halka pulse)
    final dot = 10 + math.sin(t * math.pi * 2) * 2;
    canvas.drawCircle(
        c, dot, Paint()..color = Colors.white.withValues(alpha: 0.14));
    canvas.drawCircle(
      c,
      dot,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white.withValues(alpha: 0.3),
    );
    canvas.drawCircle(c + const Offset(-3, -3), 2.5,
        Paint()..color = Colors.white.withValues(alpha: 0.7));
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.t != t || old.a != a || old.b != b;
}
