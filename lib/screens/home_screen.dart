import 'dart:ui';
import 'dart:async';
import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../services/net_service.dart';
import '../services/ok_resolver.dart';
import '../services/watch_history.dart';
import '../theme/app_theme.dart';
import '../widgets/hero_banner_slider.dart';
import '../widgets/liquid_glass_bubbles.dart';
import '../widgets/film_card.dart';
import '../widgets/film_row.dart';
import '../widgets/no_internet_view.dart';
import '../widgets/top_ten_row.dart';
import '../widgets/home_skeleton.dart';
import '../widgets/telegram_join_dialog.dart';
import '../widgets/ad_interstitial.dart';
import '../widgets/update_dialog.dart';
import 'film_details_screen.dart';
import 'player_screen.dart';
import 'search_screen.dart';
import 'series_screen.dart';
import 'tv_scan_screen.dart';
import '../ani/ani_home_screen.dart';
import 'settings_screen.dart';
import '../ani/ani_api.dart';
import '../ani/ani_player_screen.dart';
import '../ani/ani_widgets.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'promo_player_screen.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ShortFilm> _allFilms = [];

  /// Home par dikhne wali list: films + har series ka SIRF EK card
  List<ShortFilm> _homeFilms = [];
  List<ShortFilm> _featuredFilms = [];
  List<ShortFilm> _trendingFilms = [];

  /// Top 10: admin ke "Top 10 rank" ke order me
  List<ShortFilm> _topTenFilms = [];
  bool _isLoading = true;
  bool _offline = false;
  String _selectedCategory = 'All';
  StreamSubscription? _netSub;

  List<String> _categories = ['All'];

  /// seriesId -> category (kisi bhi episode ki category se)
  final Map<String, String> _seriesCat = {};

  /// seriesId -> episodes (season / episode ke order me)
  final Map<String, List<ShortFilm>> _seriesEps = {};

  /// seriesId -> us series ka ek card (title + poster)
  final Map<String, ShortFilm> _seriesCards = {};

  // ───────── ANI (website backend) ke titles jo Home par dikhane hain ─────────
  List<AniMedia> _aniAll = [];
  List<AniMedia> _aniHome = []; // sirf jinka placement home / both hai
  List<AniServer> _aniServers = [];
  /// Website admin ki rows/categories (Home ka order yahi se)
  List<AniCat> _aniCats = [];
  /// true = website admin ka order use karo. false = purana (ANI Movies, ANI Series)
  bool _aniUseAdmin = false;
  final Map<String, AniMedia> _aniById = {};
  /// ANI admin ke Hero section ke titles (Home hero slider mein bhi dikhenge)
  List<AniMedia> _aniHero = [];

  List<AniMedia> _aniTop = [];
  List<ShortFilm> get _topView =>
      _aniTop.isNotEmpty ? _aniTop.map((m) => aniToFilm(m)).toList() : _topTenFilms;

  AniPromo? _promo;

  Future<void> _loadPromo() async {
    final p = await AniApi.promo();
    if (!mounted) return;
    setState(() => _promo = p);
  }

  List<ShortFilm> get _heroFilms =>
      [..._featuredFilms, ..._aniHero.map((m) => aniToFilm(m))];

  Future<List<int>?> _aniHeroIds() async {
    try {
      return await AniApi.heroIds(list: 'home');
    } catch (_) {
      return null;
    }
  }

  Future<List<int>?> _aniTopIds() async {
    try {
      return await AniApi.heroIds(list: 'top10');
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    debugPrint('HOME initState chala');
    _fetchContent();
    WatchHistory.load();
    ApiService.track('open');
    _startup();

    // Net wapas aate hi offline page se apne aap reload
    _netSub = NetService.changes.listen((_) async {
      if (!mounted || _isLoading) return;
      final has = await NetService.hasInternet();
      if (!mounted) return;
      if (!has && !_offline) {
        setState(() => _offline = true);
      } else if (has && _offline) {
        _fetchContent(force: true);
      }
    });
  }

  @override
  void dispose() {
    _netSub?.cancel();
    super.dispose();
  }

  /// Pehle update check. Update chahiye to sirf wahi popup dikhao,
  /// warna normal Telegram popup.
  Future<void> _startup() async {
    final needUpdate = await _checkUpdate();
    if (!needUpdate) _checkTelegramDialog();
  }

  /// true = update popup dikha diya
  Future<bool> _checkUpdate() async {
    debugPrint('HOME _checkUpdate shuru');
    final u = await ApiService.checkUpdate();
    debugPrint('HOME update result: $u');
    if (u == null || !mounted) return false;
    showForceUpdate(
      context,
      message: u['message']!,
      url: u['url']!,
      version: u['version']!,
    );
    return true;
  }

  void _checkTelegramDialog() async {
    final alreadyJoined = await TelegramJoinDialog.hasAlreadyJoined();
    if (!alreadyJoined && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showTelegramPopup();
      });
    }
  }

  void _showTelegramPopup() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => TelegramJoinDialog(
        onDismissed: () => Navigator.of(context).pop(),
      ),
    );
  }

  /// Film ho ya episode, uski category nikalta hai.
  /// Episode me category khaali ho to usi series ke kisi aur episode se leta hai.
  String _catOf(ShortFilm f) {
    final c = f.category.trim();
    if (c.isNotEmpty) return c;
    if (f.type != 'film') {
      final sid = f.seriesId ?? '';
      if (sid.isNotEmpty) return _seriesCat[sid] ?? '';
    }
    return '';
  }

  // ───────── Series: ek series = ek card ─────────
  int _numOf(dynamic v) =>
      int.tryParse(RegExp(r'\d+').firstMatch('$v')?.group(0) ?? '') ?? 0;

  int _epOrder(ShortFilm a, ShortFilm b) {
    final s = _numOf(a.season).compareTo(_numOf(b.season));
    if (s != 0) return s;
    return (a.episode ?? 0).compareTo(b.episode ?? 0);
  }

  /// Series ka card: title = series ka naam, poster = (abhi) pehle episode ka thumbnail
  ShortFilm _makeSeriesCard(String sid, List<ShortFilm> eps) {
    final first = eps.first;
    final name = (first.seriesName ?? '').trim();
    int? rank;
    for (final e in eps) {
      final r = e.rankNumber;
      if (r != null && r > 0 && (rank == null || r < rank)) rank = r;
    }
    return ShortFilm(
      id: 'series_$sid',
      title: name.isNotEmpty ? name : first.title,
      description: first.description,
      okRuVideoId: first.okRuVideoId,
      thumbnailUrl: first.thumbnailUrl,
      bannerUrl: first.bannerUrl,
      creator: first.creator,
      duration: '${eps.length} episodes',
      category: _catOf(first),
      rating: first.rating,
      year: first.year,
      audioTag: first.audioTag,
      isNew: eps.any((e) => e.isNew),
      isTrending: eps.any((e) => e.isTrending),
      isFeatured: eps.any((e) => e.isFeatured),
      rankNumber: rank,
      seriesId: sid,
      seriesName: name.isNotEmpty ? name : first.title,
      type: 'series',
    );
  }

  /// Episodes ko alag alag nahi dikhana: har series ka sirf ek card
  /// (list me jaha series ka pehla episode aata hai, wahi jagah milti hai).
  List<ShortFilm> _collapse(Iterable<ShortFilm> list) {
    final out = <ShortFilm>[];
    final seen = <String>{};
    for (final f in list) {
      final sid = f.seriesId ?? '';
      if (sid.isEmpty) {
        out.add(f);
        continue;
      }
      if (seen.add(sid)) {
        final card = _seriesCards[sid];
        if (card != null) out.add(card);
      }
    }
    return out;
  }

  Future<void> _fetchContent({bool force = false}) async {
    setState(() => _isLoading = true);
    final filmsF = ApiService.getFilms(force: force);
    final catsF = ApiService.getCategories(force: force);
    final films = await filmsF;
    final serverCats = await catsF;
    if (!mounted) return;

    // Net nahi / server fail: koi fake film nahi, seedha "No internet" page
    final offline = !(await NetService.hasInternet());

    // series -> category map
    _seriesCat.clear();
    for (final f in films) {
      if (f.type == 'film') continue;
      final sid = f.seriesId ?? '';
      final c = f.category.trim();
      if (sid.isNotEmpty && c.isNotEmpty) {
        _seriesCat.putIfAbsent(sid, () => c);
      }
    }

    // series -> episodes + series card
    _seriesEps.clear();
    _seriesCards.clear();
    for (final f in films) {
      final sid = f.seriesId ?? '';
      if (sid.isEmpty) continue;
      _seriesEps.putIfAbsent(sid, () => []).add(f);
    }
    for (final e in _seriesEps.entries) {
      e.value.sort(_epOrder);
      _seriesCards[e.key] = _makeSeriesCard(e.key, e.value);
    }

    setState(() {
      _offline = offline;
      _allFilms = films;
      _homeFilms = _collapse(films);
      _featuredFilms = _collapse(films.where((f) => f.isFeatured));
      if (_featuredFilms.isEmpty && _homeFilms.isNotEmpty) {
        _featuredFilms = _homeFilms.take(3).toList();
      }
      _trendingFilms = _collapse(films.where((f) => f.isTrending));

      // Top 10: admin ke "Top 10 rank" (1-10) ke order me. Rank 0 wale nahi aate.
      final ranked = _collapse(films.where((f) => (f.rankNumber ?? 0) > 0))
          .where((f) => (f.rankNumber ?? 0) > 0)
          .toList()
        ..sort((a, b) => a.rankNumber!.compareTo(b.rankNumber!));
      _topTenFilms = ranked.take(10).toList();

      // Categories: pehle admin panel ke order me, phir baaki (film/series se)
      final seen = <String>{};
      final cats = <String>[];
      void add(String c) {
        final t = c.trim();
        if (t.isNotEmpty && seen.add(t.toLowerCase())) cats.add(t);
      }

      for (final c in serverCats) {
        add(c);
      }
      for (final f in films) {
        add(_catOf(f));
      }

      _categories = ['All', ...cats];
      if (!_categories.contains(_selectedCategory)) {
        _selectedCategory = 'All';
      }
      _isLoading = false;
    });

    // Home khulte hi pehli films ke links peeche se nikal lo (tap par turant play)
    if (!offline) {
      final ids = <String>{
        ..._featuredFilms.take(2).map((f) => f.okRuVideoId),
        ..._homeFilms.take(4).map((f) => f.okRuVideoId),

      };
      OkResolver.prefetchMany(ids);
      _loadAni();
      _loadPromo();

    }
  }
  /// ANI titles background me laao. Fail ho to chupchap (Home par koi asar nahi).
  Future<void> _loadAni() async {
    try {
      final r = await Future.wait<dynamic>([AniApi.titles(), AniApi.servers(), AniApi.catsOrNull(), _aniHeroIds(), _aniTopIds()]);
      final all = r[0] as List<AniMedia>;
      final servers = r[1] as List<AniServer>;
      final cl = r[2] as List<AniCat>?;
      final hid = (r[3] as List<int>?) ?? <int>[];
      final tid = (r[4] as List<int>?) ?? <int>[];
      if (!mounted) return;
      setState(() {
        _aniAll = all;
        _aniHome = all.where((m) => m.showHome).toList();
        _aniServers = servers;
        _aniCats = cl ?? <AniCat>[];
        _aniUseAdmin = cl != null && cl.any((c) => c.hasKind);
        _aniHero = [for (final id in hid) ...all.where((m) => m.id == id)];
        _aniTop = [for (final id in tid.take(10)) ...all.where((m) => m.id == id)];
        _aniById
          ..clear()
          ..addEntries(all.map((m) => MapEntry('ani_${m.id}', m)));
      });
    } catch (e) {
      debugPrint('ANI home load error: $e');
    }
  }

  /// ANI card par tap: seedha ANI player (server popup -> play). Ok.ru wale cards pehle jaise.
  void _onAniTap(ShortFilm f) {
    final m = _aniById['${f.id}'];
    if (m != null) {
      WatchHistory.add('${f.id}');
      openAni(context, m, _aniServers, _aniAll);
    }
  }

  /// Home par ANI wali rows: website admin ke Categories tab ke "Home rows" ke order me.
  /// Cats load na ho to purana: ANI Movies, ANI Series.
  List<Widget> _aniHomeRows() {
    final out = <Widget>[];
    void add(String title, List<AniMedia> items) {
      if (items.isEmpty) return;
      out.add(SliverToBoxAdapter(
        child: FilmRow(
          title: title,
          films: items.map((m) => aniToFilm(m)).toList(),
          onFilmTap: _onAniTap,
        ),
      ));
    }

    final movies = _aniHome.where((m) => !m.isTv).toList();
    final series = _aniHome.where((m) => m.isTv).toList();

    if (_aniUseAdmin) {
      final l = _aniCats.where((c) => c.placement == 'home' || c.placement == 'both').toList()
        ..sort((a, b) {
          final s = a.homeOrder.compareTo(b.homeOrder);
          return s != 0 ? s : a.id.compareTo(b.id);
        });
      for (final c in l) {
        if (c.kind == 'ani_movies') {
          add(c.name, movies);
        } else if (c.kind == 'ani_series') {
          add(c.name, series);
        } else if (c.kind == 'custom') {
          add(c.name, _aniHome.where((m) => m.cats.contains(c.id)).toList());
        }
      }
    } else {
      add('ANI Movies', movies);
      add('ANI Series', series);
    }
    return out;
  }
  /// Home ke liye separate Admin categories (placement: home | both)
  List<AniCat> get _aniHomeCustomCats {
    final l = _aniCats
        .where((c) => c.kind == 'custom' && (c.placement == 'home' || c.placement == 'both'))
        .toList()
      ..sort((a, b) {
        final s = a.homeOrder.compareTo(b.homeOrder);
        return s != 0 ? s : a.id.compareTo(b.id);
      });
    return l;
  }

  /// Bubbles list: 'All' + Home-specific Admin categories + legacy ok.ru categories
  List<String> get _homeBubbleCats {
    final seen = <String>{'all'};
    final out = <String>['All'];
    void add(String s) {
      final t = s.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) out.add(t);
    }

    for (final c in _aniHomeCustomCats) {
      add(c.name);
    }
    for (final c in _categories) {
      add(c);
    }
    return out;
  }

  /// Is category ki saari entries (films + series + matching Home ANI titles)
  List<ShortFilm> _filmsIn(String cat) {
    final base = _collapse(_allFilms
        .where((f) => _catOf(f).toLowerCase() == cat.toLowerCase()));
    final match = _aniHomeCustomCats.where((c) => c.name.trim().toLowerCase() == cat.toLowerCase());
    if (match.isEmpty) return base;
    final id = match.first.id;
    final ani = _aniHome.where((m) => m.cats.contains(id)).map((m) => aniToFilm(m));
    return [...ani, ...base];
  }

  /// 'All' me: har category ki alag row, admin ke order me
  List<Widget> _categoryRows() {
    final rows = <Widget>[];
    for (final cat in _categories.where((c) => c != 'All')) {
      final list = _filmsIn(cat);
      if (list.isEmpty) continue;
      rows.add(SliverToBoxAdapter(
        child: FilmRow(title: cat, films: list, onFilmTap: _onFilmTap),
      ));
      rows.add(const SliverToBoxAdapter(child: SizedBox(height: 12)));
    }
    return rows;
  }

  void _onFilmTap(ShortFilm film) {
    if ('${film.id}'.startsWith('ani_')) { _onAniTap(film); return; }
    // Series card: series ka page (title + poster + seasons + episodes)
    if (film.type == 'series') {
      final eps = _seriesEps[film.seriesId ?? ''];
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
      MaterialPageRoute(
        builder: (context) => FilmDetailsScreen(film: film),
      ),
    );
  }

  void _onPlayTap(ShortFilm film) {
    if ('${film.id}'.startsWith('ani_')) { _onAniTap(film); return; }
    // Series card par Play: pehla episode chalao (neeche season/episodes dikhte hain)
    if (film.type == 'series') {
      final eps = _seriesEps[film.seriesId ?? ''];
      if (eps == null || eps.isEmpty) return;
      final first = eps.first;
      WatchHistory.add('${first.id}');
      ApiService.track('play', title: first.title);
      OkResolver.prefetch(first.okRuVideoId);
      playWithAd(context, PlayerScreen(film: first, episodes: eps));
      return;
    }
    WatchHistory.add('${film.id}');
    ApiService.track('play', title: film.title);
    // Ad chalte waqt hi link nikalna shuru
    OkResolver.prefetch(film.okRuVideoId);
    playWithAd(context, PlayerScreen(film: film));
  }

  Widget _liquidGlassCatoBar({
    required List<String> categories,
    required String selected,
    required ValueChanged<String> onSelect,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.16),
                Colors.black.withValues(alpha: 0.35),
                AppTheme.primaryNeon.withValues(alpha: 0.10),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final c = categories[i];
              final on = c == selected;
              return GestureDetector(
                onTap: () => onSelect(c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: on ? AppTheme.primaryNeon.withValues(alpha: 0.24) : Colors.transparent,
                    border: on ? Border.all(color: AppTheme.primaryNeon.withValues(alpha: 0.8)) : null,
                  ),
                  child: Text(
                    c,
                    style: TextStyle(
                      color: on ? AppTheme.primaryNeon : Colors.white.withValues(alpha: 0.9),
                      fontSize: 12.5,
                      fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ───────── Category filter view ─────────
  Widget _sectionTitle(String t) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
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
            t,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  /// Ek category chuni ho to uski saari films grid me (ek row me 3 cards)
  Widget _categoryGrid(List<ShortFilm> films) {
    if (films.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 40, 16, 40),
        child: Center(
          child: Text(
            'No films in this category yet',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
          ),
        ),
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
            child: FilmCard(
              film: f,
              width: itemW,
              gap: 0,
              onTap: () => _onFilmTap(f),
            ),
          ))
              .toList(),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showAll = _selectedCategory == 'All';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () => _fetchContent(force: true),
          color: AppTheme.primaryNeon,
          backgroundColor: AppTheme.surfaceDark,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // Header App Bar
              SliverAppBar(
                floating: true,
                pinned: true,
                elevation: 0,
                backgroundColor: Colors.transparent,
                flexibleSpace: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: const ColoredBox(color: Color(0x73000000)),
                  ),
                ),
                title: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'NV',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'NoxFlix',
                          maxLines: 1,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                    icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 21),
                    tooltip: 'Settings',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (context) => const SettingsScreen()),
                      );
                    },
                  ),
                  // Connect with TV
                  IconButton(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                    icon: Icon(Icons.tv_rounded,
                        color: AppTheme.primaryNeon, size: 21),
                    tooltip: 'Connect with TV',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (context) => const TvScanScreen()),
                      );
                    },
                  ),
                  // Telegram Join Button
                  IconButton(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                    icon: const Icon(Icons.send_rounded,
                        color: Color(0xFF29B6F6), size: 19),
                    tooltip: 'Join Community',
                    onPressed: _showTelegramPopup,
                  ),
                  // Search
                  IconButton(
                    padding: const EdgeInsets.only(left: 6, right: 10),
                    constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                    icon: const Icon(Icons.search_rounded,
                        color: Colors.white, size: 21),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const SearchScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),

              if (_isLoading)
                const SliverToBoxAdapter(child: HomeSkeleton())
              else if (_offline)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: NoInternetView(
                    onRetry: () => _fetchContent(force: true),
                  ),
                )
              else ...[
                  // 1. Hero banner + individual floating Liquid Glass Cato Bubbles on top
                  if (_heroFilms.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Stack(
                        children: [
                          HeroBannerSlider(
                            films: _heroFilms,
                            onPlayPressed: _onPlayTap,
                            onInfoPressed: _onFilmTap,
                          ),
                          if (_homeBubbleCats.length > 1)
                            Positioned(
                              top: 12,
                              left: 0,
                              right: 0,
                              child: LiquidGlassBubbles(
                                items: _homeBubbleCats,
                                selected: _selectedCategory,
                                onSelected: (cat) => setState(() => _selectedCategory = cat),
                              ),
                            ),
                        ],
                      ),
                    )
                  else ...[
                    const SliverToBoxAdapter(child: SizedBox(height: 12)),
                    SliverToBoxAdapter(
                      child: LiquidGlassBubbles(
                        items: _homeBubbleCats,
                        selected: _selectedCategory,
                        onSelected: (cat) => setState(() => _selectedCategory = cat),
                      ),
                    ),
                  ],

                  if (_promo != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => PromoPlayerScreen(url: _promo!.url, title: _promo!.title),
                          )),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: AspectRatio(
                              aspectRatio: 16 / 8,
                              child: CachedNetworkImage(
                                imageUrl: _promo!.img,
                                fit: BoxFit.cover,
                                placeholder: (c, u) => Container(color: AppTheme.surfaceDark),
                                errorWidget: (c, u, e) => Container(color: AppTheme.surfaceDark),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  if (showAll) ...[
                    // 3. Continue Watching
                    SliverToBoxAdapter(
                      child: ValueListenableBuilder<List<String>>(
                        valueListenable: WatchHistory.notifier,
                        builder: (context, ids, _) {
                          final watched = <ShortFilm>[];
                          final seenSeries = <String>{};
                          for (final id in ids) {
                            final am = _aniById[id];
                            if (am != null) {
                              watched.add(aniToFilm(am));
                              continue;
                            }
                            if (am != null) {
                              watched.add(aniToFilm(am));
                              continue;
                            }
                            for (final f in _allFilms) {
                              if ('${f.id}' == id) {
                                final sid = f.seriesId ?? '';
                                if (sid.isEmpty) {
                                  watched.add(f);
                                } else if (seenSeries.add(sid)) {
                                  // Episode dekha hai: us series ka ek card
                                  final card = _seriesCards[sid];
                                  if (card != null) watched.add(card);
                                }
                                break;
                              }
                            }
                          }
                          if (watched.isEmpty) return const SizedBox.shrink();
                          return FilmRow(
                            title: 'Continue Watching',
                            films: watched,
                            onFilmTap: _onFilmTap,
                          );
                        },
                      ),
                    ),

                    // 4. Recently Added
                    SliverToBoxAdapter(
                      child: FilmRow(
                        title: 'Recently Added Short Films',
                        films: _homeFilms,
                        onFilmTap: _onFilmTap,
                      ),
                    ),

                    // 5. Trending
                    if (_trendingFilms.isNotEmpty)
                      SliverToBoxAdapter(
                        child: FilmRow(
                          title: 'Trending Now',
                          films: _trendingFilms,
                          onFilmTap: _onFilmTap,
                        ),
                      ),

                    // 6. Top 10 (admin ke rank ke hisaab se)
                    if (_topView.isNotEmpty)
                      SliverToBoxAdapter(
                        child: TopTenRow(
                          films: _topView,
                          onFilmTap: _onFilmTap,
                        ),
                      ),
                    // ANI rows: website admin ke Categories tab ke "Home rows" ke order me
                    ..._aniHomeRows(),
                    const SliverToBoxAdapter(child: SizedBox(height: 12)),

                    // 7. Har category ki row, admin panel ke order me
                    ..._categoryRows(),
                  ] else ...[
                    // Chuni hui category: sirf uski films
                    SliverToBoxAdapter(child: _sectionTitle(_selectedCategory)),
                    SliverToBoxAdapter(
                      child: _categoryGrid(_filmsIn(_selectedCategory)),
                    ),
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