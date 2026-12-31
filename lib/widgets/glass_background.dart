import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Har page ke peeche soft lehrein, taaki glass panels dikhein.
class GlassBackground extends StatelessWidget {
  final Widget child;
  const GlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppTheme.background,
        child: child,
      );
}

/// Har MaterialPageRoute ko apne aap background milta hai.
class GlassPageTransitions extends PageTransitionsBuilder {
  const GlassPageTransitions();

  @override
  Widget buildTransitions<T>(route, context, animation, secondary, child) =>
      const ZoomPageTransitionsBuilder().buildTransitions(route, context,
          animation, secondary, GlassBackground(child: child));
}
