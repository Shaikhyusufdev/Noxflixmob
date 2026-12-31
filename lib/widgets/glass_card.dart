import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class GlassCard extends StatelessWidget {
  final Widget child;
  final double blur;
  final double opacity;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;
  final VoidCallback? onTap;
  final bool useBlur; // lambi list me false rakho (scroll smooth rahega)

  const GlassCard({
    super.key,
    required this.child,
    this.blur = AppTheme.glassBlur,
    this.opacity = 0.14,
    this.borderRadius,
    this.padding,
    this.margin,
    this.borderColor,
    this.onTap,
    this.useBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(20);

    Widget glass = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: opacity),
            Colors.white.withValues(alpha: opacity * 0.35),
            AppTheme.primaryNeon.withValues(alpha: opacity * 0.45),
          ],
          stops: const [0, 0.6, 1],
        ),
        border: Border.all(color: borderColor ?? AppTheme.glassEdge),
      ),
      child: Stack(
        children: [
          // Upar ki patli chamak
          const Positioned(
            top: 0,
            left: 16,
            right: 16,
            height: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    AppTheme.glassHighlight,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Padding(padding: padding ?? const EdgeInsets.all(12), child: child),
        ],
      ),
    );

    if (useBlur) {
      glass = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: glass,
      );
    }

    Widget card = Container(
      margin: margin,
      child: ClipRRect(borderRadius: radius, child: glass),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: AppTheme.primaryNeon.withValues(alpha: 0.2),
          child: card,
        ),
      );
    }

    return card;
  }
}
