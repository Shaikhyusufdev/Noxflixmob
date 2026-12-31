import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'app_cache.dart';

/// Ek quality: jaise 720p ka direct mp4 link, ya HLS (Auto)
class OkQuality {
  final String name; // ok.ru ka naam: mobile, lowest, low, sd, hd, full ... ya 'hls'
  final String label; // dikhne wala naam: 720p
  final int rank; // sorting / pasand ke liye (height)
  final String url;
  final bool hls;

  const OkQuality({
    required this.name,
    required this.label,
    required this.rank,
    required this.url,
    required this.hls,
  });
}

/// ok.ru ke metadata me mile subtitle (agar video me ho)
class OkSubtitle {
  final String label;
  final String lang;
  final String url;

  const OkSubtitle({required this.label, required this.lang, required this.url});
}

/// Server (cookie.php) se mila ok.ru account: private group ke liye login cookie + user-agent
class _OkAcc {
  final int idx;
  final String cookie;
  final String ua;
  const _OkAcc(this.idx, this.cookie, this.ua);
}

class OkSource {
  final String id;
  final List<OkQuality> qualities;
  final List<OkSubtitle> subtitles;
  final DateTime at;

  OkSource(this.id, this.qualities, {this.subtitles = const []})
      : at = DateTime.now();

  bool get hasPlayable => qualities.isNotEmpty;
}

/// ok.ru video id -> direct stream links.
/// Ye ok.ru ka official tareeka nahi hai, isliye fail hone par app WebView player par chali jati hai.
class OkResolver {
  static const String _desktopUA =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
  static const String _mobileUA =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  /// Video chalate waqt bheje jane wale headers
  static Map<String, String> get playHeaders => {
    'User-Agent': (_acc != null && _acc!.ua.isNotEmpty) ? _acc!.ua : _desktopUA,
    'Referer': 'https://ok.ru/',
    // Cookie stream ke saath tabhi jati hai jab _kStreamCookie = true (default false)
    if (_kStreamCookie && _acc != null) 'Cookie': _acc!.cookie,
  };

  /// Ek hi client: connection (keep-alive) dobara use hota hai, har baar naya TLS handshake nahi
  static final http.Client _client = http.Client();

  static final Map<String, OkSource> _cache = {};

  /// Same id ke liye ek hi request chale (prefetch + player dono wait kar sakte hain)
  static final Map<String, Future<OkSource?>> _inflight = {};

  static const Duration _ttl = Duration(minutes: 10);

  // ───────── private group (login cookie) ─────────
  /// Admin panel > OK Accounts me jo "App token" dikhta hai wahi yahan paste karo.
  /// Khali rakhoge to cookie wala raasta band rehta hai (app bilkul pehle jaisi chalti hai).
  static const String _appToken = 'cd2d1da553ec51e613aa3f10';

  /// Video file (stream) ke saath bhi cookie bhejni hai? Pehle false rakho.
  /// Private video resolve ho jaye par chalte waqt 403 aaye tabhi true karke dekho.
  static const bool _kStreamCookie = false;

  static _OkAcc? _acc;
  static DateTime _accAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _accTtl = Duration(minutes: 20);
  static Future<void>? _accLoading;

  static _OkAcc? _accFrom(Map<String, dynamic>? m) {
    if (m == null || m['ok'] != 1) return null;
    final c = '${m['cookie'] ?? ''}'.trim();
    if (c.isEmpty) return null;
    return _OkAcc(int.tryParse('${m['id']}') ?? 0, c, '${m['ua'] ?? ''}'.trim());
  }

  /// Server se account lo (20 min yaad rehta hai). Server band / off ho to anonymous chalta hai.
  static Future<void> _ensureAcc() async {
    if (_appToken.isEmpty) return;
    if (DateTime.now().difference(_accAt) < _accTtl) return;
    _accLoading ??= (() async {
      final m = await ApiService.getOkAccount(_appToken);
      if (m == null) {
        // server tak nahi pahunche: 1 min baad dobara try (purana account chalta rahe)
        _accAt = DateTime.now().subtract(_accTtl - const Duration(minutes: 1));
      } else {
        _acc = _accFrom(m);
        _accAt = DateTime.now();
        debugPrint('OKRES account: ${_acc == null ? 'none/off' : _acc!.idx}');
      }
    })()
        .whenComplete(() {
      _accLoading = null;
    });
    await _accLoading;
  }

  static const Map<String, List<Object>> _qmap = {
    'mobile': [144, '144p'],
    'lowest': [240, '240p'],
    'low': [360, '360p'],
    'sd': [480, '480p'],
    'hd': [720, '720p HD'],
    'full': [1080, '1080p FHD'],
    'quad': [1440, '1440p'],
    'ultra': [2160, '4K'],
  };

  /// Link pehle se nikal ke cache me rakh do (ad / details screen ke dauran call karo).
  static void prefetch(String id) {
    if (id.trim().isEmpty) return;
    resolve(id);
  }

  static Future<OkSource?> resolve(String id, {bool force = false}) {
    if (force) {
      _cache.remove(id);
    } else {
      final cached = _cache[id];
      if (cached != null && DateTime.now().difference(cached.at) < _ttl) {
        return Future.value(cached);
      }
      final running = _inflight[id];
      if (running != null) return running;
    }
    // FIX: pehle yahan `() => _inflight.remove(id)` tha. Wo apna hi Future wapas
    // deta tha, to Future khud apne complete hone ka wait karta rehta tha (timeout).
    // Ab block body hai, kuch return nahi hota.
    final f = _resolveCached(id, force).whenComplete(() {
      _inflight.remove(id);
    });
    _inflight[id] = f;
    return f;
  }
  /// Pehle disk cache, nahi mila to ok.ru se resolve. force = purana cache hatao.
  static Future<OkSource?> _resolveCached(String id, bool force) async {
    if (force) {
      await ResolveCache.remove(id);
    } else {
      final d = await ResolveCache.get(id);
      if (d != null) {
        _cache[id] = d;
        debugPrint('OKRES disk cache hit');
        return d;
      }
    }
    final r = await _resolveNow(id);
    if (r != null) ResolveCache.put(id, r);
    return r;
  }

  /// Home ke films ke links peeche se nikalo (ek saath 2 se zyada nahi, max 4).
  static Future<void> prefetchMany(Iterable<String> ids) async {
    final list = ids.where((e) => e.trim().isNotEmpty).take(4).toList();
    for (var i = 0; i < list.length; i += 2) {
      await Future.wait(list
          .skip(i)
          .take(2)
          .map((id) => resolve(id).catchError((_) => null)));
    }
  }

  /// Cookie wala account ho to pehle usse; resolve na ho to dusre account se.
  /// Dusre se ho jaye to pehle wale ko server me "EXPIRED" mark karwa deta hai.
  static Future<OkSource?> _resolveNow(String id) async {
    await _ensureAcc();
    final first = await _resolveWith(id);
    if (first != null || _acc == null) return first;

    final failed = _acc!;
    final other = _accFrom(await ApiService.getOkAccount(_appToken, skip: failed.idx));
    if (other == null) return null; // dusra account nahi hai
    _acc = other;
    _accAt = DateTime.now();
    final second = await _resolveWith(id);
    if (second != null) {
      ApiService.reportOkBad(_appToken, failed.idx);
    }
    return second;
  }

  static Future<OkSource?> _resolveWith(String id) async {
    final sw = Stopwatch()..start();

    // 1) ok.ru kabhi kabhi "Connection reset" deta hai: 3 baar apne aap retry (chhote gap ke saath)
    for (var attempt = 0; attempt < 3; attempt++) {
      final first = await _hedged(id);
      if (first != null) {
        _cache[id] = first;
        debugPrint(
            'OKRES resolved in ${sw.elapsedMilliseconds} ms (attempt ${attempt + 1})');
        return first;
      }
      if (attempt < 2) {
        await Future.delayed(Duration(milliseconds: 300 * (attempt + 1)));
      }
    }

    // 2) Last try: normal video page
    try {
      final src = await _try(id, 'video', _desktopUA);
      if (src != null && src.hasPlayable) {
        _cache[id] = src;
        debugPrint('OKRES resolved (video page) in ${sw.elapsedMilliseconds} ms');
        return src;
      }
    } catch (e) {
      debugPrint('OKRES video page error: $e');
    }
    debugPrint('OKRES failed after ${sw.elapsedMilliseconds} ms');
    return null;
  }

  /// Pehle sirf desktop request. 700 ms me na aaye (ya fail ho) to mobile bhi shuru.
  /// Isse ok.ru par aadhe requests jate hain (reset kam hote hain), aur speed lagbhag same rehti hai.
  static Future<OkSource?> _hedged(String id) async {
    final desktop = _try(id, 'videoembed', _desktopUA).catchError((Object e) {
      debugPrint('OKRES error: $e');
      return null;
    });
    final early = await desktop.timeout(
      const Duration(milliseconds: 700),
      onTimeout: () => null,
    );
    if (early != null && early.hasPlayable) return early;
    final mobile = _try(id, 'videoembed', _mobileUA).catchError((Object e) {
      debugPrint('OKRES error: $e');
      return null;
    });
    return _race([desktop, mobile]);
  }

  static Future<OkSource?> _race(List<Future<OkSource?>> fs) {
    final c = Completer<OkSource?>();
    var left = fs.length;
    for (final f in fs) {
      f.then((s) {
        if (s != null && s.hasPlayable && !c.isCompleted) c.complete(s);
      }).catchError((Object e) {
        debugPrint('OKRES error: $e');
      }).whenComplete(() {
        left--;
        if (left == 0 && !c.isCompleted) c.complete(null);
      });
    }
    return c.future;
  }

  static Future<OkSource?> _try(String id, String path, String ua) async {
    // Cookie wala account hai to wahi User-Agent + Cookie (private group ke liye)
    final acc = _acc;
    if (acc != null && acc.ua.isNotEmpty) ua = acc.ua;
    final r = await _client.get(
      Uri.parse('https://ok.ru/$path/$id'),
      headers: {
        'User-Agent': ua,
        'Accept-Language': 'en-US,en;q=0.9',
        if (acc != null) 'Cookie': acc.cookie,
      },
    ).timeout(const Duration(seconds: 8));
    debugPrint('OKRES $path status ${r.statusCode} len ${r.body.length}');
    if (r.statusCode != 200) return null;

    final html = r.body;
    if (acc != null && html.contains('st.cmd=anonymMain')) {
      debugPrint('OKRES cookie: login page mila (cookie expire?)');
    }
    Map? opts;
    final patterns = [
      RegExp(r'data-options="([^"]*)"'),
      RegExp(r"data-options='([^']*)'"),
    ];
    for (final re in patterns) {
      for (final m in re.allMatches(html)) {
        final t = _unescape(m.group(1)!);
        if (!t.contains('flashvars')) continue;
        try {
          final j = jsonDecode(t);
          if (j is Map) {
            opts = j;
            break;
          }
        } catch (_) {}
      }
      if (opts != null) break;
    }
    if (opts == null) {
      debugPrint('OKRES data-options not found');
      return null;
    }

    final fv = opts['flashvars'];
    if (fv is! Map) return null;

    Map? meta;
    final raw = fv['metadata'];
    if (raw is String) {
      meta = jsonDecode(raw) as Map;
    } else if (raw is Map) {
      meta = raw;
    } else if (fv['metadataUrl'] is String) {
      final u = Uri.decodeFull(fv['metadataUrl'] as String);
      final mr = await _client
          .get(Uri.parse(u), headers: {
        'User-Agent': ua,
        if (acc != null) 'Cookie': acc.cookie,
      })
          .timeout(const Duration(seconds: 8));
      if (mr.statusCode == 200) meta = jsonDecode(mr.body) as Map;
    }
    if (meta == null) return null;

    return _build(id, meta, fv);
  }

  // ───────── subtitles (ok.ru ke metadata me jo mile) ─────────
  static final RegExp _subKey = RegExp(r'subtitle|caption', caseSensitive: false);
  static final RegExp _subLogKey =
  RegExp(r'sub|caption|text|vtt|srt|cc', caseSensitive: false);

  static const Map<String, String> _langNames = {
    'en': 'English', 'hi': 'Hindi', 'ru': 'Russian', 'es': 'Spanish',
    'ar': 'Arabic', 'fr': 'French', 'de': 'German', 'pt': 'Portuguese',
    'tr': 'Turkish', 'id': 'Indonesian', 'ur': 'Urdu', 'bn': 'Bengali',
    'ta': 'Tamil', 'te': 'Telugu', 'it': 'Italian', 'ja': 'Japanese',
    'ko': 'Korean', 'zh': 'Chinese',
  };

  static String _langName(String code) {
    final c = code.trim().toLowerCase();
    if (c.isEmpty) return '';
    return _langNames[c] ?? c.toUpperCase();
  }

  static List<OkSubtitle> _findSubs(Map meta, Map fv) {
    final out = <OkSubtitle>[];
    final seen = <String>{};

    void add(String rawUrl, String label, String lang) {
      // ok.ru subtitle URL "//vd438.okcdn.ru/?..." (bina https:) deta hai
      var url = rawUrl.trim();
      if (url.startsWith('//')) url = 'https:$url';
      if (!url.startsWith('http') || url.contains('subscribe')) return;
      if (!seen.add(url)) return;
      final l = label.isNotEmpty
          ? label
          : (lang.isNotEmpty ? lang : 'Subtitle ${out.length + 1}');
      out.add(OkSubtitle(label: l, lang: lang, url: url));
    }

    void parse(dynamic v, String hint) {
      if (v is String) {
        add(v, hint, hint);
      } else if (v is List) {
        for (final x in v) {
          parse(x, hint);
        }
      } else if (v is Map) {
        String pick(List<String> ks) {
          for (final k in ks) {
            final x = v[k];
            if (x is String && x.isNotEmpty) return x;
          }
          return '';
        }

        final url = pick(['url', 'src', 'file', 'link', 'vttUrl', 'srtUrl', 'href']);
        final lang = pick(['lang', 'language', 'code', 'locale']);
        final label = pick(['label', 'name', 'title', 'text']);
        if (url.isNotEmpty) {
          final base = label.isNotEmpty ? label : _langName(lang);
          final auto = v['autogenerated'] == true;
          add(url, auto && base.isNotEmpty ? '$base (auto)' : base, lang);
        } else {
          v.forEach((k, x) => parse(x, '$k'));
        }
      }
    }

    // Poore metadata me (nested bhi, 4 level tak) subtitle jaisi key dhundo
    void scan(dynamic node, String path, int depth) {
      if (depth > 4) return;
      if (node is Map) {
        node.forEach((k, v) {
          final key = '$k';
          if (_subKey.hasMatch(key) ||
              key == 'subs' ||
              key == 'vtt' ||
              key == 'srt') {
            final s = '$v';
            debugPrint(
                'OKRES sub-field $path/$key: ${s.length > 300 ? s.substring(0, 300) : s}');
            parse(v, '');
          } else if (v is Map || v is List) {
            scan(v, '$path/$key', depth + 1);
          }
        });
      } else if (node is List) {
        for (var i = 0; i < node.length && i < 20; i++) {
          scan(node[i], '$path[$i]', depth + 1);
        }
      }
    }

    scan(meta, 'meta', 0);
    scan(fv, 'flashvars', 0);
    return out;
  }

  static OkSource _build(String id, Map meta, Map fv) {
    final qs = <OkQuality>[];

    final videos = meta['videos'];
    if (videos is List) {
      for (final v in videos) {
        if (v is! Map) continue;
        final name = '${v['name']}';
        final url = '${v['url'] ?? ''}';
        if (!url.startsWith('http')) continue;
        final info = _qmap[name];
        qs.add(OkQuality(
          name: name,
          label: info != null ? info[1] as String : name,
          rank: info != null ? info[0] as int : 360,
          url: url,
          hls: url.contains('.m3u8'),
        ));
      }
    }
    qs.sort((a, b) => a.rank.compareTo(b.rank));

    // HLS (Auto) list me sabse upar (default nahi, user chune to chalega)
    final hls = ('${meta['hlsManifestUrl'] ?? meta['hlsMasterPlaylistUrl'] ?? meta['ondemandHls'] ?? ''}');
    if (hls.startsWith('http')) {
      qs.insert(
        0,
        OkQuality(name: 'hls', label: 'Auto', rank: -1, url: hls, hls: true),
      );
    }

    debugPrint('OKRES qualities: ${qs.map((q) => q.name).join(', ')}');
    debugPrint('OKRES meta keys: ${meta.keys.join(', ')}');
    debugPrint('OKRES flashvars keys: ${fv.keys.join(', ')}');
    final mv = meta['movie'];
    if (mv is Map) debugPrint('OKRES movie keys: ${mv.keys.join(', ')}');
    final subs = _findSubs(meta, fv);
    debugPrint('OKRES subtitles found: ${subs.length}');
    for (final s in subs) {
      debugPrint('OKRES subtitle ${s.label} (${s.lang}) ${s.url}');
    }
    return OkSource(id, qs, subtitles: subs);
  }

  static String _unescape(String s) {
    var t = s
        .replaceAll('&quot;', '"')
        .replaceAll('&#34;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
    t = t.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
            (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
    t = t.replaceAllMapped(RegExp(r'&#(\d+);'),
            (m) => String.fromCharCode(int.parse(m.group(1)!)));
    return t.replaceAll('&amp;', '&');
  }
}