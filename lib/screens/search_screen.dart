import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_loader.dart';
import '../widgets/film_card.dart';
import '../widgets/film_row.dart';
import '../widgets/glass_card.dart';
import 'film_details_screen.dart';
import '../ani/ani_api.dart';
import '../ani/ani_player_screen.dart';
import '../ani/ani_widgets.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const String _kRecent = 'recent_searches';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focus = FocusNode();

  List<ShortFilm> _allFilms = [];
  List<ShortFilm> _trendingFilms = [];
  List<String> _genres = [];
  List<String> _recent = [];
  List<String> _trendingTerms = [];

  /// seriesId -> category (same logic as Home)
  final Map<String, String> _seriesCat = {};
  /// ANI titles (search me Home ke saath mix hote hain)
  List<AniMedia> _aniAll = [];
  List<AniServer> _aniServers = [];
  List<ShortFilm> _aniFilms = [];
  final Map<String, AniMedia> _aniById = {};

  bool _isLoading = true;
  String? _genre; // selected genre (null = none)

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadRecent();
    _loadFilms();
    _loadAni();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ───────── data ─────────
  /// Same as Home: for an episode with an empty category, use the series category.
  String _catOf(ShortFilm f) {
    final c = f.category.trim();
    if (c.isNotEmpty) return c;
    if (f.type != 'film') {
      final sid = f.seriesId ?? '';
      if (sid.isNotEmpty) return _seriesCat[sid] ?? '';
    }
    return '';
  }

  Future<void> _loadFilms() async {
    final films = await ApiService.getFilms(force: false);
    final serverCats = await ApiService.getCategories(force: false);
    if (!mounted) return;

    _seriesCat.clear();
    for (final f in films) {
      if (f.type == 'film') continue;
      final sid = f.seriesId ?? '';
      final c = f.category.trim();
      if (sid.isNotEmpty && c.isNotEmpty) {
        _seriesCat.putIfAbsent(sid, () => c);
      }
    }

    // Genres: admin order first, then anything else found on films
    final seen = <String>{};
    final genres = <String>[];
    void add(String c) {
      final t = c.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) genres.add(t);
    }

    for (final c in serverCats) {
      add(c);
    }
    for (final f in films) {
      add(_catOf(f));
    }

    final trending =
    films.where((f) => f.isTrending && f.type == 'film').toList();
    final terms = await _loadTrendingTerms(trending);
    if (!mounted) return;

    setState(() {
      _allFilms = films;
      _trendingFilms = trending;
      _genres = genres;
      _trendingTerms = terms;
      _isLoading = false;
    });
  }

  /// ADMIN HOOK: the "Search Trending" list from the admin panel (extras.php -> "trending")
  /// will be plugged in here. For now it shows the titles of trending films.
  Future<List<String>> _loadTrendingTerms(List<ShortFilm> trending) async {
    final out = <String>[];
    final seen = <String>{};
    for (final f in trending) {
      final t = f.title.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) out.add(t);
      if (out.length >= 8) break;
    }
    return out;
  }

  // ───────── recent searches ─────────
  Future<void> _loadRecent() async {
    final p = await SharedPreferences.getInstance();
    final l = p.getStringList(_kRecent) ?? <String>[];
    if (mounted) setState(() => _recent = l);
  }

  Future<void> _saveRecent(String term) async {
    final t = term.trim();
    if (t.length < 2) return;
    final list = <String>[
      t,
      ..._recent.where((e) => e.toLowerCase() != t.toLowerCase()),
    ];
    _recent = list.take(8).toList();
    if (mounted) setState(() {});
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kRecent, _recent);
  }

  Future<void> _removeRecent(String term) async {
    _recent = _recent.where((e) => e != term).toList();
    if (mounted) setState(() {});
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kRecent, _recent);
  }

  Future<void> _clearRecent() async {
    _recent = [];
    if (mounted) setState(() {});
    final p = await SharedPreferences.getInstance();
    await p.remove(_kRecent);
  }
  // ───────── ANI + accurate matching ─────────
  Future<void> _loadAni() async {
    try {
      final r = await Future.wait<dynamic>([AniApi.titles(), AniApi.servers()]);
      if (!mounted) return;
      final t = r[0] as List<AniMedia>;
      setState(() {
        _aniAll = t;
        _aniServers = r[1] as List<AniServer>;
        _aniFilms = t.map((m) => aniToFilm(m)).toList();
        _aniById
          ..clear()
          ..addEntries(t.map((m) => MapEntry('ani_${m.id}', m)));
      });
    } catch (_) {/* ANI load na ho to sirf Home ke results */}
  }

  bool _isAni(ShortFilm f) => '${f.id}'.startsWith('ani_');

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  int _lev(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var v = prev[j] + 1;
        if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
        if (prev[j - 1] + cost < v) v = prev[j - 1] + cost;
        cur[j] = v;
      }
      prev = cur;
    }
    return prev[b.length];
  }

  /// k (query ka ek word) title ke word w se milta hai? (prefix ya chhoti spelling galti)
  bool _near(String k, String w) {
    if (w.startsWith(k)) return true;
    if (k.length < 4) return false;
    final lim = k.length >= 8 ? 2 : 1;
    if (_lev(k, w) <= lim) return true;
    if (w.length > k.length && _lev(k, w.substring(0, k.length)) <= lim) return true;
    return false;
  }

  /// 0 = match nahi. Jitna zyada utna behtar match
  double _score(String q, ShortFilm f) {
    final t = _norm(f.title);
    if (t.isEmpty) return 0;
    final c = _isAni(f) ? '' : _norm(f.creator);
    final d = _norm(f.description);
    if (t == q) return 100;
    if (t.startsWith(q)) return 90;
    if (' $t '.contains(' $q ')) return 85;
    final toks = q.split(' ');
    final words = t.split(' ');
    if (toks.every((k) => words.any((w) => w.startsWith(k)))) return 80;
    if (t.contains(q)) return 72;
    if (t.replaceAll(' ', '').contains(q.replaceAll(' ', ''))) return 68;
    if (toks.every((k) => t.contains(k))) return 62;
    if (c.isNotEmpty && (c.contains(q) || toks.every((k) => '$t $c'.contains(k)))) return 50;
    if (toks.every((k) => words.any((w) => _near(k, w)))) return 45;
    if (q.length >= 3 && d.contains(q)) return 20;
    return 0;
  }
  // ───────── search logic ─────────
  bool get _isSearching =>
      _searchController.text.trim().isNotEmpty || _genre != null;

  List<ShortFilm> get _results {
    final q = _norm(_searchController.text);
    final g = _genre?.toLowerCase();
    final pool = <ShortFilm>[..._allFilms, ..._aniFilms];
    final hits = <(ShortFilm, double, int)>[];
    for (var i = 0; i < pool.length; i++) {
      final f = pool[i];
      if (g != null && _catOf(f).toLowerCase() != g) continue;
      if (q.isEmpty) {
        hits.add((f, 0, i));
        continue;
      }
      final s = _score(q, f);
      if (s > 0) hits.add((f, s, i));
    }
    if (q.isNotEmpty) {
      hits.sort((a, b) {
        final c = b.$2.compareTo(a.$2);
        return c != 0 ? c : a.$3.compareTo(b.$3);
      });
    }
    return [for (final h in hits) h.$1];
  }

  void _useTerm(String term) {
    _searchController.text = term;
    _searchController.selection = TextSelection.collapsed(offset: term.length);
    _saveRecent(term);
    _focus.unfocus();
    setState(() => _genre = null);
  }

  void _onBack() {
    if (_isSearching) {
      _searchController.clear();
      setState(() => _genre = null);
      _focus.unfocus();
      return;
    }
    // On the Search tab this goes back to the Home tab (MainShell handles it)
    Navigator.of(context).maybePop();
  }

  void _openFilm(ShortFilm film) {
    _saveRecent(_searchController.text);
    if (_isAni(film)) {
      final m = _aniById['${film.id}'];
      if (m != null) openAni(context, m, _aniServers, _aniAll);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FilmDetailsScreen(film: film),
      ),
    );
  }

  // ───────── "Request to add" (unchanged) ─────────
  /// If a film is not found, the user can send its name (shows on the admin Requests page)
  Future<void> _requestAdd() async {
    final ctrl = TextEditingController(text: _searchController.text.trim());
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14141F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Request a short film',
          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 80,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Film name',
            hintStyle: TextStyle(color: Colors.white38),
            counterStyle: TextStyle(color: Colors.white38),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white24),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: AppTheme.primaryNeon),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text(
              'Send',
              style: TextStyle(color: AppTheme.primaryNeon, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (text == null || text.length < 2 || !mounted) return;

    final res = await ApiService.sendRequest(text);
    if (!mounted) return;
    final msg = res == 'ok'
        ? 'Request sent. Thank you!'
        : res == 'limit'
        ? 'Daily request limit reached. Try again tomorrow.'
        : 'Could not send. Please check your internet and try again.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  // ───────── UI pieces ─────────
  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 20),
            onPressed: _onBack,
          ),
          Expanded(
            child: GlassCard(
              blur: 15,
              opacity: 0.14,
              borderRadius: BorderRadius.circular(30),
              borderColor: Colors.white.withValues(alpha: 0.24),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      color: AppTheme.primaryNeon, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _focus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (v) => _saveRecent(v),
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: const InputDecoration(
                        hintText: 'Search short films, creators...',
                        hintStyle:
                        TextStyle(color: AppTheme.textMuted, fontSize: 14),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () => _searchController.clear(),
                      child: const Icon(Icons.close_rounded,
                          color: AppTheme.textMuted, size: 20),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(String t, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: AppTheme.primaryNeon,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _termChip(String term, IconData icon, {VoidCallback? onRemove}) {
    return GestureDetector(
      onTap: () => _useTerm(term),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppTheme.textMuted),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                term,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppTheme.textPrimary, fontSize: 13),
              ),
            ),
            if (onRemove != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onRemove,
                child: const Icon(Icons.close_rounded,
                    size: 16, color: AppTheme.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _genreChip(String g) {
    return GestureDetector(
      onTap: () {
        _focus.unfocus();
        setState(() => _genre = g);
      },
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Text(
          g,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// Browse by Genre: 2 rows, scrolls sideways
  Widget _genreRows() {
    final top = <String>[];
    final bottom = <String>[];
    for (var i = 0; i < _genres.length; i++) {
      (i.isEven ? top : bottom).add(_genres[i]);
    }
    Widget row(List<String> l) => Row(children: [for (final g in l) _genreChip(g)]);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row(top),
          if (bottom.isNotEmpty) ...[
            const SizedBox(height: 10),
            row(bottom),
          ],
        ],
      ),
    );
  }

  Widget _discoveryView() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        if (_recent.isEmpty && _genres.isEmpty)
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: AppTheme.liquid(),
            child: const Text('Nothing to show yet. Type a title to search.'),
          ),
        if (_recent.isNotEmpty) ...[
          _title(
            'Recent Searches',
            trailing: TextButton(
              onPressed: _clearRecent,
              child: const Text('Clear',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _recent)
                  _termChip(t, Icons.history_rounded,
                      onRemove: () => _removeRecent(t)),
              ],
            ),
          ),
        ],
        if (_trendingTerms.isNotEmpty) ...[
          _title('Trending Searches'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in _trendingTerms)
                  _termChip(t, Icons.trending_up_rounded),
              ],
            ),
          ),
        ],
        if (_genres.isNotEmpty) ...[
          _title('Browse by Genre'),
          _genreRows(),
        ],
        if (_trendingFilms.isNotEmpty) ...[
          const SizedBox(height: 8),
          FilmRow(
            title: 'Trending Now',
            films: _trendingFilms,
            onFilmTap: _openFilm,
          ),
        ],
      ],
    );
  }

  Widget _genreBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.primaryNeon,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _genre ?? '',
                  style: const TextStyle(
                      color: Colors.black,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => setState(() => _genre = null),
                  child: const Icon(Icons.close_rounded,
                      size: 16, color: Colors.black),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.movie_filter_outlined,
              size: 50, color: AppTheme.primaryNeon.withValues(alpha: 0.5)),
          const SizedBox(height: 12),
          const Text(
            'No Short Films Found',
            style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try searching with a different keyword or genre',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _requestAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Request to add'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryNeon,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              padding:
              const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultsView() {
    final list = _results;
    return Column(
      children: [
        if (_genre != null) _genreBar(),
        Expanded(
          child: list.isEmpty
              ? _emptyView()
              : GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.53,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            itemCount: list.length,
            itemBuilder: (context, index) {
              final film = list[index];
              final card = FilmCard(film: film, onTap: () => _openFilm(film));
              if (!_isAni(film)) return card;
              return Stack(fit: StackFit.expand, children: [
                card,
                Positioned(
                  top: 8,
                  left: 8,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: AppTheme.primaryNeon, borderRadius: BorderRadius.circular(6)),
                      child: const Text('ANI', style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ),
              ]);
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: _isLoading
                  ? const CustomLoader(message: 'SEARCHING ARCHIVE...')
                  : (_isSearching ? _resultsView() : _discoveryView()),
            ),
          ],
        ),
      ),
    );
  }
}