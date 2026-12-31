import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../services/cato_service.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_loader.dart';
import '../widgets/glass_card.dart';
import '../widgets/no_internet_view.dart';
import 'cato_films_screen.dart';

class _CatoItem {
  final CatoCategory cato;

  /// Series ke cards + akeli films
  final List<ShortFilm> films;

  /// seriesId -> episodes
  final Map<String, List<ShortFilm>> seriesEps;
  const _CatoItem(this.cato, this.films, [this.seriesEps = const {}]);
}

/// Bottom bar ka "Cato" tab: har Cato ka naam (upar) + bada poster (neeche).
/// Tap karne par usi Cato ki films ki alag screen khulti hai (Home par koi filter nahi lagta).
class CatoScreen extends StatefulWidget {
  const CatoScreen({super.key});

  @override
  State<CatoScreen> createState() => _CatoScreenState();
}

class _CatoScreenState extends State<CatoScreen> {
  List<_CatoItem> _items = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Series ka card (Home ke _makeSeriesCard jaisa hi): title = series ka naam, poster = pehle episode ka
  ShortFilm _makeSeriesCard(String sid, String name, List<ShortFilm> eps) {
    final first = eps.first;
    final nm = name.trim().isNotEmpty
        ? name.trim()
        : ((first.seriesName ?? '').trim().isNotEmpty
        ? first.seriesName!.trim()
        : first.title);
    int? rank;
    for (final e in eps) {
      final r = e.rankNumber;
      if (r != null && r > 0 && (rank == null || r < rank)) rank = r;
    }
    return ShortFilm(
      id: 'series_$sid',
      title: nm,
      description: first.description,
      okRuVideoId: first.okRuVideoId,
      thumbnailUrl: first.thumbnailUrl,
      bannerUrl: first.bannerUrl,
      creator: first.creator,
      duration: '${eps.length} episodes',
      category: first.category,
      rating: first.rating,
      year: first.year,
      audioTag: first.audioTag,
      isNew: eps.any((e) => e.isNew),
      isTrending: eps.any((e) => e.isTrending),
      isFeatured: eps.any((e) => e.isFeatured),
      rankNumber: rank,
      seriesId: sid,
      seriesName: nm,
      type: 'series',
    );
  }

  Future<void> _load({bool force = false}) async {
    if (!mounted) return;
    setState(() => _loading = true);
    final films = await ApiService.getFilms(force: force);
    final cats = await CatoService.load(force: force);
    if (!mounted) return;

    final items = <_CatoItem>[];
    for (final c in cats) {
      final epIds = <String>{};
      final cards = <ShortFilm>[];
      final epsMap = <String, List<ShortFilm>>{};
      for (final s in c.series) {
        final eps = <ShortFilm>[];
        for (final id in s.eps) {
          for (final f in films) {
            if ('${f.id}' == id) {
              eps.add(f);
              break;
            }
          }
        }
        if (eps.isEmpty) continue;
        epIds.addAll(s.eps);
        epsMap[s.id] = eps;
        cards.add(_makeSeriesCard(s.id, s.name, eps));
      }
      final list = <ShortFilm>[...cards];
      for (final f in films) {
        if (c.ids.contains('${f.id}') && !epIds.contains('${f.id}')) {
          list.add(f);
        }
      }
      // Jis Cato me kuch tag nahi, wo nahi dikhta
      if (list.isNotEmpty) items.add(_CatoItem(c, list, epsMap));
    }

    setState(() {
      _items = items;
      _failed = (films.isEmpty && ApiService.lastFetchFailed) ||
          (cats.isEmpty && CatoService.lastFailed);
      _loading = false;
    });
  }

  String? _posterFor(_CatoItem it) {
    if (it.cato.poster.isNotEmpty) return it.cato.poster;
    for (final f in it.films) {
      if (f.bannerUrl.trim().isNotEmpty) return f.bannerUrl.trim();
    }
    for (final f in it.films) {
      if (f.thumbnailUrl.trim().isNotEmpty) return f.thumbnailUrl.trim();
    }
    return null;
  }

  Widget _placeholder() {
    return Container(
      color: AppTheme.surfaceDark,
      child: const Center(
        child: Icon(Icons.collections_rounded,
            color: AppTheme.textMuted, size: 40),
      ),
    );
  }

  void _open(_CatoItem it) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => CatoFilmsScreen(
            title: it.cato.name, films: it.films, seriesEps: it.seriesEps),
      ),
    );
  }

  Widget _card(_CatoItem it) {
    final poster = _posterFor(it);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(it),
        child: Container(
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: AppTheme.neonGradient,
            boxShadow: AppTheme.neonGlow(),
          ),
          child: AspectRatio(
            aspectRatio: 1.45,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22.5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (poster == null)
                    _placeholder()
                  else
                    CachedNetworkImage(
                      imageUrl: poster,
                      fit: BoxFit.cover,
                      placeholder: (context, url) =>
                          Container(color: AppTheme.surfaceDark),
                      errorWidget: (context, url, error) => _placeholder(),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.center,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.7),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: GlassCard(
                      useBlur: false, // list me blur nahi, scroll smooth
                      borderRadius: BorderRadius.circular(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              it.cato.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            '${it.films.length} titles',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward_ios_rounded,
                              color: AppTheme.primaryNeon, size: 13),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const CustomLoader(message: 'LOADING...');
    } else if (_failed && _items.isEmpty) {
      body = NoInternetView(onRetry: () => _load(force: true));
    } else {
      body = RefreshIndicator(
        onRefresh: () => _load(force: true),
        color: AppTheme.primaryNeon,
        backgroundColor: AppTheme.surfaceDark,
        child: _items.isEmpty
            ? ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(
              child: Text(
                'No categories yet',
                style:
                TextStyle(color: AppTheme.textMuted, fontSize: 14),
              ),
            ),
          ],
        )
            : ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
              16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
          itemCount: _items.length,
          itemBuilder: (context, i) => _card(_items[i]),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Cato',
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: body,
    );
  }
}