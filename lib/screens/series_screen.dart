import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../services/ok_resolver.dart';
import '../services/watch_history.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_interstitial.dart';
import '../widgets/glass_card.dart';
import 'player_screen.dart';

/// Series page: main title + poster on top, seasons and episodes below.
/// Tapping an episode plays it (after the ad).
class SeriesScreen extends StatefulWidget {
  /// The series card (title / poster / banner / meta)
  final ShortFilm series;

  /// All episodes of this series (season + episode order)
  final List<ShortFilm> episodes;

  const SeriesScreen({super.key, required this.series, required this.episodes});

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  String? _season;

  int _num(dynamic v) =>
      int.tryParse(RegExp(r'\d+').firstMatch('$v')?.group(0) ?? '') ?? 0;

  List<String> get _seasons {
    final set = <String>{};
    for (final e in widget.episodes) {
      set.add((e.season ?? '1').toString());
    }
    final list = set.toList()..sort((a, b) => _num(a).compareTo(_num(b)));
    return list;
  }

  List<ShortFilm> get _seasonEpisodes {
    final list = widget.episodes
        .where((e) => (e.season ?? '1').toString() == _season)
        .toList()
      ..sort((a, b) => (a.episode ?? 0).compareTo(b.episode ?? 0));
    return list;
  }

  String _seasonLabel(String s) =>
      s.toLowerCase().contains('season') ? s : 'Season $s';

  @override
  void initState() {
    super.initState();
    final s = _seasons;
    _season = s.isNotEmpty ? s.first : null;
  }

  void _play(ShortFilm ep) {
    WatchHistory.add('${ep.id}');
    ApiService.track('play', title: ep.title);
    OkResolver.prefetch(ep.okRuVideoId);
    playWithAd(context, PlayerScreen(film: ep, episodes: widget.episodes));
  }

  void _playFirst() {
    final eps = _seasonEpisodes;
    if (eps.isEmpty) return;
    _play(eps.first);
  }

  Widget _image(String url, {BoxFit fit = BoxFit.cover}) {
    if (url.isEmpty) return Container(color: AppTheme.surfaceDark);
    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      errorWidget: (_, __, ___) => Container(color: AppTheme.surfaceDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final seasons = _seasons;
    final eps = _seasonEpisodes;
    final desc = s.description.trim();
    final banner = s.bannerUrl.isNotEmpty ? s.bannerUrl : s.thumbnailUrl;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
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
                child: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: Colors.white, size: 18),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                children: [
                  Positioned.fill(child: _image(banner)),
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.4),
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
                ],
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title + year
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          s.title,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (s.year.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        GlassCard(
                          blur: 10,
                          opacity: 0.2,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          borderColor: AppTheme.primaryNeon,
                          child: Text(
                            s.year,
                            style: const TextStyle(
                              color: AppTheme.primaryNeon,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Rating, category, counts
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (s.rating > 0) ...[
                        const Icon(Icons.star_rounded,
                            color: AppTheme.accentGold, size: 18),
                        Text(
                          s.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (s.category.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            s.category,
                            style: const TextStyle(
                                color: AppTheme.textSecondary, fontSize: 11),
                          ),
                        ),
                      Text(
                        '${seasons.length} ${seasons.length == 1 ? 'season' : 'seasons'} • ${widget.episodes.length} episodes',
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Start button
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
                            color:
                            AppTheme.primaryNeon.withValues(alpha: 0.4),
                            blurRadius: 15,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ElevatedButton.icon(
                        onPressed: _playFirst,
                        icon: const Icon(Icons.play_circle_fill_rounded,
                            color: Colors.black, size: 24),
                        label: const Text(
                          'START WATCHING',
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
                  ),

                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      desc,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ],

                  // Season chips
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 42,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: seasons.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final se = seasons[i];
                        final sel = se == _season;
                        return GestureDetector(
                          onTap: () => setState(() => _season = se),
                          child: Container(
                            padding:
                            const EdgeInsets.symmetric(horizontal: 20),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel
                                  ? AppTheme.primaryNeon
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: sel
                                    ? AppTheme.primaryNeon
                                    : Colors.white38,
                              ),
                            ),
                            child: Text(
                              _seasonLabel(se),
                              style: TextStyle(
                                color: sel ? Colors.black : Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 18),
                  const Text(
                    'Episodes',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),

          // Episodes list
          SliverList.builder(
            itemCount: eps.length,
            itemBuilder: (context, i) => _episodeTile(eps[i]),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _episodeTile(ShortFilm ep) {
    return InkWell(
      onTap: () => _play(ep),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 130,
                height: 74,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _image(ep.thumbnailUrl),
                    Container(color: Colors.black.withValues(alpha: 0.25)),
                    const Center(
                      child: Icon(Icons.play_circle_outline_rounded,
                          color: Colors.white, size: 30),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Episode ${ep.episode ?? ''}',
                    style: const TextStyle(
                      color: AppTheme.primaryNeon,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ep.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (ep.duration.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      ep.duration,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}