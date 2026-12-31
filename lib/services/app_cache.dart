import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ok_resolver.dart';

/// Resolved ok.ru links ka cache: RAM + disk (app restart ke baad bhi).
/// Link ke "expires" se 5 minute pehle tak chalta hai, maximum 2 ghante.
class ResolveCache {
  static const _prefix = 'rc_';
  static const _maxAge = Duration(hours: 2);
  static const _margin = Duration(minutes: 5);
  static final Map<String, _Entry> _ram = {};
  static StreamSubscription? _netSub;

  /// main() me ek baar call karo. WiFi <-> mobile data badalne par IP badalta hai,
  /// ok.ru ke links IP se bandhe hote hain, isliye purane links hata deta hai.
  static void watchNetwork() {
    _netSub ??= Connectivity().onConnectivityChanged.listen((_) {
      debugPrint('ResolveCache: network changed, clearing');
      clearAll();
    });
  }

  static Future<OkSource?> get(String key) async {
    var e = _ram[key];
    if (e == null) {
      try {
        final p = await SharedPreferences.getInstance();
        final raw = p.getString('$_prefix$key');
        if (raw != null) e = _Entry.fromJson(jsonDecode(raw));
      } catch (_) {}
    }
    if (e == null) return null;
    if (DateTime.now().isAfter(e.validUntil)) {
      await remove(key);
      return null;
    }
    _ram[key] = e;
    return e.source;
  }

  static Future<void> put(String key, OkSource s) async {
    var until = DateTime.now().add(_maxAge);
    for (final q in s.qualities) {
      final t = _expiryOf(q.url);
      if (t != null && t.isBefore(until)) until = t;
    }
    until = until.subtract(_margin);
    if (!until.isAfter(DateTime.now())) return;
    final entry = _Entry(s, until);
    _ram[key] = entry;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('$_prefix$key', jsonEncode(entry.toJson()));
    } catch (err) {
      debugPrint('ResolveCache put error: $err');
    }
  }

  static Future<void> remove(String key) async {
    _ram.remove(key);
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('$_prefix$key');
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    _ram.clear();
    try {
      final p = await SharedPreferences.getInstance();
      for (final k in p.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
        await p.remove(k);
      }
    } catch (_) {}
  }

  static DateTime? _expiryOf(String url) {
    final v = int.tryParse(Uri.tryParse(url)?.queryParameters['expires'] ?? '');
    if (v == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(v > 1000000000000 ? v : v * 1000);
  }
}

class _Entry {
  final OkSource source;
  final DateTime validUntil;
  _Entry(this.source, this.validUntil);

  Map<String, dynamic> toJson() => {
    'id': source.id,
    'until': validUntil.millisecondsSinceEpoch,
    'q': [
      for (final q in source.qualities)
        {
          'name': q.name,
          'label': q.label,
          'rank': q.rank,
          'url': q.url,
          'hls': q.hls,
        }
    ],
    's': [
      for (final s in source.subtitles)
        {'label': s.label, 'lang': s.lang, 'url': s.url}
    ],
  };

  factory _Entry.fromJson(dynamic j) {
    final qs = <OkQuality>[
      for (final m in (j['q'] as List))
        OkQuality(
          name: '${m['name']}',
          label: '${m['label']}',
          rank: m['rank'] as int,
          url: '${m['url']}',
          hls: m['hls'] == true,
        )
    ];
    final subs = <OkSubtitle>[
      for (final m in ((j['s'] as List?) ?? const []))
        OkSubtitle(
          label: '${m['label']}',
          lang: '${m['lang']}',
          url: '${m['url']}',
        )
    ];
    return _Entry(OkSource('${j['id']}', qs, subtitles: subs),
        DateTime.fromMillisecondsSinceEpoch(j['until'] as int));
  }
}

/// Films list jaisa JSON disk par rakhta hai.
class JsonCache {
  static Future<void> save(String key, String body) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('jc_$key', body);
    } catch (_) {}
  }

  static Future<String?> load(String key) async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString('jc_$key');
    } catch (_) {
      return null;
    }
  }
}