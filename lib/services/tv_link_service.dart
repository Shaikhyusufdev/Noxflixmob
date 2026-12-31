import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../ani/ani_api.dart';

// ====== APNI VALUES ======
const tvDbUrl = 'https://noxflix-a2477-default-rtdb.asia-southeast1.firebasedatabase.app';
const tvApiUrl = 'https://apknox.online/noxflixmob/api.php?i=1';

class TvFilm {
  final String title, poster, embed;
  TvFilm(this.title, this.poster, this.embed);

  static String _s(Map j, List<String> keys) {
    for (final k in keys) {
      final v = j[k];
      if (v != null && '$v'.trim().isNotEmpty) return '$v'.trim();
    }
    return '';
  }

  factory TvFilm.fromJson(Map j) {
    final raw = _s(j, [
      'okRuVideoId', 'embed', 'okru_id', 'ok_id', 'video_id', 'videoId'
    ]);
    final m = RegExp(r'(\d{6,})').firstMatch(raw);
    final embed = m != null
        ? 'https://ok.ru/videoembed/${m.group(1)}'
        : (raw.startsWith('http') ? raw : '');
    var title = _s(j, ['title', 'name']);
    if ('${j['type']}' == 'episode') {
      // Episode ka title: "Series Name S1 E2"
      final sn = _s(j, ['seriesName']);
      final se = _s(j, ['season']);
      final ep = _s(j, ['episode']);
      final tag = [if (se.isNotEmpty) 'S$se', if (ep.isNotEmpty) 'E$ep'].join(' ');
      final composed = [if (sn.isNotEmpty) sn, if (tag.isNotEmpty) tag].join(' ');
      if (composed.isNotEmpty) title = composed;
    }
    return TvFilm(
      title,
      _s(j, ['thumbnailUrl', 'poster', 'thumbnail', 'thumb', 'image']),
      embed,
    );
  }

  Map<String, dynamic> toJson() =>
      {'title': title, 'poster': poster, 'embed': embed};
}

class TvLinkService {
  static String? sid;
  static const _k = 'tv_sid';
  static final _rnd = Random();

  static Uri _u(String p) => Uri.parse('$tvDbUrl/$p.json');

  static Future<void> load() async {
    sid ??= (await SharedPreferences.getInstance()).getString(_k);
  }

  /// QR / text se session id nikalta hai.
  /// Chalte formats: "noxtv:<id>", "noxflix://pair?s=<id>", ya seedha "<id>"
  static String? parse(String raw) {
    final t = raw.trim();
    final idRe = RegExp(r'^[a-z0-9]{8,16}$');
    if (t.startsWith('noxtv:')) {
      final id = t.substring(6);
      return idRe.hasMatch(id) ? id : null;
    }
    final u = Uri.tryParse(t);
    if (u != null && u.scheme == 'noxflix') {
      final id = u.queryParameters['s'];
      return (id != null && idRe.hasMatch(id)) ? id : null;
    }
    return idRe.hasMatch(t) ? t : null;
  }

  /// Pair karta hai. null = success, warna error message.
  static Future<String?> pair(String raw) async {
    final id = parse(raw);
    if (id == null) return 'Ye NoxFlix TV ka QR nahi hai';
    try {
      final r = await http
          .get(_u('sessions/$id/tv'))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200 || r.body.trim() == 'null') {
        return 'QR purana hai. TV par naya QR dekho';
      }
      final w = await http
          .put(_u('sessions/$id/phone'),
          body: jsonEncode({
            'name': 'Phone',
            'ts': DateTime.now().millisecondsSinceEpoch
          }))
          .timeout(const Duration(seconds: 10));
      if (w.statusCode != 200) return 'Connect nahi hua (${w.statusCode})';
      sid = id;
      (await SharedPreferences.getInstance()).setString(_k, id);
      return null;
    } catch (_) {
      return 'Internet check karo';
    }
  }

  /// Pehle se connected TV abhi bhi zinda hai?
  static Future<bool> alive() async {
    if (sid == null) return false;
    try {
      final a = await http
          .get(_u('sessions/$sid/tv'))
          .timeout(const Duration(seconds: 8));
      final b = await http
          .get(_u('sessions/$sid/phone'))
          .timeout(const Duration(seconds: 8));
      return a.body.trim() != 'null' && b.body.trim() != 'null';
    } catch (_) {
      return false;
    }
  }

  static Future<void> send(String type, [dynamic value]) async {
    if (sid == null) return;
    final cmd = {
      'id': '${DateTime.now().millisecondsSinceEpoch}-${_rnd.nextInt(99999)}',
      'type': type,
      if (value != null) 'value': value,
    };
    try {
      await http
          .put(_u('sessions/$sid/cmd'), body: jsonEncode(cmd))
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  /// ANI title TV par chalao. Link phone resolve nahi karta, TV khud server URL banata hai.
  /// Movie ke liye season/episode ignore hote hain.
  static Future<void> playAni(AniMedia m, {int season = 1, int episode = 1}) => send('play', {
    'src': 'ani',
    'id': m.id,
    'title': m.title,
    'poster': m.poster ?? '',
    'tmdb': m.tmdbId ?? '',
    'tv': m.isTv,
    'season': season,
    'episode': episode,
    if (m.servers != null && m.servers!.isNotEmpty) 'servers': m.servers,
    if (m.seasonEps != null && m.seasonEps!.isNotEmpty) 'seasonEps': m.seasonEps,
  });

  static Future<Map<String, dynamic>?> state() async {
    if (sid == null) return null;
    try {
      final r = await http
          .get(_u('sessions/$sid/state'))
          .timeout(const Duration(seconds: 5));
      if (r.statusCode != 200 || r.body.trim() == 'null') return null;
      return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> disconnect() async {
    final id = sid;
    sid = null;
    (await SharedPreferences.getInstance()).remove(_k);
    if (id == null) return;
    try {
      await http
          .delete(_u('sessions/$id/phone'))
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  static Future<List<TvFilm>> films() async {
    final r = await http
        .get(Uri.parse(tvApiUrl))
        .timeout(const Duration(seconds: 20));
    final d = jsonDecode(utf8.decode(r.bodyBytes));
    List? list;
    if (d is List) {
      list = d;
    } else if (d is Map) {
      for (final k in ['films', 'movies', 'videos', 'data', 'items', 'shorts']) {
        if (d[k] is List) {
          list = d[k] as List;
          break;
        }
      }
      if (list == null) {
        for (final v in d.values) {
          if (v is List) {
            list = v;
            break;
          }
        }
      }
    }
    return (list ?? [])
        .whereType<Map>()
        .map((e) => TvFilm.fromJson(e))
        .where((f) => f.embed.isNotEmpty)
        .toList();
  }
}