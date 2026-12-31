import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

class HeroBannerSlider extends StatefulWidget {
  final List<ShortFilm> films;
  final Function(ShortFilm) onPlayPressed;
  final Function(ShortFilm) onInfoPressed;

  const HeroBannerSlider({
    super.key,
    required this.films,
    required this.onPlayPressed,
    required this.onInfoPressed,
  });

  @override
  State<HeroBannerSlider> createState() => _HeroBannerSliderState();
}

class _HeroBannerSliderState extends State<HeroBannerSlider> {
  late PageController _pageController;
  int _currentPage = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (widget.films.isEmpty) return;
      if (_currentPage < widget.films.length - 1) {
        _currentPage++;
      } else {
        _currentPage = 0;
      }
      if (_pageController.hasClients) {
        _pageController.animateToPage(
          _currentPage,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.films.isEmpty) return const SizedBox.shrink();

    final screenHeight = MediaQuery.of(context).size.height;

    return SizedBox(
      height: screenHeight * 0.62,
      width: double.infinity,
      child: Stack(
        children: [
          // PageView Carousel
          PageView.builder(
            controller: _pageController,
            onPageChanged: (page) {
              setState(() {
                _currentPage = page;
              });
            },
            itemCount: widget.films.length,
            itemBuilder: (context, index) {
              final film = widget.films[index];
              return Stack(
                children: [
                  // Poster Image
                  Positioned.fill(
                    child: CachedNetworkImage(
                      imageUrl: ('${film.id}'.startsWith('ani_') && film.thumbnailUrl.isNotEmpty)
                          ? film.thumbnailUrl
                          : film.bannerUrl,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      placeholder: (context, url) => Container(color: AppTheme.surfaceDark),
                      errorWidget: (context, url, error) => Container(color: AppTheme.surfaceDark),
                    ),
                  ),

                  // Dark Vignette Gradient Overlay
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.6),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.8),
                            AppTheme.background,
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.35, 0.75, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Content Box at Bottom Left
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Badges Row: SHORT FILM • HIN • NEW
                        Row(
                          children: [
                            Text(
                              film.category.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                film.audioTag,
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (film.isNew) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.secondaryNeon,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'NEW',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: 8),

                        // Title
                        Text(
                          film.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),

                        const SizedBox(height: 6),

                        // Meta Row (Year • ★ Rating)
                        Row(
                          children: [
                            Text(
                              film.year,
                              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                            ),
                            const SizedBox(width: 8),
                            const Text('•', style: TextStyle(color: AppTheme.textMuted)),
                            const SizedBox(width: 8),
                            const Icon(Icons.star_rounded, color: AppTheme.accentGold, size: 16),
                            const SizedBox(width: 4),
                            Text(
                              film.rating.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Buttons Row: Play & My List
                        Row(
                          children: [
                            // White Play Button
                            ElevatedButton.icon(
                              onPressed: () => widget.onPlayPressed(film),
                              icon: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 24),
                              label: const Text(
                                'Play',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),

                            const SizedBox(width: 12),

                            // My List Button
                            GlassCard(
                              onTap: () => widget.onInfoPressed(film),
                              blur: 10,
                              opacity: 0.25,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              borderRadius: BorderRadius.circular(8),
                              borderColor: Colors.white24,
                              child: const Row(
                                children: [
                                  Icon(Icons.bookmark_outline_rounded, color: Colors.white, size: 18),
                                  SizedBox(width: 6),
                                  Text(
                                    'My List',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),



          // Slider Counter Indicator (e.g. 01 ----- 05)
          Positioned(
            right: 16,
            bottom: 28,
            child: Row(
              children: [
                Text(
                  (currentPageString),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 30,
                  height: 2,
                  color: Colors.white38,
                ),
                Text(
                  (totalPageString),
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get currentPageString => (_currentPage + 1).toString().padLeft(2, '0');
  String get totalPageString => widget.films.length.toString().padLeft(2, '0');
}
