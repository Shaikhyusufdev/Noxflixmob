import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/short_film.dart';
import 'ok_resolver.dart';

enum DlState { queued, downloading, paused, done, failed }

/// Quality chunne ke liye (size ke saath)
class DlOption {
  final OkQuality q;
  final int? bytes;
  const DlOption(this.q, this.bytes);
  String get label => q.label;
}

/// Admin-configured download server se mili quality/stream option
class ResolvedDlOption {
  final String label;
  final String url;
  final bool isHls;
  final int? bytes;
  final Map<String, String> headers;
  const ResolvedDlOption({
    required this.label,
    required this.url,
    this.isHls = false,
    this.bytes,
    this.headers = const {},
  });
}

String fmtBytes(num b) {
  if (b <= 0) return '0 MB';
  const k = 1024;
  if (b < k * k) return '${(b / k).round()} KB';
  if (b < k * k * k) {
    return '${(b / (k * k)).toStringAsFixed(b < 10 * k * k ? 1 : 0)} MB';
  }
  return '${(b / (k * k * k)).toStringAsFixed(2)} GB';
}

class DownloadItem {
  final String id; // film id
  final String title;
  final String subtitle;
  final String thumb;
  final String okId;
  String quality; // ok.ru ka naam: hd, full ...
  String qualityLabel; // 720p HD
  String filePath; // download poora hone par asli path
  Map<String, dynamic> taskJson;
  DlState state;
  double progress;
  int totalBytes;
  final int createdAt;
  final String directUrl;
  final bool isHls;

  DownloadItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.thumb,
    required this.okId,
    required this.quality,
    required this.qualityLabel,
    required this.taskJson,
    this.filePath = '',
    this.state = DlState.queued,
    this.progress = 0,
    this.totalBytes = 0,
    int? createdAt,
    this.directUrl = '',
    this.isHls = false,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  DownloadTask get task =>
      DownloadTask.fromJson(Map<String, dynamic>.from(taskJson));

  String get taskId => '${taskJson['taskId'] ?? ''}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'thumb': thumb,
    'okId': okId,
    'quality': quality,
    'qualityLabel': qualityLabel,
    'filePath': filePath,
    'task': taskJson,
    'state': state.name,
    'progress': progress,
    'totalBytes': totalBytes,
    'createdAt': createdAt,
    'directUrl': directUrl,
    'isHls': isHls,
  };

  factory DownloadItem.fromJson(Map<String, dynamic> j) => DownloadItem(
    id: '${j['id']}',
    title: '${j['title']}',
    subtitle: '${j['subtitle'] ?? ''}',
    thumb: '${j['thumb'] ?? ''}',
    okId: '${j['okId'] ?? ''}',
    quality: '${j['quality'] ?? ''}',
    qualityLabel: '${j['qualityLabel'] ?? ''}',
    filePath: '${j['filePath'] ?? ''}',
    taskJson: Map<String, dynamic>.from((j['task'] as Map?) ?? const {}),
    state: DlState.values.firstWhere((s) => s.name == j['state'],
        orElse: () => DlState.failed),
    progress: ((j['progress'] ?? 0) as num).toDouble(),
    totalBytes: ((j['totalBytes'] ?? 0) as num).toInt(),
    createdAt: ((j['createdAt'] ?? 0) as num).toInt(),
    directUrl: '${j['directUrl'] ?? ''}',
    isHls: j['isHls'] == true,
  );
}

/// Downloads: background me chalte hain (app band ho tab bhi), file sirf app ki private storage me
/// (gallery me nahi dikhti).
class DownloadService {
  DownloadService._();
  static final DownloadService I = DownloadService._();

  static const _prefKey = 'nox_downloads_v1';
  static const _dir = 'nox_downloads';

  final ValueNotifier<List<DownloadItem>> items =
  ValueNotifier<List<DownloadItem>>([]);

  bool _inited = false;
  StreamSubscription? _sub;
  Timer? _notifyTimer;
  bool _dirty = false;

  Future<void> init() async {
    if (_inited) return;
    _inited = true;

    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_prefKey);
    var list = <DownloadItem>[];
    if (raw != null) {
      try {
        list = (jsonDecode(raw) as List)
            .whereType<Map>()
            .map((m) => DownloadItem.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      } catch (e) {
        debugPrint('DL load error: $e');
      }
    }
    // Poori hui downloads ki file gayab ho to entry hata do
    list.removeWhere((it) =>
    it.state == DlState.done &&
        (it.filePath.isEmpty || !File(it.filePath).existsSync()));
    items.value = list;

    try {
      FileDownloader().configureNotification(
        running: const TaskNotification('Downloading', '{displayName}'),
        complete: const TaskNotification('Download complete', '{displayName}'),
        error: const TaskNotification('Download failed', '{displayName}'),
        paused: const TaskNotification('Download paused', '{displayName}'),
        progressBar: true,
      );
    } catch (e) {
      debugPrint('DL notification config skipped: $e');
    }

    _sub = FileDownloader().updates.listen(_onUpdate);
    try {
      await FileDownloader().resumeFromBackground();
    } catch (e) {
      debugPrint('DL resumeFromBackground skipped: $e');
    }
    await _save();
  }

  // ───────── queries ─────────
  DownloadItem? byId(String id) {
    for (final e in items.value) {
      if (e.id == id) return e;
    }
    return null;
  }

  bool isDone(String id) => byId(id)?.state == DlState.done;

  int get usedBytes => items.value
      .where((e) => e.state == DlState.done)
      .fold(0, (a, e) => a + e.totalBytes);

  // ───────── quality options (sirf mp4; HLS nahi) ─────────
  Future<List<DlOption>> options(String okId) async {
    final src = await OkResolver.resolve(okId);
    if (src == null) return [];
    final mp4 = src.qualities.where((q) => !q.hls).toList()
      ..sort((a, b) => a.rank.compareTo(b.rank));
    final sizes = await Future.wait(mp4.map((q) => _probeSize(q.url)));
    return [for (var i = 0; i < mp4.length; i++) DlOption(mp4[i], sizes[i])];
  }

  /// File ka size bina download kiye (sirf headers padh ke connection band)
  Future<int?> _probeSize(String url, {Map<String, String>? headers}) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url))
        ..headers.addAll({...(headers ?? OkResolver.playHeaders), 'Range': 'bytes=0-0'});
      final resp = await client.send(req).timeout(const Duration(seconds: 6));
      final cr = resp.headers['content-range'];
      if (cr != null && cr.contains('/')) {
        final t = int.tryParse(cr.split('/').last.trim());
        if (t != null && t > 1) return t;
      }
      final cl = resp.contentLength;
      if (resp.statusCode == 200 && cl != null && cl > 1) return cl;
    } catch (_) {
    } finally {
      client.close();
    }
    return null;
  }

  Future<int?> probeUrlSize(String url, {Map<String, String>? headers}) =>
      _probeSize(url, headers: headers ?? const {});

  /// Admin JSON API server se stream/quality options parse karta hai
  Future<List<ResolvedDlOption>> resolveApiOptions(
    String apiUrl, {
    Map<String, String> headers = const {},
  }) async {
    final r = await http
        .get(Uri.parse(apiUrl), headers: headers)
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return const [];
    final body = r.body.trimLeft();
    if (!body.startsWith('{') && !body.startsWith('[')) return const [];
    final decoded = jsonDecode(body);
    final rawList = <Map<String, dynamic>>[];

    void collect(dynamic node) {
      if (node is List) {
        for (final e in node) {
          if (e is Map) rawList.add(Map<String, dynamic>.from(e));
        }
      } else if (node is Map) {
        for (final k in const ['sources', 'qualities', 'streams', 'files', 'downloads', 'links']) {
          if (node[k] is List) {
            collect(node[k]);
            return;
          }
        }
        if (node['url'] != null || node['file'] != null || node['hls'] != null) {
          rawList.add(Map<String, dynamic>.from(node));
        }
      }
    }

    collect(decoded);
    final out = <ResolvedDlOption>[];
    for (final m in rawList) {
      final u = '${m['url'] ?? m['file'] ?? m['src'] ?? m['hls'] ?? ''}'.trim();
      if (!u.startsWith('http')) continue;
      final typeStr = '${m['type'] ?? m['format'] ?? ''}'.toLowerCase();
      final isHls = m['isHls'] == true || typeStr.contains('hls') || u.toLowerCase().contains('.m3u8');
      final label = '${m['label'] ?? m['quality'] ?? m['res'] ?? (isHls ? 'HLS Stream' : 'MP4')}'.trim();
      final sz = int.tryParse('${m['size'] ?? m['bytes'] ?? ''}');
      out.add(ResolvedDlOption(
        label: label.isEmpty ? (isHls ? 'HLS' : 'MP4') : label,
        url: u,
        isHls: isHls,
        bytes: sz ?? (isHls ? null : await _probeSize(u, headers: headers)),
        headers: headers,
      ));
    }
    return out;
  }

  /// HLS master playlist (.m3u8) se available variants nikalta hai
  Future<List<ResolvedDlOption>> parseHlsVariants(
    String m3u8Url, {
    Map<String, String> headers = const {},
  }) async {
    final r = await http
        .get(Uri.parse(m3u8Url), headers: headers)
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return const [];
    final base = Uri.parse(m3u8Url);
    final lines = const LineSplitter().convert(r.body);
    final out = <ResolvedDlOption>[];

    for (var i = 0; i < lines.length; i++) {
      final ln = lines[i].trim();
      if (!ln.startsWith('#EXT-X-STREAM-INF:')) continue;
      String? nextUrl;
      for (var j = i + 1; j < lines.length; j++) {
        final cand = lines[j].trim();
        if (cand.isEmpty || cand.startsWith('#')) continue;
        nextUrl = base.resolve(cand).toString();
        break;
      }
      if (nextUrl == null) continue;
      final resMatch = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(ln);
      final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(ln);
      final label = resMatch != null
          ? '${resMatch.group(1)}p (HLS)'
          : bwMatch != null
              ? '${(int.parse(bwMatch.group(1)!) / 1000).round()} kbps (HLS)'
              : 'HLS Stream';
      out.add(ResolvedDlOption(label: label, url: nextUrl, isHls: true, headers: headers));
    }

    if (out.isEmpty && lines.any((l) => l.contains('#EXTINF:'))) {
      out.add(ResolvedDlOption(label: 'HLS Stream (Auto)', url: m3u8Url, isHls: true, headers: headers));
    }
    return out;
  }

  // ───────── start / pause / resume / delete / retry ─────────
  String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  DownloadTask _makeTask(String filmId, String title, DlOption opt) {
    return DownloadTask(
      url: opt.q.url,
      filename: '${_safe(filmId)}_${_safe(opt.q.name)}.mp4',
      directory: _dir,
      baseDirectory: BaseDirectory.applicationSupport, // app ki private storage
      headers: OkResolver.playHeaders,
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 2,
      metaData: filmId,
      displayName: title,
    );
  }

  Future<void> _askNotificationPermission() async {
    try {
      final st =
      await FileDownloader().permissions.status(PermissionType.notifications);
      if (st != PermissionStatus.granted) {
        await FileDownloader().permissions.request(PermissionType.notifications);
      }
    } catch (e) {
      debugPrint('DL notification permission skipped: $e');
    }
  }

  Future<void> start(ShortFilm film, DlOption opt) async {
    await init();
    await _askNotificationPermission();

    final id = '${film.id}';
    if (byId(id) != null) await remove(id); // purani / fail entry saaf

    final task = _makeTask(id, film.title, opt);
    final sub = film.isSeries
        ? '${film.seriesName ?? ''} • S${(film.season ?? '1').toString().replaceAll(RegExp(r'[^0-9]'), '')} E${film.episode ?? ''}'
        : film.creator;
    final item = DownloadItem(
      id: id,
      title: film.title,
      subtitle: sub,
      thumb: film.thumbnailUrl,
      okId: film.okRuVideoId,
      quality: opt.q.name,
      qualityLabel: opt.q.label,
      taskJson: task.toJson(),
      totalBytes: opt.bytes ?? 0,
    );
    items.value = [item, ...items.value];
    await _save();

    final ok = await FileDownloader().enqueue(task);
    if (!ok) {
      item.state = DlState.failed;
      _changed(save: true);
    }
  }

  /// Admin-configured direct MP4 URL download (non-ok.ru)
  Future<void> startDirectUrl({
    required String id,
    required String title,
    required String subtitle,
    required String thumb,
    required String url,
    required String qualityLabel,
    int? bytes,
    Map<String, String> headers = const {},
  }) async {
    await init();
    await _askNotificationPermission();
    if (byId(id) != null) await remove(id);

    final task = DownloadTask(
      url: url,
      filename: '${_safe(id)}_direct.mp4',
      directory: _dir,
      baseDirectory: BaseDirectory.applicationSupport,
      headers: headers,
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 2,
      metaData: id,
      displayName: title,
    );
    final item = DownloadItem(
      id: id,
      title: title,
      subtitle: subtitle,
      thumb: thumb,
      okId: '',
      quality: 'direct',
      qualityLabel: qualityLabel,
      taskJson: task.toJson(),
      totalBytes: bytes ?? 0,
      directUrl: url,
    );
    items.value = [item, ...items.value];
    await _save();

    final ok = await FileDownloader().enqueue(task);
    if (!ok) {
      item.state = DlState.failed;
      _changed(save: true);
    }
  }

  /// Admin-configured HLS (.m3u8) segmented offline download (alag folder + local index.m3u8)
  Future<void> startHlsDownload({
    required String id,
    required String title,
    required String subtitle,
    required String thumb,
    required String m3u8Url,
    required String qualityLabel,
    Map<String, String> headers = const {},
  }) async {
    await init();
    if (byId(id) != null) await remove(id);

    final hlsDirName = '$_dir/${_safe(id)}_hls';
    final probeTask = DownloadTask(
      url: m3u8Url,
      filename: 'index.m3u8',
      directory: hlsDirName,
      baseDirectory: BaseDirectory.applicationSupport,
    );
    final localPlaylistPath = await probeTask.filePath();
    final dir = File(localPlaylistPath).parent;
    if (!await dir.exists()) await dir.create(recursive: true);

    final item = DownloadItem(
      id: id,
      title: title,
      subtitle: subtitle,
      thumb: thumb,
      okId: '',
      quality: 'hls',
      qualityLabel: qualityLabel,
      taskJson: const {},
      filePath: localPlaylistPath,
      state: DlState.downloading,
      directUrl: m3u8Url,
      isHls: true,
    );
    items.value = [item, ...items.value];
    await _save();

    unawaited(_downloadHlsSegments(item, dir, m3u8Url, headers));
  }

  Future<void> _downloadHlsSegments(
    DownloadItem item,
    Directory dir,
    String m3u8Url,
    Map<String, String> headers,
  ) async {
    try {
      final resp = await http
          .get(Uri.parse(m3u8Url), headers: headers)
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
      final base = Uri.parse(m3u8Url);
      final lines = const LineSplitter().convert(resp.body);

      final segIndices = <int>[];
      for (var i = 0; i < lines.length; i++) {
        final ln = lines[i].trim();
        if (ln.isNotEmpty && !ln.startsWith('#')) segIndices.add(i);
      }
      if (segIndices.isEmpty) throw Exception('No segments found in playlist');

      final outLines = List<String>.from(lines);
      var downloadedBytes = 0;
      for (var k = 0; k < segIndices.length; k++) {
        if (byId(item.id) == null) return; // user removed/cancelled
        final idx = segIndices[k];
        final segUri = base.resolve(lines[idx].trim());
        final segName = 'seg_${k.toString().padLeft(5, '0')}.ts';
        final segResp = await http
            .get(segUri, headers: headers)
            .timeout(const Duration(seconds: 25));
        if (segResp.statusCode != 200) {
          throw Exception('Segment $k failed (${segResp.statusCode})');
        }
        await File('${dir.path}/$segName').writeAsBytes(segResp.bodyBytes);
        downloadedBytes += segResp.bodyBytes.length;
        outLines[idx] = segName;

        item.progress = (k + 1) / segIndices.length;
        item.totalBytes = downloadedBytes;
        _changed();
      }

      await File(item.filePath).writeAsString(outLines.join('\n'));
      item.progress = 1;
      item.state = DlState.done;
      _changed(save: true);
    } catch (e) {
      debugPrint('HLS DL error: $e');
      if (byId(item.id) != null) {
        item.state = DlState.failed;
        _changed(save: true);
      }
    }
  }

  Future<void> pause(String id) async {
    final it = byId(id);
    if (it == null) return;
    try {
      await FileDownloader().pause(it.task);
    } catch (e) {
      debugPrint('DL pause error: $e');
    }
  }

  Future<void> resume(String id) async {
    final it = byId(id);
    if (it == null) return;
    try {
      await FileDownloader().resume(it.task);
    } catch (e) {
      debugPrint('DL resume error: $e');
    }
  }

  /// Cancel + file delete + list se hatao
  Future<void> remove(String id) async {
    final it = byId(id);
    if (it == null) return;
    items.value = items.value.where((e) => e.id != id).toList();
    if (it.taskId.isNotEmpty) {
      try {
        await FileDownloader().cancelTaskWithId(it.taskId);
      } catch (_) {}
    }
    try {
      if (it.isHls && it.filePath.isNotEmpty) {
        final dir = File(it.filePath).parent;
        if (await dir.exists()) await dir.delete(recursive: true);
      } else {
        final path = it.filePath.isNotEmpty
            ? it.filePath
            : (it.taskId.isNotEmpty ? await it.task.filePath() : '');
        if (path.isNotEmpty) {
          final f = File(path);
          if (await f.exists()) await f.delete();
        }
      }
    } catch (_) {}
    await _save();
  }

  /// Fail hui download dobara: naya link nikalo, shuru se download
  /// Return: null = ok, warna chhota error message
  Future<String?> retry(String id) async {
    final it = byId(id);
    if (it == null) return 'Not found';
    if (it.directUrl.isNotEmpty) {
      if (it.isHls) {
        await startHlsDownload(
          id: it.id,
          title: it.title,
          subtitle: it.subtitle,
          thumb: it.thumb,
          m3u8Url: it.directUrl,
          qualityLabel: it.qualityLabel,
        );
      } else {
        await startDirectUrl(
          id: it.id,
          title: it.title,
          subtitle: it.subtitle,
          thumb: it.thumb,
          url: it.directUrl,
          qualityLabel: it.qualityLabel,
          bytes: it.totalBytes > 0 ? it.totalBytes : null,
        );
      }
      return null;
    }
    final src = await OkResolver.resolve(it.okId, force: true);
    if (src == null) return "Couldn't reach the server. Try again.";
    OkQuality? q;
    for (final x in src.qualities) {
      if (!x.hls && x.name == it.quality) q = x;
    }
    if (q == null) {
      for (final x in src.qualities) {
        if (!x.hls) {
          q = x;
          break;
        }
      }
    }
    if (q == null) return "This video can't be downloaded right now.";

    try {
      await FileDownloader().cancelTaskWithId(it.taskId);
    } catch (_) {}
    try {
      final path = it.filePath.isNotEmpty ? it.filePath : await it.task.filePath();
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}

    final task = _makeTask(it.id, it.title, DlOption(q, it.totalBytes));
    it.taskJson = task.toJson();
    it.quality = q.name;
    it.qualityLabel = q.label;
    it.filePath = '';
    it.progress = 0;
    it.state = DlState.queued;
    _changed(save: true);
    final ok = await FileDownloader().enqueue(task);
    if (!ok) {
      it.state = DlState.failed;
      _changed(save: true);
    }
    return null;
  }

  // ───────── updates from background_downloader ─────────
  Future<void> _onUpdate(TaskUpdate update) async {
    final id = update.task.metaData;
    final it = byId(id);
    if (it == null) return;

    if (update is TaskStatusUpdate) {
      switch (update.status) {
        case TaskStatus.complete:
          it.state = DlState.done;
          it.progress = 1;
          try {
            it.filePath = await update.task.filePath();
            final f = File(it.filePath);
            if (await f.exists()) it.totalBytes = await f.length();
          } catch (e) {
            debugPrint('DL complete path error: $e');
          }
          break;
        case TaskStatus.paused:
          it.state = DlState.paused;
          break;
        case TaskStatus.failed:
        case TaskStatus.notFound:
        case TaskStatus.canceled:
          it.state = DlState.failed;
          break;
        case TaskStatus.running:
          it.state = DlState.downloading;
          break;
        default:
          it.state = DlState.queued;
      }
      _changed(save: true);
    } else if (update is TaskProgressUpdate) {
      if (update.progress >= 0 && update.progress <= 1) {
        it.progress = update.progress;
        if (it.state != DlState.paused && it.state != DlState.done) {
          it.state = DlState.downloading;
        }
      }
      if (update.hasExpectedFileSize && update.expectedFileSize > 0) {
        it.totalBytes = update.expectedFileSize;
      }
      _changed();
    }
  }

  /// UI ko 300 ms me ek baar hi update karo (progress bahut tezi se aata hai)
  void _changed({bool save = false}) {
    _dirty = true;
    _notifyTimer ??= Timer(const Duration(milliseconds: 300), () {
      _notifyTimer = null;
      if (_dirty) {
        _dirty = false;
        items.value = List<DownloadItem>.of(items.value);
      }
    });
    if (save) _save();
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _prefKey, jsonEncode(items.value.map((e) => e.toJson()).toList()));
    } catch (e) {
      debugPrint('DL save error: $e');
    }
  }
}