import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

class HeroBanner extends StatelessWidget {
  final ShortFilm film;
  final VoidCallback onPlayPressed;
  final VoidCallback onInfoPressed;

  const HeroBanner({
    super.key,
    required this.film,
    required this.onPlayPressed,
    required this.onInfoPressed,
  });

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;

    return SizedBox(
      height: screenHeight * 0.48,
      width: double.infinity,
      child: Stack(
        children: [
          // Background Image with Cached Image
          Positioned.fill(
            child: CachedNetworkImage(
              imageUrl: film.bannerUrl,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(color: AppTheme.surfaceDark),
              errorWidget: (context, url, error) => Container(
                color: AppTheme.surfaceDark,
                child: const Icon(Icons.movie, size: 50, color: AppTheme.textMuted),
              ),
            ),
          ),

          // Vignette & Dark Gradient Overlay for Glass Visibility
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.background,
                    Colors.black.withOpacity(0.3),
                    Colors.black.withOpacity(0.7),
                    AppTheme.background,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.3, 0.7, 1.0],
                ),
              ),
            ),
          ),

          // Content Box at Bottom of Hero
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Category Tag & Rating Pill
                Row(
                  children: [
                    GlassCard(
                      blur: 10,
                      opacity: 0.3,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      borderColor: AppTheme.primaryNeon,
                      child: Text(
                        film.category.toUpperCase(),
                        style: const TextStyle(
                          color: AppTheme.primaryNeon,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, color: AppTheme.accentGold, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          film.rating.toString(),
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '• ${film.duration}',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.2, end: 0),

                const SizedBox(height: 8),

                // Film Title
                Text(
                  film.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    shadows: [
                      Shadow(color: Colors.black, blurRadius: 10),
                    ],
                  ),
                ).animate().fadeIn(duration: 500.ms, delay: 100.ms).slideY(begin: 0.2, end: 0),

                const SizedBox(height: 6),

                // Creator & Description snippet
                Text(
                  'Directed by ${film.creator}',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ).animate().fadeIn(duration: 600.ms, delay: 200.ms),

                const SizedBox(height: 14),

                // Action Buttons Row (Play & Info)
                Row(
                  children: [
                    // Watch Now Glowing Button
                    Expanded(
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          gradient: const LinearGradient(
                            colors: [AppTheme.primaryNeon, Color(0xFF00B0FF)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryNeon.withOpacity(0.5),
                              blurRadius: 15,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          onPressed: onPlayPressed,
                          icon: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 26),
                          label: const Text(
                            'WATCH NOW',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Info Glass Button
                    GlassCard(
                      onTap: onInfoPressed,
                      blur: 15,
                      opacity: 0.3,
                      borderRadius: BorderRadius.circular(24),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      borderColor: Colors.white24,
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: AppTheme.textPrimary, size: 20),
                          SizedBox(width: 6),
                          Text(
                            'Details',
                            style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ).animate().fadeIn(duration: 700.ms, delay: 300.ms).scale(begin: const Offset(0.95, 0.95)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
