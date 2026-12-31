import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';

/// Simple splash: logo + NOXFLIX text, ~1.8 sec, phir [next] par fade.
class SplashScreen extends StatefulWidget {
  final Widget next;
  const SplashScreen({super.key, required this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Timer(const Duration(milliseconds: 2300), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => widget.next,
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  double _part(double t, double from, double to) =>
      Curves.easeOutCubic.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1900),
          builder: (_, t, __) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                painter: _Ring(_part(t, 0, 0.65)),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Opacity(
                    opacity: _part(t, 0.25, 0.7),
                    child: Transform.scale(
                      scale: 0.7 + 0.3 * _part(t, 0.25, 0.7),
                      child: Image.asset('lib/logo/nox_mark.png',
                          width: 180, height: 180),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              // Naam ek-ek akshar karke aata hai
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(7, (i) {
                  final a = _part(t, 0.45 + i * 0.05, 0.65 + i * 0.05);
                  return Opacity(
                    opacity: a,
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - a)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(
                          'NOXFLIX'[i],
                          style: TextStyle(
                            fontSize: 36,
                            color: i < 3
                                ? Colors.white
                                : const Color(0xFFE50914),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  final double t;
  _Ring(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = const Color(0xFFE50914);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * t, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..color = const Color(0x88E50914)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * t, false, line);
  }

  @override
  bool shouldRepaint(_Ring old) => old.t != t;
}
