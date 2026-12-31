import 'dart:convert';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:http/http.dart' as http;

/// NOXFLIX website ka link (https se shuru, last me / nahi)
const String kAniBaseUrl = 'https://apknox.online/ptest/calude';

int? _i(dynamic v) => v == null ? null : int.tryParse('$v');
String? _s(dynamic v) => (v == null || '$v'.isEmpty) ? null : '$v';

class AniMedia {
  final int id;
  final String title, type;
  final String? tmdbId, year, poster, backdrop, overview, okId;
  final int? seasons, episodes;
  /// Kaha dikhana hai: 'ani' | 'home' | 'both' (website admin se)
  final String placement;
  /// Website admin ki category ids
  final List<int> cats;
  /// null = All servers, warna sirf ye server keys
  final List<String>? servers;
  /// Har season me kitne episodes, jaise [12, 8]
  final List<int>? seasonEps;
  /// Kitne episodes ke paas ok.ru link hai
  final int? okEps;
  /// Titles API se seedha aayi hui cast & meta (credits.php ke bina bhi kaam kare)
  final List<AniCastMember> cast;
  final String tagline, director;
  final double? rating;
  final int? runtime;
  final List<String> genres;

  AniMedia({
    required this.id,
    required this.title,
    required this.type,
    this.tmdbId,
    this.year,
    this.poster,
    this.backdrop,
    this.overview,
    this.okId,
    this.seasons,
    this.episodes,
    this.placement = 'ani',
    this.cats = const [],
    this.servers,
    this.seasonEps,
    this.okEps,
    this.cast = const [],
    this.tagline = '',
    this.director = '',
    this.rating,
    this.runtime,
    this.genres = const [],
  });
  bool get showAni => placement == 'ani' || placement == 'both';
  bool get showHome => placement == 'home' || placement == 'both';
  bool get isTv => type == 'tv';

  AniDetails? get embeddedDetails =>
      (cast.isNotEmpty || tagline.isNotEmpty || director.isNotEmpty || genres.isNotEmpty || (rating ?? 0) > 0 || (runtime ?? 0) > 0)
          ? AniDetails(
              tagline: tagline,
              overview: overview ?? '',
              rating: rating,
              runtime: runtime,
              genres: genres,
              cast: cast,
              director: director,
            )
          : null;

  factory AniMedia.fromJson(Map<String, dynamic> j) {
    final meta = j['meta_json'] is Map ? Map<String, dynamic>.from(j['meta_json'] as Map) : const <String, dynamic>{};
    final castRaw = j['cast_json'] is List ? (j['cast_json'] as List) : const [];
    return AniMedia(
      id: _i(j['id']) ?? 0,
      title: '${j['title'] ?? ''}',
      type: '${j['type'] ?? 'movie'}',
      tmdbId: _s(j['tmdb_id']),
      year: _s(j['year']),
      poster: _s(j['poster_url']),
      backdrop: _s(j['backdrop_url']),
      overview: _s(j['overview']),
      okId: _s(j['ok_id']),
      seasons: _i(j['seasons']),
      episodes: _i(j['episodes']),
      placement: (_s(j['placement']) ?? 'ani').toLowerCase(),
      cats: j['cats'] is List ? [for (final c in j['cats']) if (_i(c) != null) _i(c)!] : const [],
      servers: j['servers'] is List ? [for (final s in j['servers']) '$s'] : null,
      seasonEps: j['season_eps'] is List ? [for (final n in j['season_eps']) _i(n) ?? 0] : null,
      okEps: _i(j['ok_eps']),
      cast: [for (final c in castRaw) if (c is Map) AniCastMember.fromJson(Map<String, dynamic>.from(c))],
      tagline: '${meta['tagline'] ?? ''}',
      director: '${meta['director'] ?? ''}',
      rating: meta['rating'] is num ? (meta['rating'] as num).toDouble() : double.tryParse('${meta['rating']}'),
      runtime: _i(meta['runtime']),
      genres: meta['genres'] is List ? [for (final g in meta['genres']) '$g'] : const [],
    );
  }
}

/// Website admin ki row / category.
/// kind: 'custom' (tumhari banayi) ya fixed: 'recent', 'movies', 'series' (ANI tab),
/// 'ani_movies', 'ani_series' (Home).
/// placement: 'ani' | 'home' | 'both'. sortOrder = ANI tab ka order, homeOrder = Home ka order.
class AniCat {
  final int id;
  final String name, kind, placement;
  final int sortOrder, homeOrder;
  /// true = website naya hai (kind field bhejta hai). false = purana server.
  final bool hasKind;
  AniCat({required this.id, required this.name, this.kind = 'custom', this.placement = 'ani', this.sortOrder = 0, this.homeOrder = 0, this.hasKind = false});
  factory AniCat.fromJson(Map<String, dynamic> j) => AniCat(
    id: _i(j['id']) ?? 0,
    name: '${j['name'] ?? ''}',
    kind: _s(j['kind']) ?? 'custom',
    placement: (_s(j['placement']) ?? 'ani').toLowerCase(),
    sortOrder: _i(j['sort_order']) ?? 0,
    homeOrder: _i(j['home_order']) ?? 0,
    hasKind: j.containsKey('kind'),
  );
}

class AniEp {
  final int season, ep;
  final String? name;
  /// null = All servers
  final List<String>? servers;
  /// ok.ru video ID (direct play + download)
  final String? okId;
  AniEp({required this.season, required this.ep, this.name, this.servers, this.okId});
  factory AniEp.fromJson(Map<String, dynamic> j) => AniEp(
    season: _i(j['season']) ?? 1,
    ep: _i(j['ep']) ?? 1,
    name: _s(j['name']),
    servers: ('${j['server_mode']}' == 'selected' && j['servers'] is List) ? [for (final s in j['servers']) '$s'] : null,
    okId: _s(j['ok_id']),
  );
}

class AniServer {
  final int id;
  final String name, movieTpl, tvTpl, key;
  final bool sandbox;
  AniServer({required this.id, required this.name, required this.movieTpl, required this.tvTpl, required this.sandbox, this.key = ''});
  factory AniServer.fromJson(Map<String, dynamic> j) => AniServer(
    id: _i(j['id']) ?? 0,
    name: '${j['name']}',
    movieTpl: '${j['movie_template']}',
    tvTpl: '${j['tv_template']}',
    sandbox: (_i(j['sandbox']) ?? 1) != 0,
    key: '${j['provider_key'] ?? ''}',
  );
  String urlFor(AniMedia m, int season, int episode) => (m.isTv ? tvTpl : movieTpl)
      .replaceAll('{tmdbId}', Uri.encodeComponent(m.tmdbId ?? ''))
      .replaceAll('{season}', '$season')
      .replaceAll('{episode}', '$episode')
      .replaceAll('{color}', 'f3264d')
      .replaceAll('{color_name}', 'red');
}

class AniDownloadServer {
  final int id;
  final String key;
  final String name;
  final String sourceType; // 'api' | 'hls' | 'mp4' | 'web'
  final String movieTpl;
  final String tvTpl;
  final bool downloadAllowed;

  AniDownloadServer({
    required this.id,
    required this.key,
    required this.name,
    required this.sourceType,
    required this.movieTpl,
    required this.tvTpl,
    this.downloadAllowed = true,
  });

  factory AniDownloadServer.fromJson(Map<String, dynamic> j) => AniDownloadServer(
    id: _i(j['id']) ?? 0,
    key: '${j['server_key'] ?? ''}',
    name: '${j['name'] ?? ''}',
    sourceType: ('${j['source_type'] ?? 'web'}').toLowerCase(),
    movieTpl: '${j['movie_template'] ?? ''}',
    tvTpl: '${j['tv_template'] ?? ''}',
    downloadAllowed: j['download_allowed'] == true || (_i(j['download_allowed']) ?? 1) != 0,
  );

  String urlFor(AniMedia m, int season, int episode) => (m.isTv ? tvTpl : movieTpl)
      .replaceAll('{tmdbId}', Uri.encodeComponent(m.tmdbId ?? ''))
      .replaceAll('{season}', '$season')
      .replaceAll('{episode}', '$episode');
}

class AniPromo {
  final String img, url, title;
  AniPromo({required this.img, required this.url, required this.title});
}

class AniCastMember {
  final String name, character, photoUrl;
  AniCastMember({required this.name, required this.character, required this.photoUrl});
  factory AniCastMember.fromJson(Map<String, dynamic> j) => AniCastMember(
    name: '${j['name'] ?? ''}',
    character: '${j['character'] ?? ''}',
    photoUrl: '${j['photo'] ?? ''}',
  );
}

class AniDetails {
  final String tagline, overview, director;
  final double? rating;
  final int? runtime;
  final List<String> genres;
  final List<AniCastMember> cast;
  AniDetails({
    required this.tagline,
    required this.overview,
    this.director = '',
    this.rating,
    this.runtime,
    this.genres = const [],
    this.cast = const [],
  });
  factory AniDetails.fromJson(Map<String, dynamic> j) => AniDetails(
    tagline: '${j['tagline'] ?? ''}',
    overview: '${j['overview'] ?? ''}',
    director: '${j['director'] ?? ''}',
    rating: j['rating'] is num ? (j['rating'] as num).toDouble() : double.tryParse('${j['rating']}'),
    runtime: _i(j['runtime']),
    genres: j['genres'] is List ? [for (final g in j['genres']) '$g'] : const [],
    cast: j['cast'] is List
        ? [for (final c in j['cast']) if (c is Map) AniCastMember.fromJson(Map<String, dynamic>.from(c))]
        : const [],
  );
}

class AniApi {
  static const _ua = 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36';
  static String? _cookie; // free hosting ka "__test" bot-check cookie

  static List<int> _hex(String h) => [for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];

  /// InfinityFree jaisi hosting ek JS challenge (aes.js) bhejti hai. Use yaha solve karte hain.
  static String? _solve(String html) {
    final m = RegExp(r'toNumbers\("([0-9a-fA-F]+)"\)').allMatches(html).map((e) => e.group(1)!).toList();
    if (m.length < 3) return null;
    try {
      final key = enc.Key(enc.Encrypted.fromBase16(m[0]).bytes);
      final iv = enc.IV(enc.Encrypted.fromBase16(m[1]).bytes);
      final aes = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: null));
      final out = aes.decryptBytes(enc.Encrypted(Uint8List.fromList(_hex(m[2]))), iv: iv);
      return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    } catch (_) {
      return null;
    }
  }

  static Future<http.Response> _req(String url) => http
      .get(Uri.parse(url), headers: {'User-Agent': _ua, if (_cookie != null) 'Cookie': '__test=$_cookie'})
      .timeout(const Duration(seconds: 20));

  /// URL me pehle se ? ho to & lagao
  static String _withI(String u) => '$u${u.contains('?') ? '&' : '?'}i=1';

  static Future<Map<String, dynamic>> _get(String path) async {
    var url = '$kAniBaseUrl/api/$path';
    var r = await _req(_cookie != null ? _withI(url) : url);
    if (r.body.contains('aes.js')) {
      final c = _solve(r.body);
      if (c == null) throw Exception('Website bot-check solve nahi hua');
      _cookie = c;
      r = await _req(_withI(url));
      if (r.body.contains('aes.js')) throw Exception('Website bot-check block kar raha hai');
    }
    final body = r.body.trimLeft();
    if (!body.startsWith('{') && !body.startsWith('[')) {
      final snip = body.replaceAll(RegExp(r'\s+'), ' ');
      throw Exception('HTTP ${r.statusCode}: JSON nahi, HTML mila\nURL: ${r.request?.url}\n${snip.substring(0, snip.length > 220 ? 220 : snip.length)}');
    }
    final d = jsonDecode(body);
    if (r.statusCode != 200) throw Exception(d is Map ? (d['error'] ?? 'Request failed') : 'Request failed');
    return d as Map<String, dynamic>;
  }

  /// Website API newest-first deta hai: index 0 = sabse naya
  static Future<List<AniMedia>> titles() async =>
      ((await _get('titles.php'))['titles'] as List).map((e) => AniMedia.fromJson(e as Map<String, dynamic>)).toList();

  static Future<List<AniServer>> servers() async =>
      ((await _get('providers.php'))['providers'] as List).map((e) => AniServer.fromJson(e as Map<String, dynamic>)).toList();

  static Future<List<AniCat>> cats() async =>
      ((await _get('cats.php'))['cats'] as List).map((e) => AniCat.fromJson(e as Map<String, dynamic>)).toList();

  /// cats fail ho to null (screen purane default order par chalegi)
  static Future<List<AniCat>?> catsOrNull() async {
    try {
      return await cats();
    } catch (_) {
      return null;
    }
  }

  /// Website admin ne ANI hero banner ke liye jo titles tick kiye (order me). Fail ho to null
  /// list: 'ani' = ANI page ka hero, 'home' = Home page ka hero. Fail ho to null
  static Future<List<int>?> heroIds({String list = 'ani'})

  async {
    try {
      final l = (await _get(list == 'ani' ? 'hero.php' : 'hero.php?list=$list'))['hero'] as List;
      return [for (final e in l) if (e is Map && _i(e['title_id']) != null) _i(e['title_id'])!];
    } catch (e) {
      // ignore: avoid_print
      print('ANI heroIds error: $e');
      return null;
    }
  }
  /// Home promo banner. OFF / fail ho to null
  static Future<AniPromo?> promo() async {
    try {
      final j = await _get('promo.php');
      final img = '${j['img'] ?? ''}', url = '${j['url'] ?? ''}';
      if ((_i(j['on']) ?? 0) == 0 || img.isEmpty || url.isEmpty) return null;
      return AniPromo(img: img, url: url, title: '${j['title'] ?? ''}');
    } catch (_) {
      return null;
    }
  }

  static Future<List<AniEp>> episodes(int titleId) async =>
      ((await _get('episodes.php?title_id=$titleId'))['episodes'] as List).map((e) => AniEp.fromJson(e as Map<String, dynamic>)).toList();

  static Future<List<AniDownloadServer>> downloadServers() async {
    final list = ((await _get('dl_servers.php'))['servers'] as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((e) => AniDownloadServer.fromJson(Map<String, dynamic>.from(e)))
        .where((s) => s.downloadAllowed && s.name.isNotEmpty)
        .toList();
  }

  static Future<AniDetails?> details(String tmdbId, String type) async {
    if (tmdbId.trim().isEmpty) return null;
    try {
      final j = await _get('credits.php?tmdb_id=${Uri.encodeComponent(tmdbId)}&type=${type == 'tv' ? 'tv' : 'movie'}');
      return AniDetails.fromJson(j);
    } catch (_) {
      return null;
    }
  }
}