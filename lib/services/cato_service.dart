import 'dart:convert';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Cato ke andar ek poori series: naam + uske episodes ki ids (season/episode ke order me).
class CatoSeries {
  final String id;
  final String name;
  final List<String> eps;
  const CatoSeries({required this.id, required this.name, required this.eps});
}

/// Admin ke "Cato" tab ki ek category + usme tag ki hui films/episodes ki ids.
class CatoCategory {
  final String id;
  final String name;
  final String poster;
  final Set<String> ids;
  final List<CatoSeries> series;

  const CatoCategory({
    required this.id,
    required this.name,
    required this.poster,
    required this.ids,
    this.series = const [],
  });
}

/// extras.php se Cato categories laata hai (InfinityFree challenge khud solve karta hai).
/// Koi bhi error aaye to throw nahi karta: purana cache ya khaali list deta hai.
class CatoService {
  static const String _url = 'https://apknox.online/noxflixmob/extras.php?i=1';

  static const Map<String, String> _headers = {
    'User-Agent':
    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120.0 Mobile Safari/537.36',
    'Accept': 'application/json',
  };

  static String? _cookie;
  static List<CatoCategory> _cache = [];
  static DateTime? _at;
  static const Duration _ttl = Duration(seconds: 30);

  /// true = pichla fetch fail hua (net/server)
  static bool lastFailed = false;

  static List<int> _hex(String s) => List.generate(
      s.length ~/ 2, (i) => int.parse(s.substring(i * 2, i * 2 + 2), radix: 16));

  static String? _solve(String html) {
    try {
      final m = RegExp(r'toNumbers\("([0-9a-fA-F]+)"\)').allMatches(html).toList();
      if (m.length < 3) return null;
      final key = enc.Key(Uint8List.fromList(_hex(m[0].group(1)!)));
      final iv = enc.IV(Uint8List.fromList(_hex(m[1].group(1)!)));
      final data = enc.Encrypted(Uint8List.fromList(_hex(m[2].group(1)!)));
      final out = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: null))
          .decryptBytes(data, iv: iv);
      return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    } catch (e) {
      debugPrint('CATO solve error: $e');
      return null;
    }
  }

  static Future<http.Response> _get() {
    return http
        .get(Uri.parse(_url), headers: {
      ..._headers,
      if (_cookie != null) 'Cookie': '__test=$_cookie',
    })
        .timeout(const Duration(seconds: 15));
  }

  static Future<List<CatoCategory>> load({bool force = false}) async {
    if (!force && _at != null && DateTime.now().difference(_at!) < _ttl) {
      return _cache;
    }
    try {
      var r = await _get();
      if (r.body.contains('aes.js') || r.body.contains('slowAES')) {
        final c = _solve(r.body);
        if (c != null) {
          _cookie = c;
          r = await _get();
        }
      }
      debugPrint('CATO status: ${r.statusCode}');
      if (r.statusCode == 200) {
        final j = json.decode(utf8.decode(r.bodyBytes));
        final raw = (j is Map) ? j['cato'] : null;
        final out = <CatoCategory>[];
        if (raw is List) {
          for (final e in raw) {
            if (e is! Map) continue;
            final ids = <String>{};
            final rawIds = e['ids'];
            if (rawIds is List) {
              for (final x in rawIds) {
                ids.add('$x');
              }
            }
            final series = <CatoSeries>[];
            final rawSer = e['series'];
            if (rawSer is List) {
              for (final s in rawSer) {
                if (s is! Map) continue;
                final eps = <String>[];
                final rawEps = s['eps'];
                if (rawEps is List) {
                  for (final x in rawEps) {
                    eps.add('$x');
                  }
                }
                series.add(CatoSeries(
                    id: '${s['id']}', name: '${s['name']}', eps: eps));
              }
            }
            out.add(CatoCategory(
              id: '${e['id']}',
              name: '${e['name']}',
              poster: '${e['poster'] ?? ''}'.trim(),
              ids: ids,
              series: series,
            ));
          }
        }
        _cache = out;
        _at = DateTime.now();
        lastFailed = false;
        return out;
      }
    } catch (e) {
      debugPrint('CATO error: $e');
    }
    lastFailed = true;
    return _cache;
  }
}