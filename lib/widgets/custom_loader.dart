import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Morphing Infinity loader: circleA -> infinity -> circleB -> infinity -> circleA
/// with glowing neon gradient, soft halo pulse, and a traveling spark dot.
class CustomLoader extends StatefulWidget {
  final String? message;
  final Color color;
  final Color accent;
  final Color bg;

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
    duration: const Duration(milliseconds: 5000),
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
              width: 116,
              height: 116,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, child) => CustomPaint(
                  painter: _MorphingInfinityPainter(
                    _c.value,
                    widget.color,
                    widget.accent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            AnimatedBuilder(
              animation: _c,
              builder: (context, child) {
                final pulse = 0.58 + 0.42 * math.sin(_c.value * math.pi * 4).abs();
                return Opacity(
                  opacity: pulse,
                  child: Text(
                    widget.message ?? 'LOADING...',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.8,
                      shadows: [
                        Shadow(color: Color(0x6600E5FF), blurRadius: 10),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MorphingInfinityPainter extends CustomPainter {
  final double t; // 0..1
  final Color a;
  final Color b;

  _MorphingInfinityPainter(this.t, this.a, this.b);

  // Control points in 24x24 space matching the MorphingInfinity SVG keyframes:
  // Each keyframe has: start (x,y) + 4 cubic Bezier segments (c1x, c1y, c2x, c2y, ex, ey)
  static const _circleA = <double>[
    12, 8,
    14.21, 8, 16, 9.79, 16, 12,
    16, 14.21, 14.21, 16, 12, 16,
    9.79, 16, 8, 14.21, 8, 12,
    8, 9.79, 9.79, 8, 12, 8,
  ];

  static const _infinity = <double>[
    12, 12,
    14, 8.5, 19, 8.5, 19, 12,
    19, 15.5, 14, 15.5, 12, 12,
    10, 8.5, 5, 8.5, 5, 12,
    5, 15.5, 10, 15.5, 12, 12,
  ];

  static const _circleB = <double>[
    12, 16,
    14.21, 16, 16, 14.21, 16, 12,
    16, 9.79, 14.21, 8, 12, 8,
    9.79, 8, 8, 9.79, 8, 12,
    8, 14.21, 9.79, 16, 12, 16,
  ];

  static List<double> _lerpFrame(List<double> p, List<double> q, double u) {
    final e = Curves.easeInOut.transform(u);
    return List<double>.generate(p.length, (i) => p[i] + (q[i] - p[i]) * e);
  }

  Path _buildPath(Size size) {
    List<double> pts;
    if (t < 0.25) {
      pts = _lerpFrame(_circleA, _infinity, t / 0.25);
    } else if (t < 0.5) {
      pts = _lerpFrame(_infinity, _circleB, (t - 0.25) / 0.25);
    } else if (t < 0.75) {
      pts = _lerpFrame(_circleB, _infinity, (t - 0.5) / 0.25);
    } else {
      pts = _lerpFrame(_infinity, _circleA, (t - 0.75) / 0.25);
    }

    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final path = Path()..moveTo(pts[0] * sx, pts[1] * sy);
    for (var i = 2; i < pts.length; i += 6) {
      path.cubicTo(
        pts[i] * sx, pts[i + 1] * sy,
        pts[i + 2] * sx, pts[i + 3] * sy,
        pts[i + 4] * sx, pts[i + 5] * sy,
      );
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 4);

    // Subtle pulsing glass halo backdrop
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          a.withValues(alpha: 0.14 + 0.08 * pulse),
          b.withValues(alpha: 0.06 * pulse),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.48));
    canvas.drawCircle(center, size.width * 0.48, haloPaint);

    final path = _buildPath(size);
    final strokeW = size.width * 0.055; // crisp ~1.5 scaled on 24x24

    // Rotating gradient shader across the morphing stroke
    final angle = t * math.pi * 2;
    final grad = LinearGradient(
      begin: Alignment(math.cos(angle), math.sin(angle)),
      end: Alignment(-math.cos(angle), -math.sin(angle)),
      colors: [a, Colors.white, b, a],
      stops: const [0.0, 0.35, 0.7, 1.0],
    ).createShader(Offset.zero & size);

    // Soft outer neon glow
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW * 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9)
      ..shader = grad;
    canvas.drawPath(path, glowPaint);

    // Crisp main morphing stroke
    final mainPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = grad;
    canvas.drawPath(path, mainPaint);

    // Traveling glowing spark comet along the path
    final metrics = path.computeMetrics().toList();
    if (metrics.isNotEmpty) {
      final m = metrics.first;
      final d = ((t * 2.0) % 1.0) * m.length;
      final tangent = m.getTangentForOffset(d);
      if (tangent != null) {
        canvas.drawCircle(
          tangent.position,
          strokeW * 1.45,
          Paint()
            ..color = a.withValues(alpha: 0.75)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        canvas.drawCircle(
          tangent.position,
          strokeW * 0.65,
          Paint()..color = Colors.white,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MorphingInfinityPainter old) =>
      old.t != t || old.a != a || old.b != b;
}
