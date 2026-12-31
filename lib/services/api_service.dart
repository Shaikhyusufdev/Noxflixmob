import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/short_film.dart';
import '../models/series_model.dart';
import '../widgets/update_dialog.dart'; // isNewerVersion()
import 'app_cache.dart';

class ApiService {
  // InfinityFree ke liye ?i=1 zaroori hai
  static const String apiUrl = 'https://apknox.online/noxflixmob/api.php?i=1';
  static const String updateUrl =
      'https://apknox.online/noxflixmob/update.php?i=1';
  static const String trackUrl = 'https://apknox.online/noxflixmob/track.php';

  static const Map<String, String> _headers = {
    'User-Agent':
    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120.0 Mobile Safari/537.36',
    'Accept': 'application/json',
  };

  /// Pichli films fetch fail hui? (true = network / server error)
  /// Home screen isse "No internet" page dikhata hai. Ab koi fake films nahi aati.
  static bool lastFetchFailed = false;

  // ── Simple in-memory cache (30 sec) taaki ek screen par baar-baar fetch na ho ──
  static Map<String, dynamic>? _cache;
  static DateTime? _cacheTime;
  static const Duration _cacheTtl = Duration(seconds: 30);

  /// Pull-to-refresh ke time ye call karo
  static void clearCache() {
    _cache = null;
    _cacheTime = null;
  }

  // ───────────────────────── INFINITYFREE CHALLENGE SOLVER ─────────────────────────
  static String? _testCookie;

  static List<int> _hexToBytes(String s) => List.generate(
      s.length ~/ 2, (i) => int.parse(s.substring(i * 2, i * 2 + 2), radix: 16));

  /// InfinityFree ka "aes.js" challenge solve karke __test cookie value deta hai
  static String? _solveChallenge(String html) {
    try {
      final m =
      RegExp(r'toNumbers\("([0-9a-fA-F]+)"\)').allMatches(html).toList();
      if (m.length < 3) return null;
      final key = enc.Key(Uint8List.fromList(_hexToBytes(m[0].group(1)!)));
      final iv = enc.IV(Uint8List.fromList(_hexToBytes(m[1].group(1)!)));
      final data =
      enc.Encrypted(Uint8List.fromList(_hexToBytes(m[2].group(1)!)));
      final out =
      enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: null))
          .decryptBytes(data, iv: iv);
      return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    } catch (e) {
      debugPrint('Challenge solve error: $e');
      return null;
    }
  }

  /// Koi bhi URL fetch karta hai (url na do to apiUrl)
  static Future<http.Response> _get([String? url]) {
    final headers = {
      ..._headers,
      if (_testCookie != null) 'Cookie': '__test=$_testCookie',
    };
    return http
        .get(Uri.parse(url ?? apiUrl), headers: headers)
        .timeout(const Duration(seconds: 15));
  }

  /// Challenge page aaye to solve karke dobara try karta hai
  static Future<http.Response> _getSolved(String url) async {
    var r = await _get(url);
    if (r.body.contains('slowAES') || r.body.contains('aes.js')) {
      final c = _solveChallenge(r.body);
      if (c != null) {
        _testCookie = c;
        r = await _get(url);
      }
    }
    return r;
  }

  // ───────────────────────── FETCH ─────────────────────────
  /// Server se data laata hai. Fail hone par null return karta hai
  /// (taaki pata chale ki network fail hua, "empty list" nahi).
  static Future<Map<String, dynamic>?> _fetchAll({bool force = false}) async {
    if (!force &&
        _cache != null &&
        _cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < _cacheTtl) {
      return _cache;
    }

    try {
      var response = await _get();

      // Agar JSON ki jagah challenge page aaya, to solve karke dobara try karo
      if (response.body.contains('slowAES') ||
          response.body.contains('aes.js')) {
        final cookie = _solveChallenge(response.body);
        if (cookie != null) {
          _testCookie = cookie;
          response = await _get();
        }
      }

      if (kDebugMode) {
        final body = response.body;
        debugPrint('API status: ${response.statusCode}');
        debugPrint(
            'API body: ${body.substring(0, body.length > 200 ? 200 : body.length)}');
      }

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        Map<String, dynamic>? result;

        if (decoded is Map) {
          result = Map<String, dynamic>.from(decoded);
        } else if (decoded is List) {
          // api.php abhi plain list deta hai
          result = {'films': decoded, 'series': []};
        }

        if (result != null) {
          _cache = result;
          _cacheTime = DateTime.now();
          lastFetchFailed = false;
          JsonCache.save('films', response.body);
          return result;
        }
      }
    } catch (e) {
      debugPrint('API error: $e');
    }
    lastFetchFailed = true;
    try {
      final old = await JsonCache.load('films');
      if (old != null) {
        final d = json.decode(old);
        if (d is Map) return Map<String, dynamic>.from(d);
        if (d is List) return {'films': d, 'series': []};
      }
    } catch (e) {
      debugPrint('JsonCache load error: $e');
    }
    return null;
  }
  // ───────────────────────── PARSING HELPERS ─────────────────────────
  static List<ShortFilm> _parseFilms(Map<String, dynamic> data) {
    final list = data['films'] as List? ?? [];
    final result = <ShortFilm>[];
    for (final f in list) {
      try {
        if (f is Map) {
          result.add(ShortFilm.fromJson(Map<String, dynamic>.from(f)));
        }
      } catch (e) {
        // ek kharab item poori list ko na gira de
        debugPrint('Film parse error: $e');
      }
    }
    return result;
  }

  static int _seasonNumber(String? season) {
    if (season == null) return 0;
    final m = RegExp(r'\d+').firstMatch(season);
    return m != null ? int.parse(m.group(0)!) : 0;
  }

  // ───────────────────────── PUBLIC API ─────────────────────────

  /// Saari entries (films + episodes). Network fail ho to khali list
  /// (aur [lastFetchFailed] = true).
  static Future<List<ShortFilm>> getFilms({bool force = false}) async {
    final data = await _fetchAll(force: force);
    if (data == null) return <ShortFilm>[];
    return _parseFilms(data);
  }

  /// Series list. Agar server 'series' na de, to episodes se bana leta hai.
  static Future<List<SeriesModel>> getSeries({bool force = false}) async {
    final data = await _fetchAll(force: force);
    if (data == null) return <SeriesModel>[];

    final seriesList = data['series'] as List? ?? [];
    if (seriesList.isNotEmpty) {
      final result = <SeriesModel>[];
      for (final s in seriesList) {
        try {
          if (s is Map) {
            result.add(SeriesModel.fromJson(Map<String, dynamic>.from(s)));
          }
        } catch (e) {
          debugPrint('Series parse error: $e');
        }
      }
      return result;
    }

    // Derive series from episodes
    final episodes = _parseFilms(data).where((f) => f.isSeries).toList();
    final Map<String, ShortFilm> firstByseries = {};
    for (final ep in episodes) {
      firstByseries.putIfAbsent(ep.seriesId!, () => ep);
    }
    return firstByseries.entries.map((e) {
      final ep = e.value;
      return SeriesModel(
        id: e.key,
        name: ep.seriesName ?? 'Series',
        category: ep.category,
        thumbnailUrl: ep.thumbnailUrl,
        bannerUrl: ep.bannerUrl,
        description: ep.description,
        creator: ep.creator,
        rating: ep.rating,
        year: ep.year,
        isFeatured: ep.isFeatured,
      );
    }).toList();
  }

  /// Hero banner ke liye
  static Future<List<ShortFilm>> getFeaturedFilms({bool force = false}) async {
    final films = await getFilms(force: force);
    final onlyFilms = films.where((f) => f.type == 'film').toList();
    final featured = onlyFilms.where((f) => f.isFeatured).toList();
    return featured.isEmpty ? onlyFilms.take(3).toList() : featured;
  }

  /// Trending
  static Future<List<ShortFilm>> getTrendingFilms({bool force = false}) async {
    final films = await getFilms(force: force);
    return films.where((f) => f.isTrending && f.type == 'film').toList();
  }

  /// Top 10 (rankNumber ke hisaab se)
  static Future<List<ShortFilm>> getTopTen({bool force = false}) async {
    final films = await getFilms(force: force);
    final ranked =
    films.where((f) => f.rankNumber != null && f.type == 'film').toList();
    ranked.sort((a, b) => a.rankNumber!.compareTo(b.rankNumber!));
    return ranked.take(10).toList();
  }

  /// Category filter
  static Future<List<ShortFilm>> getFilmsByCategory(String category) async {
    final films = await getFilms();
    if (category == 'All') return films.where((f) => f.type == 'film').toList();
    return films
        .where((f) =>
    f.type == 'film' &&
        f.category.toLowerCase() == category.toLowerCase())
        .toList();
  }

  /// Search (title / creator / category)
  static Future<List<ShortFilm>> searchFilms(String query) async {
    final q = query.trim().toLowerCase();
    final films = await getFilms();
    final onlyFilms = films.where((f) => f.type == 'film');
    if (q.isEmpty) return onlyFilms.toList();
    return onlyFilms
        .where((f) =>
    f.title.toLowerCase().contains(q) ||
        f.creator.toLowerCase().contains(q) ||
        f.category.toLowerCase().contains(q))
        .toList();
  }

  /// Ek series ke saare episodes (season + episode number se sorted)
  static Future<List<ShortFilm>> getEpisodesBySeries(String seriesId) async {
    final films = await getFilms();
    final eps = films.where((f) => f.seriesId == seriesId).toList();
    eps.sort((a, b) {
      final sCmp = _seasonNumber(a.season).compareTo(_seasonNumber(b.season));
      if (sCmp != 0) return sCmp;
      return (a.episode ?? 0).compareTo(b.episode ?? 0);
    });
    return eps;
  }

  /// Episodes season ke hisaab se grouped
  static Future<Map<String, List<ShortFilm>>> getEpisodesBySeasonForSeries(
      String seriesId) async {
    final episodes = await getEpisodesBySeries(seriesId);
    final Map<String, List<ShortFilm>> grouped = {};
    for (final ep in episodes) {
      final seasonKey = ep.season ?? 'Season 1';
      grouped.putIfAbsent(seasonKey, () => []).add(ep);
    }
    return grouped;
  }

  // ───────────────────────── UPDATE CHECK ─────────────────────────
  /// Update chahiye to {version, url, message} deta hai, warna null
  static Future<Map<String, String>?> checkUpdate() async {
    try {
      final r = await _getSolved(updateUrl);
      final b = r.body;
      debugPrint('UPDATE status: ${r.statusCode}');
      debugPrint('UPDATE body: ${b.length > 200 ? b.substring(0, 200) : b}');
      if (r.statusCode != 200) return null;

      final j = json.decode(b);
      if (j is! Map || j['on'] != true) {
        debugPrint('UPDATE: server par ON nahi hai');
        return null;
      }

      final latest = '${j['version']}';
      final url = '${j['url']}';
      if (latest.isEmpty || url.isEmpty) return null;

      final info = await PackageInfo.fromPlatform();
      debugPrint('UPDATE app=${info.version} server=$latest');
      if (!isNewerVersion(latest, info.version)) {
        debugPrint('UPDATE: app already updated');
        return null;
      }

      return {
        'version': latest,
        'url': url,
        'message': '${j['message'] ?? ''}',
      };
    } catch (e) {
      debugPrint('UPDATE error: $e');
      return null;
    }
  }

  // ───────────────────────── ANALYTICS ─────────────────────────
  static String? _deviceId;

  static Future<String> _getDeviceId() async {
    if (_deviceId != null) return _deviceId!;
    final p = await SharedPreferences.getInstance();
    var id = p.getString('device_id');
    if (id == null) {
      final rnd = Random.secure();
      id = List.generate(20, (_) => rnd.nextInt(16).toRadixString(16)).join();
      await p.setString('device_id', id);
    }
    return _deviceId = id;
  }

  /// event: 'open', 'play', 'ad'
  static Future<void> track(String event, {String title = ''}) async {
    try {
      final id = await _getDeviceId();
      final u =
          '$trackUrl?e=$event&d=$id&v=${Uri.encodeQueryComponent(title)}&i=1';
      final r = await _getSolved(u);
      debugPrint('TRACK $event -> ${r.statusCode} ${r.body}');
    } catch (e) {
      debugPrint('TRACK error: $e');
    }
  }

  // ───────────────────────── MULTI AUDIO ─────────────────────────
  static const String audiosUrl =
      'https://apknox.online/noxflixmob/audios.php?i=1';
  static Map<String, dynamic>? _audioCache;
  static DateTime? _audioCacheTime;

  /// Is film/episode ke audio options: [{label, id}, {label, id}].
  /// Dusri language na ho to khali list.
  static Future<List<Map<String, String>>> getAudios(String filmId) async {
    try {
      if (_audioCache == null ||
          _audioCacheTime == null ||
          DateTime.now().difference(_audioCacheTime!) > _cacheTtl) {
        final r = await _getSolved(audiosUrl);
        debugPrint('AUDIOS status: ${r.statusCode}');
        if (r.statusCode == 200) {
          final j = json.decode(r.body);
          _audioCache = j is Map ? Map<String, dynamic>.from(j) : {};
          _audioCacheTime = DateTime.now();
        }
      }
      final list = _audioCache?[filmId];
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((m) => {'label': '${m['label']}', 'id': '${m['id']}'})
          .toList();
    } catch (e) {
      debugPrint('AUDIOS error: $e');
      return [];
    }
  }

  // ───────────────────────── CATEGORIES (admin ke order me) ─────────────────────────
  static const String catsUrl =
      'https://apknox.online/noxflixmob/cats.php?i=1';
  static List<String>? _catsCache;
  static DateTime? _catsCacheTime;

  /// Admin panel ke order me category names. Fail ho to purana cache ya khali list.
  static Future<List<String>> getCategories({bool force = false}) async {
    if (!force &&
        _catsCache != null &&
        _catsCacheTime != null &&
        DateTime.now().difference(_catsCacheTime!) < _cacheTtl) {
      return _catsCache!;
    }
    try {
      final r = await _getSolved(catsUrl);
      debugPrint('CATS status: ${r.statusCode} ${r.body}');
      if (r.statusCode == 200) {
        final j = json.decode(r.body);
        if (j is List) {
          _catsCache =
              j.map((e) => '$e').where((e) => e.trim().isNotEmpty).toList();
          _catsCacheTime = DateTime.now();
          return _catsCache!;
        }
      }
    } catch (e) {
      debugPrint('CATS error: $e');
    }
    return _catsCache ?? [];
  }

  // ───────────────────────── OK.RU ACCOUNT (private group cookie) ─────────────────────────
  static const String cookieUrl =
      'https://apknox.online/noxflixmob/cookie.php';

  /// cookie.php se ek ok.ru account (cookie + user-agent). Server ya network fail ho to null.
  /// skip = jo account abhi fail hua use chhodke dusra do. Cookie ko kabhi log mat karna.
  static Future<Map<String, dynamic>?> getOkAccount(String token,
      {int skip = -1}) async {
    try {
      final u =
          '$cookieUrl?i=1&k=${Uri.encodeQueryComponent(token)}${skip >= 0 ? '&skip=$skip' : ''}';
      final r = await _getSolved(u);
      debugPrint('OKACC status: ${r.statusCode}');
      if (r.statusCode != 200) return null;
      final j = json.decode(r.body);
      return j is Map ? Map<String, dynamic>.from(j) : null;
    } catch (e) {
      debugPrint('OKACC error: $e');
      return null;
    }
  }

  /// Is account se resolve nahi hua (dusre se hua): admin panel me "EXPIRED" dikhane ke liye server ko batao
  static Future<void> reportOkBad(String token, int idx) async {
    try {
      await _getSolved(
          '$cookieUrl?i=1&k=${Uri.encodeQueryComponent(token)}&bad=$idx');

    } catch (e) {
      debugPrint('OKACC report error: $e');
    }
  }
  // ───────────────────────── FILM REQUEST ─────────────────────────
  static const String requestUrl =
      'https://apknox.online/noxflixmob/req.php';

  /// Return: 'ok' | 'limit' (roz ki limit) | 'error'
  static Future<String> sendRequest(String text) async {
    try {
      final id = await _getDeviceId();
      final u =
          '$requestUrl?i=1&d=$id&t=${Uri.encodeQueryComponent(text)}';
      final r = await _getSolved(u);
      debugPrint('REQ status: ${r.statusCode} ${r.body}');
      if (r.statusCode != 200) return 'error';
      final j = json.decode(r.body);
      if (j is Map && j['ok'] == true) return 'ok';
      if (j is Map && j['err'] == 'limit') return 'limit';
    } catch (e) {
      debugPrint('REQ error: $e');
    }
    return 'error';
  }
  // ───────────────────────── EXTRAS (admin: category posters + trending searches) ─────────────────────────
  static const String extrasUrl =
      'https://apknox.online/noxflixmob/extras.php?i=1';
  static Map<String, dynamic>? _extrasCache;
  static DateTime? _extrasCacheTime;

  /// extras.php ka poora JSON. Fail ho to purana cache ya khali map (kabhi throw nahi karta).
  static Future<Map<String, dynamic>> _fetchExtras({bool force = false}) async {
    if (!force &&
        _extrasCache != null &&
        _extrasCacheTime != null &&
        DateTime.now().difference(_extrasCacheTime!) < _cacheTtl) {
      return _extrasCache!;
    }
    try {
      final r = await _getSolved(extrasUrl);
      debugPrint('EXTRAS status: ${r.statusCode}');
      if (r.statusCode == 200) {
        final j = json.decode(r.body);
        if (j is Map) {
          _extrasCache = Map<String, dynamic>.from(j);
          _extrasCacheTime = DateTime.now();
          return _extrasCache!;
        }
      }
    } catch (e) {
      debugPrint('EXTRAS error: $e');
    }
    return _extrasCache ?? <String, dynamic>{};
  }

  /// Admin ke upload kiye category posters: {category naam (lowercase): url}. Fail ho to khali map.
  static Future<Map<String, String>> getCategoryPosters(
      {bool force = false}) async {
    final x = await _fetchExtras(force: force);
    final p = x['posters'];
    final out = <String, String>{};
    if (p is Map) {
      p.forEach((k, v) {
        final u = '$v'.trim();
        if (u.startsWith('http')) out['$k'.trim().toLowerCase()] = u;
      });
    }
    return out;
  }

  /// Admin ke likhe Trending Searches. Fail ho ya khali ho to khali list.
  static Future<List<String>> getTrendingTerms({bool force = false}) async {
    final x = await _fetchExtras(force: force);
    final t = x['trending'];
    if (t is! List) return [];
    return t.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
  }
}