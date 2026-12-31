import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../services/ok_resolver.dart';
import '../theme/app_theme.dart';
import '../widgets/film_card.dart';
import 'film_details_screen.dart';
import 'series_screen.dart';

/// Ek Cato ki films: sirf wahi jo admin me us Cato se tag ki gayi hain.
/// Series ka ek hi card (Home jaisa), tap par series ka page (seasons + episodes).
/// Layout Home ki category grid jaisa: ek row me 3 cards.
class CatoFilmsScreen extends StatelessWidget {
  final String title;

  /// Series ke cards (type == 'series') + akeli films
  final List<ShortFilm> films;

  /// seriesId -> episodes (season / episode ke order me)
  final Map<String, List<ShortFilm>> seriesEps;

  const CatoFilmsScreen({
    super.key,
    required this.title,
    required this.films,
    this.seriesEps = const {},
  });

  void _open(BuildContext context, ShortFilm film) {
    // Series card: series ka page (title + poster + seasons + episodes)
    if (film.type == 'series') {
      final eps = seriesEps[film.seriesId ?? ''];
      if (eps == null || eps.isEmpty) return;
      OkResolver.prefetch(eps.first.okRuVideoId);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => SeriesScreen(series: film, episodes: eps),
        ),
      );
      return;
    }
    // Details khulte hi video ka link background me nikal lo (play par turant chale)
    OkResolver.prefetch(film.okRuVideoId);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => FilmDetailsScreen(film: film)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: films.isEmpty
          ? const Center(
        child: Text(
          'Nothing here yet',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
        ),
      )
          : SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: LayoutBuilder(builder: (context, c) {
          // Home ki category grid jaisa: ek row me 3 cards
          const gap = 10.0;
          final itemW = (c.maxWidth - 2 * gap) / 3;
          return Wrap(
            spacing: gap,
            runSpacing: 16,
            children: films
                .map((f) => SizedBox(
              width: itemW,
              height: FilmCard.heightFor(itemW),
              child: FilmCard(
                film: f,
                width: itemW,
                gap: 0,
                onTap: () => _open(context, f),
              ),
            ))
                .toList(),
          );
        }),
      ),
    );
  }
}