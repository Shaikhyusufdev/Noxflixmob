import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';
import 'film_card.dart';

class TopTenRow extends StatelessWidget {
  final List<ShortFilm> films;
  final Function(ShortFilm) onFilmTap;

  const TopTenRow({
    super.key,
    required this.films,
    required this.onFilmTap,
  });

  @override
  Widget build(BuildContext context) {
    if (films.isEmpty) return const SizedBox.shrink();

    // Poster ki width baaki rows jaisi (ek row me 3 poore cards),
    // number ke liye uske peeche thodi si jagah
    final posterW = FilmCard.widthFor(context);
    final itemW = posterW + 44;
    final rowH = FilmCard.heightFor(posterW);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            'Top 10 Rated Films & Short Shows',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ),
        SizedBox(
          height: rowH,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: films.length > 10 ? 10 : films.length,
            itemBuilder: (context, index) {
              final film = films[index];
              final rankStr = (index + 1).toString();

              return Container(
                margin: const EdgeInsets.only(right: 10),
                width: itemW,
                child: Stack(
                  children: [
                    // Giant outlined rank number
                    Positioned(
                      left: 0,
                      bottom: 20,
                      child: Text(
                        rankStr,
                        style: TextStyle(
                          fontSize: 84,
                          fontWeight: FontWeight.w900,
                          height: 0.8,
                          foreground: Paint()
                            ..style = PaintingStyle.stroke
                            ..strokeWidth = 3
                            ..color = Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                    // Poster right side par
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: posterW,
                      child: FilmCard(
                        film: film,
                        width: posterW,
                        gap: 0,
                        onTap: () => onFilmTap(film),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}