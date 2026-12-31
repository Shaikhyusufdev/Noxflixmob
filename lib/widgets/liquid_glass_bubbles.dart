import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Individual floating Liquid Glass category bubbles over the Hero cover.
/// - No outer bar container: each category is its own blurred glass bubble.
/// - Taller, horizontally scrollable.
/// - Tap gives a liquid scale ripple and transitions the selected bubble to dark liquid glass.
class LiquidGlassBubbles extends StatelessWidget {
  final List<String> items;
  final String selected;
  final ValueChanged<String> onSelected;
  final EdgeInsetsGeometry padding;
  final double height;

  const LiquidGlassBubbles({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: 14),
    this.height = 46,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: padding,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final label = items[i];
          return _GlassBubble(
            label: label,
            selected: label == selected,
            onTap: () => onSelected(label),
          );
        },
      ),
    );
  }
}

class _GlassBubble extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _GlassBubble({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_GlassBubble> createState() => _GlassBubbleState();
}

class _GlassBubbleState extends State<_GlassBubble> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.selected;
    final radius = BorderRadius.circular(24);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.90 : (on ? 1.03 : 1.0),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: on
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                    BoxShadow(
                      color: AppTheme.primaryNeon.withValues(alpha: 0.25),
                      blurRadius: 12,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: on
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xE605080F),
                            const Color(0xD90A101C),
                            AppTheme.primaryNeon.withValues(alpha: 0.14),
                          ],
                        )
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: _pressed ? 0.34 : 0.24),
                            Colors.white.withValues(alpha: _pressed ? 0.16 : 0.10),
                            Colors.black.withValues(alpha: 0.18),
                          ],
                        ),
                  border: Border.all(
                    color: on
                        ? AppTheme.primaryNeon.withValues(alpha: 0.85)
                        : Colors.white.withValues(alpha: _pressed ? 0.55 : 0.36),
                    width: on ? 1.3 : 1.0,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Specular top liquid highlight
                    Positioned(
                      top: 2,
                      left: 4,
                      right: 4,
                      height: 1.4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.white.withValues(alpha: on ? 0.45 : 0.65),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Text(
                      widget.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: on ? Colors.white : Colors.white.withValues(alpha: 0.96),
                        fontSize: 13.5,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                        letterSpacing: 0.25,
                        shadows: const [
                          Shadow(
                            color: Color(0x88000000),
                            blurRadius: 6,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
