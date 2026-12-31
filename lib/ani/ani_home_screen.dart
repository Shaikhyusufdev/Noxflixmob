import 'dart:async';
import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_loader.dart';
import '../widgets/film_card.dart';
import '../widgets/film_row.dart';
import '../widgets/hero_banner_slider.dart';
import '../widgets/liquid_glass_bubbles.dart';
import 'ani_api.dart';
import 'ani_player_screen.dart';
import 'ani_progress.dart';
import 'ani_widgets.dart';
import '../services/net_service.dart';
import '../widgets/no_internet_view.dart';

/// ANI section: bilkul home page jaisa, data website ke backend se
class AniHomeScreen extends StatefulWidget {
  const AniHomeScreen({super.key});
  @override
  State<AniHomeScreen> createState() => _AniHomeScreenState();
}

class _AniHomeScreenState extends State<AniHomeScreen> {
  List<AniMedia> _all = [];
  List<AniServer> _servers = [];
  List<AniCat> _catList = [];
  /// Continue Watching (phone me saved)
  List<AniProgress> _cw = [];
  /// true = website admin ke rows/order use karo. false = purana default order
  bool _useAdmin = false;
  /// Website admin ke Hero section ke title ids (order me). Khali = latest 5
  List<int> _heroIds = [];
  /// Hero ke titles (Show on kuch bhi ho, admin ne hero me daala to dikhega)
  List<AniMedia> _heroItems = [];
  final Map<String, AniMedia> _byId = {};
  bool _loading = true;
  String? _error;
  bool _offline = false;
  StreamSubscription? _netSub;
  String _cat = 'All';

  List<AniCat> get _aniCustomCats {
    final l = _catList
        .where((c) => c.kind == 'custom' && (c.placement == 'ani' || c.placement == 'both'))
        .toList()
      ..sort((a, b) {
        final s = a.sortOrder.compareTo(b.sortOrder);
        return s != 0 ? s : a.id.compareTo(b.id);
      });
    return l;
  }

  List<String> get _bubbleCats {
    final seen = <String>{'all', 'movies', 'series'};
    final out = <String>['All', 'Movies', 'Series'];
    for (final c in _aniCustomCats) {
      final n = c.name.trim();
      if (n.isNotEmpty && seen.add(n.toLowerCase())) out.add(n);
    }
    return out;
  }

  List<AniMedia> _filteredForCat(List<AniMedia> movies, List<AniMedia> series) {
    if (_cat == 'Movies') return movies;
    if (_cat == 'Series') return series;
    final match = _aniCustomCats.where((c) => c.name.trim().toLowerCase() == _cat.toLowerCase());
    if (match.isNotEmpty) {
      final id = match.first.id;
      return _all.where((m) => m.cats.contains(id)).toList();
    }
    return _all;
  }

  @override
  void initState() {
    super.initState();
    _load();
    // Net wapas aate hi apne aap reload
    _netSub = NetService.changes.listen((_) async {
      if (!mounted || !_offline || _loading) return;
      if (await NetService.hasInternet()) {
        if (mounted && _offline) _load();
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _offline = false;
    });
    try {
      final r = await Future.wait<dynamic>([
        AniApi.titles(),
        AniApi.servers(),
        AniApi.catsOrNull(),
        AniApi.heroIds(),
      ]);
      final raw = r[0] as List<AniMedia>;
      _all = raw.where((m) => m.showAni).toList();
      _servers = r[1] as List<AniServer>;
      final cl = r[2] as List<AniCat>?;
      _catList = cl ?? <AniCat>[];
      _useAdmin = cl != null && cl.any((c) => c.hasKind);
      _heroIds = (r[3] as List<int>?) ?? <int>[];
      _heroItems = [for (final id in _heroIds) ...raw.where((m) => m.id == id)];
      debugPrint('ANI hero ids: $_heroIds (raw: ${r[3]}), hero titles found: ${_heroItems.length}, ani titles: ${_all.map((m) => m.id).toList()}');
      _byId
        ..clear()
        ..addEntries([..._all, ..._heroItems].map((m) => MapEntry('ani_${m.id}', m)));
      _cw = await AniProgress.load();
    } catch (e) {
      _error = '$e';
      _offline = !(await NetService.hasInternet());
    }
    if (mounted) setState(() => _loading = false);
  }

  List<ShortFilm> _films(Iterable<AniMedia> l) => l.map((m) => aniToFilm(m)).toList();

  Future<void> _onFilmTap(ShortFilm f) async {
    final m = _byId['${f.id}'];
    if (m == null) return;
    await openAni(context, m, _servers, _all);
    _refreshCw();
  }

  Future<void> _refreshCw() async {
    final l = await AniProgress.load();
    if (mounted) setState(() => _cw = l);
  }

  List<AniMedia> _cwMedia() => [for (final p in _cw) ..._all.where((m) => m.id == p.id)];

  Future<void> _onCwTap(ShortFilm f) async {
    final m = _byId['${f.id}'];
    if (m == null) return;
    final p = _cw.where((x) => x.id == m.id);
    await openAni(context, m, _servers, _all, season: p.isEmpty ? null : p.first.season, episode: p.isEmpty ? null : p.first.episode);
    _refreshCw();
  }

  /// All tab ki rows: admin ke order me (cats load na ho to purana order)
  List<Widget> _aniRows(List<AniMedia> movies, List<AniMedia> series) {
    final out = <Widget>[];
    void add(String title, List<AniMedia> items) {
      if (items.isEmpty) return;
      out.add(SliverToBoxAdapter(child: FilmRow(title: title, films: _films(items), onFilmTap: _onFilmTap)));
    }

    if (_useAdmin) {
      final l = _catList.where((c) => c.placement == 'ani' || c.placement == 'both').toList()
        ..sort((a, b) {
          final s = a.sortOrder.compareTo(b.sortOrder);
          return s != 0 ? s : a.id.compareTo(b.id);
        });
      for (final c in l) {
        if (c.kind == 'recent') {
          add(c.name, _all.take(12).toList());
        } else if (c.kind == 'movies') {
          add(c.name, movies);
        } else if (c.kind == 'series') {
          add(c.name, series);
        } else if (c.kind == 'custom') {
          add(c.name, _all.where((m) => m.cats.contains(c.id)).toList());
        }
      }
    } else {
      add('Recently Added', _all.take(12).toList());
      add('Movies', movies);
      add('TV Series', series);
      // Website admin ki categories: har ek ki alag row (khali skip)
      for (final c in _catList) {
        if (c.kind == 'custom') add(c.name, _all.where((m) => m.cats.contains(c.id)).toList());
      }
    }
    return out;
  }

  Widget _grid(List<ShortFilm> films) {
    if (films.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 40, 16, 40),
        child: Center(child: Text('Nothing here yet', style: TextStyle(color: AppTheme.textMuted, fontSize: 14))),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(builder: (context, c) {
        const gap = 10.0;
        final itemW = (c.maxWidth - 2 * gap) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: 16,
          children: films
              .map((f) => SizedBox(
            width: itemW,
            height: FilmCard.heightFor(itemW),
            child: FilmCard(film: f, width: itemW, gap: 0, onTap: () => _onFilmTap(f)),
          ))
              .toList(),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final movies = _all.where((m) => !m.isTv).toList();
    final series = _all.where((m) => m.isTv).toList();
    // Hero: admin ke Hero section ke titles (order me). Koi nahi ho to latest 5
    final featured = _films(_heroItems.isNotEmpty ? _heroItems : _all.take(5));
    final showAll = _cat == 'All';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppTheme.primaryNeon,
          backgroundColor: AppTheme.surfaceDark,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverAppBar(
                floating: true,
                pinned: true,
                elevation: 0,
                backgroundColor: AppTheme.background.withValues(alpha: 0.9),
                title: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                    child: const Text('AN', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 14)),
                  ),
                  const SizedBox(width: 10),
                  const Text('ANI', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                ]),
              ),
              if (_loading)
                const SliverFillRemaining(child: CustomLoader(message: 'LOADING ANI...'))
              else if (_offline)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: NoInternetView(onRetry: _load),
                )
              else if (_error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('Could not load ANI\n$_error', textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textMuted)),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('Retry')),
                      ]),
                    ),
                  ),
                )
              else ...[
                  if (featured.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Stack(
                        children: [
                          HeroBannerSlider(
                            films: featured,
                            onPlayPressed: _onFilmTap,
                            onInfoPressed: _onFilmTap,
                          ),
                          Positioned(
                            top: 12,
                            left: 0,
                            right: 0,
                            child: LiquidGlassBubbles(
                              items: _bubbleCats,
                              selected: _cat,
                              onSelected: (c) => setState(() => _cat = c),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    const SliverToBoxAdapter(child: SizedBox(height: 12)),
                    SliverToBoxAdapter(
                      child: LiquidGlassBubbles(
                        items: _bubbleCats,
                        selected: _cat,
                        onSelected: (c) => setState(() => _cat = c),
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  if (showAll) ...[
                    if (_cwMedia().isNotEmpty)
                      SliverToBoxAdapter(child: FilmRow(title: 'Continue Watching', films: _films(_cwMedia()), onFilmTap: _onCwTap)),
                    // Rows website admin ke Categories tab ke order me
                    ..._aniRows(movies, series),
                  ] else ...[
                    SliverToBoxAdapter(child: aniSectionTitle(_cat)),
                    SliverToBoxAdapter(child: _grid(_films(_filteredForCat(movies, series)))),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 40)),
                ],
            ],
          ),
        ),
      ),
    );
  }
}