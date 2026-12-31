import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';
import 'film_card.dart';

class FilmRow extends StatelessWidget {
  final String title;
  final List<ShortFilm> films;
  final Function(ShortFilm) onFilmTap;
  final VoidCallback? onSeeAllTap;

  const FilmRow({
    super.key,
    required this.title,
    required this.films,
    required this.onFilmTap,
    this.onSeeAllTap,
  });

  @override
  Widget build(BuildContext context) {
    if (films.isEmpty) return const SizedBox.shrink();

    final sw = MediaQuery.of(context).size.width;
    // ~2.55 cards dikhte hain: teesra card aadha jhalakta hai
    final cardW = ((sw - 16) / 2.55 - 10).clamp(120.0, 190.0).toDouble();
    final rowH = cardW * 1.5 + 48;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNeon,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primaryNeon.withOpacity(0.8),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
              if (onSeeAllTap != null)
                GestureDetector(
                  onTap: onSeeAllTap,
                  child: const Row(
                    children: [
                      Text(
                        'See All',
                        style: TextStyle(
                          color: AppTheme.primaryNeon,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: AppTheme.primaryNeon,
                        size: 11,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // Horizontal List
        SizedBox(
          height: rowH,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: films.length,
            itemBuilder: (context, index) {
              final film = films[index];
              return FilmCard(
                film: film,
                width: cardW,
                onTap: () => onFilmTap(film),
              );
            },
          ),
        ),
      ],
    );
  }
}