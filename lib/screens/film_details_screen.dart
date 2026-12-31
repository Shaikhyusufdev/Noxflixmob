import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/film_row.dart';
import 'player_screen.dart';
import '../widgets/ad_interstitial.dart';
import '../widgets/share_bar.dart';


class FilmDetailsScreen extends StatefulWidget {
  final ShortFilm film;

  const FilmDetailsScreen({super.key, required this.film});

  @override
  State<FilmDetailsScreen> createState() => _FilmDetailsScreenState();
}

class _FilmDetailsScreenState extends State<FilmDetailsScreen> {
  List<ShortFilm> _relatedFilms = [];

  @override
  void initState() {
    super.initState();
    _loadRelated();
  }

  void _loadRelated() async {
    final films = await ApiService.getFilmsByCategory(widget.film.category);
    if (mounted) {
      setState(() {
        _relatedFilms = films.where((f) => f.id != widget.film.id).toList();
      });
    }
  }

  void _playFilm(ShortFilm filmToPlay) {
    playWithAd(context, PlayerScreen(film: filmToPlay));
  }

  @override
  Widget build(BuildContext context) {
    final film = widget.film;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          // Glass Sliver AppBar with Hero Image
          SliverAppBar(
            expandedHeight: 340,
            pinned: true,
            backgroundColor: AppTheme.background,
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: GlassCard(
                onTap: () => Navigator.of(context).pop(),
                blur: 15,
                opacity: 0.3,
                padding: const EdgeInsets.all(6),
                borderRadius: BorderRadius.circular(12),
                borderColor: Colors.white24,
                child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                children: [
                  // Banner Image
                  Positioned.fill(
                    child: CachedNetworkImage(
                      imageUrl: film.bannerUrl,
                      fit: BoxFit.cover,
                    ),
                  ),

                  // Dark Vignette Gradient
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withOpacity(0.4),
                            Colors.transparent,
                            AppTheme.background,
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.5, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Center Play Glow Button
                  Center(
                    child: GestureDetector(
                      onTap: () => _playFilm(film),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.primaryNeon,
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryNeon.withOpacity(0.6),
                              blurRadius: 25,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.black,
                          size: 42,
                        ),
                      ),
                    ),
                  ).animate().scale(duration: 400.ms, curve: Curves.easeOutBack),
                ],
              ),
            ),
          ),

          // Film Info & Synopsis Body
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title & Year
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          film.title,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GlassCard(
                        blur: 10,
                        opacity: 0.2,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        borderColor: AppTheme.primaryNeon,
                        child: Text(
                          film.year,
                          style: const TextStyle(
                            color: AppTheme.primaryNeon,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ).animate().fadeIn(duration: 300.ms),

                  const SizedBox(height: 8),

                  // Badges: Category, Rating, Duration
                  Row(
                    children: [
                      const Icon(Icons.star_rounded, color: AppTheme.accentGold, size: 18),
                      const SizedBox(width: 4),
                      Text(
                        '${film.rating} / 5.0',
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Text(
                          film.category,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '• ${film.duration}',
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ).animate().fadeIn(duration: 400.ms, delay: 100.ms),

                  const SizedBox(height: 16),

                  // Watch Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(25),
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryNeon, Color(0xFF00B0FF)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryNeon.withOpacity(0.4),
                            blurRadius: 15,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ElevatedButton.icon(
                        onPressed: () => _playFilm(film),
                        icon: const Icon(Icons.play_circle_fill_rounded, color: Colors.black, size: 24),
                        label: const Text(
                          'START WATCHING SHORTS',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                        ),
                      ),
                    ),
                  ).animate().fadeIn(duration: 500.ms, delay: 200.ms),

                  const SizedBox(height: 20),

                  // Creator Info Card
                  GlassCard(
                    blur: 15,
                    opacity: 0.2,
                    padding: const EdgeInsets.all(14),
                    borderRadius: BorderRadius.circular(14),
                    borderColor: Colors.white12,
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppTheme.primaryNeon.withOpacity(0.2),
                          child: const Icon(Icons.movie_creation_rounded, color: AppTheme.primaryNeon),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Short Film Creator',
                                style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                              ),
                              Text(
                                film.creator,
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryNeon.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.primaryNeon.withOpacity(0.3)),
                          ),
                          child: const Text(
                            'VERIFIED',
                            style: TextStyle(
                              color: AppTheme.primaryNeon,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Synopsis Header
                  const Text(
                    'Synopsis',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    film.description,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),

                  // Share + Copy link
                  const SizedBox(height: 14),
                  ShareBar(film: film),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),

          // Related Films Row
          if (_relatedFilms.isNotEmpty)
            SliverToBoxAdapter(
              child: FilmRow(
                title: 'More in ${film.category}',
                films: _relatedFilms,
                onFilmTap: (related) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => FilmDetailsScreen(film: related),
                    ),
                  );
                },
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 30)),
        ],
      ),
    );
  }
}