import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';

class FilmCard extends StatelessWidget {
  final ShortFilm film;
  final VoidCallback onTap;

  /// null = screen ke hisaab se (ek row me 3 poore cards)
  final double? width;

  /// Card ke daayein gap (grid me 0 rakho)
  final double gap;

  const FilmCard({
    super.key,
    required this.film,
    required this.onTap,
    this.width,
    this.gap = 10,
  });

  /// Row me 3 cards poore dikhane wali width
  static double widthFor(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return (w - 32 - 20) / 3;
  }

  /// Poster + neeche ka text milake total height (purana ratio: 145 wide = 258 poster)
  static double heightFor(double width) => width * (258 / 145) + 48;

  /// Row / list ki height
  static double rowHeight(BuildContext context) =>
      heightFor(widthFor(context));

  static final BoxDecoration _pill = BoxDecoration(
    color: const Color(0x99000000),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: AppTheme.glassEdge),
  );

  @override
  Widget build(BuildContext context) {
    final w = width ?? widthFor(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: w,
        margin: EdgeInsets.only(right: gap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(1.3), // neon gradient border
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppTheme.primaryNeon.withValues(alpha: 0.8),
                      Colors.white.withValues(alpha: 0.08),
                      AppTheme.secondaryNeon.withValues(alpha: 0.7),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CachedNetworkImage(
                          imageUrl: film.thumbnailUrl,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(
                            color: AppTheme.surfaceDark,
                          ),
                          errorWidget: (context, url, error) => Container(
                            color: AppTheme.surfaceDark,
                            child: const Icon(Icons.movie,
                                color: AppTheme.textMuted),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.black.withOpacity(0.85),
                              ],
                              begin: Alignment.center,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ),
                      if (film.isTrending)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color:
                              AppTheme.secondaryNeon.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'HOT',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: _pill,
                          child: Row(children: [
                            const Icon(Icons.star_rounded,
                                color: AppTheme.accentGold, size: 11),
                            const SizedBox(width: 2),
                            Text(film.rating.toString(),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 10)),
                          ]),
                        ),
                      ),
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: _pill,
                          child: Text(
                            film.duration,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      // Play icon yahan se hata diya
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              film.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    film.creator,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.95, 0.95));
  }
}