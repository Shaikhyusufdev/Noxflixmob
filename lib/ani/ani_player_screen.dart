import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../models/short_film.dart';
import '../services/download_service.dart';
import '../theme/app_theme.dart';
import '../widgets/film_row.dart';
import 'ani_api.dart';
import 'ani_widgets.dart';
import 'ani_progress.dart';
import '../services/ok_resolver.dart';
import '../widgets/nox_player_view.dart';
import '../services/watch_history.dart';

const _base = 'https://noxflix.local/';

/// false karoge to ANI player pehle jaisa sirf embed chalega
const bool kAniUseOkNative = false;
enum _AniMode { resolving, native, web }

/// Tap -> pehle server popup -> phir player (seedha play)
Future<void> openAni(BuildContext context, AniMedia m, List<AniServer> servers, List<AniMedia> all,
    {bool replace = false, int? season, int? episode}) async {
  if (servers.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No servers are enabled right now.')));
    return;
  }
  // Title ke "Selected servers" ke hisaab se popup list (khali ho to sab)
  var list = servers;
  final keys = m.servers;
  if (keys != null && keys.isNotEmpty) {
    final f = servers.where((s) => keys.contains(s.key)).toList();
    if (f.isNotEmpty) list = f;
  }
  final hasOk = kAniUseOkNative && (((m.okId ?? '').isNotEmpty) || (m.okEps ?? 0) > 0);
  // Agar sirf 1 server selected/enabled hai to bina popup ke seedha play
  final s = (hasOk || list.length == 1) ? list.first : await aniPickServer(context, list);
  if (s == null || !context.mounted) return;
  WatchHistory.add('ani_${m.id}');
  final route = MaterialPageRoute(
    builder: (_) => AniPlayerScreen(media: m, server: s, servers: servers, all: all, initSeason: season, initEpisode: episode),
  );
  if (replace) {
    await Navigator.pushReplacement(context, route);
  } else {
    await Navigator.push(context, route);
  }
}

class AniPlayerScreen extends StatefulWidget {
  final AniMedia media;
  final AniServer server;
  final List<AniServer> servers;
  final List<AniMedia> all;
  final int? initSeason, initEpisode;
  const AniPlayerScreen({super.key, required this.media, required this.server, required this.servers, required this.all, this.initSeason, this.initEpisode});
  @override
  State<AniPlayerScreen> createState() => _AniPlayerScreenState();
}

class _AniPlayerScreenState extends State<AniPlayerScreen> {
  late AniServer _server = widget.server;
  int _season = 1, _episode = 1;
  bool _more = false;
  static const int _rangeSize = 200;
  int _range = 0;

  int _rangeOf(int s, int e) {
    final i = _epNums(s).indexOf(e);
    return i < 0 ? 0 : i ~/ _rangeSize;
  }
  final Set<int> _tried = {}; // auto-try me ho chuke servers
  Timer? _timer;
  bool _loaded = false;
  List<AniEp> _eps = []; // website ke episodes (naam, selected servers)
  late final WebViewController _ctrl;
  final GlobalKey _wvKey = GlobalKey(); // rotate par WebView dobara load na ho

  _AniMode _mode = _AniMode.web;
  OkSource? _src;
  int _natToken = 0;
  bool _forceWeb = false;
  bool _lastLand = false;
  final GlobalKey _natKey = GlobalKey();
  bool _inFs = false;
  void Function()? _exitFs;
  AniDetails? _details;

  String get _dlId => widget.media.isTv
      ? 'ani_${widget.media.id}_s${_season}e$_episode'
      : 'ani_${widget.media.id}';

  /// Is movie / episode ka ok.ru ID (null = nahi hai)
  String? get _okId {
    final m = widget.media;
    final id = m.isTv ? _epOf(_season, _episode)?.okId : m.okId;
    return (id == null || id.isEmpty) ? null : id;
  }

  @override
  void initState() {
    super.initState();
    _details = widget.media.embeddedDetails;
    final tid = widget.media.tmdbId ?? '';
    if (tid.isNotEmpty && (_details == null || _details!.cast.isEmpty)) {
      AniApi.details(tid, widget.media.type).then((d) {
        if (mounted && d != null && (d.cast.isNotEmpty || _details == null)) {
          setState(() => _details = d);
        }
      });
    }
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        // Pop-up / redirect block: main page kahin aur nahi ja sakta
        onNavigationRequest: (req) {
          final u = req.url;
          final ok = u.startsWith('about:') || u.startsWith('data:') || u.startsWith(_base);
          return (req.isMainFrame && !ok) ? NavigationDecision.prevent : NavigationDecision.navigate;
        },
        onPageFinished: (_) {
          _loaded = true;
          _timer?.cancel();
        },
        onWebResourceError: (e) {
          // Sirf main page ya hamare server ke iframe ka error (ads/trackers ke nahi)
          var bad = e.isForMainFrame == true;
          if (!bad) {
            try {
              final eu = Uri.tryParse('${(e as dynamic).url}');
              final cu = Uri.tryParse(_server.urlFor(widget.media, _season, _episode));
              bad = eu != null && cu != null && eu.host.isNotEmpty && eu.host == cu.host && eu.path == cu.path;
            } catch (_) {}
          }
          if (bad) _autoNext();
        },
      ));
    final p = _ctrl.platform;
    if (p is AndroidWebViewController) {
      p.setMediaPlaybackRequiresUserGesture(false);
      p.setCustomWidgetCallbacks(
        onShowCustomWidget: (Widget w, void Function() onHidden) {
          if (!mounted || _inFs) return;
          _inFs = true;
          _exitFs = onHidden;
          SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
          Navigator.of(context).push(PageRouteBuilder(
            opaque: true,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => PopScope(
              onPopInvokedWithResult: (didPop, _) {
                // Back dabane par: WebView ko bhi fullscreen se bahar nikalo
                if (didPop && _inFs) {
                  _inFs = false;
                  _exitFs?.call();
                  _restoreOrientation();
                }
              },
              child: Scaffold(backgroundColor: Colors.black, body: SizedBox.expand(child: w)),
            ),
          ));
        },
        onHideCustomWidget: () {
          final was = _inFs;
          _inFs = false;
          _restoreOrientation();
          if (was && mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
        },
      );
    }
    _season = widget.initSeason ?? 1;
    _episode = widget.initEpisode ?? 1;
    _range = _rangeOf(_season, _episode);
    _reload();
    _saveProgress();
    if (widget.media.isTv) _loadEps();
  }

  /// Pehle portrait pe wapas, thodi der baad rotation free
  void _restoreOrientation() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    Future.delayed(const Duration(milliseconds: 400), () {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    });
  }

  // ───────── Website ke episodes / seasons ─────────
  Future<void> _loadEps() async {
    try {
      final l = await AniApi.episodes(widget.media.id);
      if (!mounted || l.isEmpty) return;
      setState(() {
        _eps = l;
        final sn = _seasonNums();
        if (!sn.contains(_season)) _season = sn.first;
        final e = _epNums(_season);
        if (!e.contains(_episode)) _episode = e.isEmpty ? 1 : e.first;
        _fixServer();
      });
      _saveProgress();
      _reload();
    } catch (_) {/* fail ho to purana tareeka chalega */}
  }

  List<int> _seasonNums() {
    if (_eps.isNotEmpty) {
      final s = _eps.map((e) => e.season).toSet().toList()..sort();
      return s;
    }
    final m = widget.media;
    final n = m.seasonEps?.length ?? m.seasons ?? 1;
    return List.generate(n < 1 ? 1 : n, (i) => i + 1);
  }

  List<int> _epNums(int season) {
    if (_eps.isNotEmpty) {
      final l = _eps.where((e) => e.season == season).map((e) => e.ep).toList()..sort();
      return l;
    }
    final m = widget.media;
    final se = m.seasonEps;
    final c = (se != null && season >= 1 && season <= se.length) ? se[season - 1] : (m.episodes ?? 24);
    return List.generate(c < 0 ? 0 : c, (i) => i + 1);
  }

  AniEp? _epOf(int season, int ep) {
    for (final e in _eps) {
      if (e.season == season && e.ep == ep) return e;
    }
    return null;
  }

  // ───────── Server list (selected servers) ─────────
  List<AniServer> _avail() {
    final m = widget.media;
    List<String>? keys = m.servers;
    if (m.isTv) {
      final e = _epOf(_season, _episode);
      if (e != null && e.servers != null && e.servers!.isNotEmpty) keys = e.servers;
    }
    if (keys == null || keys.isEmpty) return widget.servers;
    final k = keys;
    final l = widget.servers.where((s) => k.contains(s.key)).toList();
    return l.isEmpty ? widget.servers : l;
  }

  void _fixServer() {
    final a = _avail();
    if (a.isNotEmpty && !a.any((s) => s.id == _server.id)) _server = a.first;
  }

  String _html() {
    final url = const HtmlEscape(HtmlEscapeMode.attribute).convert(_server.urlFor(widget.media, _season, _episode));
    final sb = _server.sandbox
        ? 'sandbox="allow-scripts allow-same-origin allow-forms allow-presentation allow-orientation-lock allow-pointer-lock"'
        : '';
    return '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style></head><body>'
        '<iframe src="$url" $sb allow="autoplay; fullscreen; picture-in-picture; encrypted-media" allowfullscreen></iframe></body></html>';
  }

  void _saveProgress() => AniProgress.save(widget.media.id, _season, _episode);

  /// User ka reload / server / episode badalna: auto-try ki list reset
  void _reload() {
    _tried
      ..clear()
      ..add(_server.id);
    final ok = _okId;
    if (kAniUseOkNative && !_forceWeb && ok != null) {
      _startNative(ok);
      return;
    }
    _natToken++;
    if (_mode != _AniMode.web) setState(() { _mode = _AniMode.web; _src = null; });
    _load();
  }

  Future<void> _startNative(String okId) async {
    final tok = ++_natToken;
    _timer?.cancel();
    // embed ki awaaz band (piche chalta na rahe)
    _ctrl.loadHtmlString('<html><body style="background:#000"></body></html>', baseUrl: _base);
    setState(() { _mode = _AniMode.resolving; _src = null; });
    OkSource? src;
    try {
      src = await OkResolver.resolve(okId).timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('ANI resolve error: $e');
    }
    if (!mounted || tok != _natToken) return;
    if (src == null || !src.hasPlayable) {
      _fallbackWeb('resolver failed');
      return;
    }
    setState(() { _src = src; _mode = _AniMode.native; });
  }

  void _fallbackWeb(String why) {
    if (!mounted) return;
    debugPrint('ANI native -> embed fallback: $why');
    _natToken++;
    setState(() { _mode = _AniMode.web; _src = null; });
    _snack('Direct stream failed, switching to embed server');
    _tried
      ..clear()
      ..add(_server.id);
    _load();
  }

  void _toggleNativeFs(bool currentlyFs) {
    if (currentlyFs) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      Future.delayed(const Duration(milliseconds: 1200), () {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      });
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
  }

  Widget _playerArea(bool fs) {
    if (_mode == _AniMode.native && _src != null) {
      final m = widget.media;
      return KeyedSubtree(
        key: _natKey,
        child: NoxPlayerView(
          key: ValueKey('ani_nox_${m.id}_${_season}_$_episode'),
          source: _src!,
          title: m.isTv ? '${m.title} S$_season E$_episode' : m.title,
          isFullscreen: fs,
          onBack: () {
            if (fs) {
              _toggleNativeFs(true);
            } else {
              Navigator.pop(context);
            }
          },
          onToggleFullscreen: () => _toggleNativeFs(fs),
          onPosition: (_) {},
          onReady: () {},
          onFailed: (_) => _fallbackWeb('native player failed'),
        ),
      );
    }
    if (_mode == _AniMode.resolving) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon, strokeWidth: 2.5)),
      );
    }
    return WebViewWidget(key: _wvKey, controller: _ctrl);
  }

  void _load() {
    _loaded = false;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 25), () {
      if (!_loaded) _autoNext();
    });
    _ctrl.loadHtmlString(_html(), baseUrl: _base);
  }

  /// Server fail hua: agla available server try karo
  void _autoNext() {
    if (!mounted) return;
    if (_mode != _AniMode.web) return;
    _timer?.cancel();
    _tried.add(_server.id);
    final next = _avail().where((s) => !_tried.contains(s.id)).toList();
    if (next.isEmpty) {
      _snack('No more servers to try. Pick another server manually.');
      return;
    }
    final from = _server.name;
    setState(() => _server = next.first);
    _snack('$from is not working, trying ${_server.name}');
    _load();
  }

  Future<void> _changeServer() async {
    final s = await aniPickServer(context, _avail(), current: _server);
    if (s == null) return;
    _forceWeb = true; // user ne khud embed server chuna
    setState(() => _server = s);
    _reload();
  }

  void _setEpisode(int season, int episode) {
    setState(() {
      _season = season;
      _episode = episode;
      _fixServer();
      _range = _rangeOf(_season, _episode);
      _forceWeb = false;
      _range = _rangeOf(season, episode);
    });
    _saveProgress();
    _reload();
  }

  Future<void> _pickSeason() async {
    final nums = _seasonNums();
    final n = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        final h = MediaQuery.of(ctx).size.height * 0.55;
        return SafeArea(
          child: SizedBox(
            height: h,
            child: Column(children: [
              const SizedBox(height: 10),
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 14),
              const Text('Select Season', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.builder(
                  itemCount: nums.length,
                  itemBuilder: (_, i) {
                    final s = nums[i];
                    final on = s == _season;
                    return ListTile(
                      title: Text('Season $s', style: TextStyle(color: on ? AppTheme.primaryNeon : Colors.white, fontWeight: on ? FontWeight.w800 : FontWeight.w500)),
                      subtitle: Text('${_epNums(s).length} episodes', style: const TextStyle(color: AppTheme.textMuted)),
                      trailing: on ? Icon(Icons.check, color: AppTheme.primaryNeon) : null,
                      onTap: () => Navigator.pop(ctx, s),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      },
    );
    if (n != null && n != _season) {
      final e = _epNums(n);
      _setEpisode(n, e.isEmpty ? 1 : e.first);
    }
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ───────── Download (ANI screen me button nahi dikhta, code bas pada hai) ─────────
  Future<void> _download() async {
    final m = widget.media;
    final ok = _okId;
    if (DownloadService.I.isDone(_dlId)) {
      _snack('Already downloaded. Check the Downloads tab.');
      return;
    }

    final future = AniApi.downloadServers().catchError((_) => <AniDownloadServer>[]);
    // Value: 'ok' for ok.ru direct, or AniDownloadServer
    final picked = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: FutureBuilder<List<AniDownloadServer>>(
          future: future,
          builder: (_, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon)),
              );
            }
            final list = snap.data ?? const <AniDownloadServer>[];
            if (list.isEmpty && ok == null) {
              return const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 28),
                child: Text(
                  'No download servers are enabled right now. Add servers from Admin Panel > Download Servers.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                ),
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Download Servers', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  m.isTv ? '${m.title} · S$_season E$_episode' : m.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                if (ok != null) ...[
                  _dlServerCard(
                    title: 'Direct Server (ok.ru)',
                    badge: 'HD / MP4',
                    highlight: true,
                    onTap: () => Navigator.pop(ctx, 'ok'),
                  ),
                  if (list.isNotEmpty) const SizedBox(height: 8),
                ],
                for (var i = 0; i < list.length; i++) ...[
                  _dlServerCard(
                    title: list[i].name,
                    badge: list[i].sourceType.toUpperCase(),
                    onTap: () => Navigator.pop(ctx, list[i]),
                  ),
                  if (i < list.length - 1) const SizedBox(height: 8),
                ],
              ]),
            );
          },
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == 'ok' && ok != null) {
      await _downloadOk(ok);
    } else if (picked is AniDownloadServer) {
      await _runAdminDownloadServer(picked);
    }
  }

  Widget _dlServerCard({
    required String title,
    required String badge,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: highlight ? AppTheme.primaryNeon.withValues(alpha: 0.12) : AppTheme.surfaceCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highlight ? AppTheme.primaryNeon.withValues(alpha: 0.7) : Colors.white.withValues(alpha: 0.16),
              width: highlight ? 1.3 : 1,
            ),
          ),
          child: Row(children: [
            Icon(Icons.cloud_download_rounded, color: AppTheme.primaryNeon, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.primaryNeon.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.primaryNeon.withValues(alpha: .4)),
              ),
              child: Text(
                badge,
                style: const TextStyle(color: AppTheme.primaryNeon, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _downloadOk(String ok) async {
    final m = widget.media;
    _snack('Checking qualities...');
    final opts = await DownloadService.I.options(ok);
    if (!mounted) return;
    if (opts.isEmpty) {
      _snack('This video cannot be downloaded right now.');
      return;
    }
    final opt = await showModalBottomSheet<DlOption>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Select Quality', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (var i = 0; i < opts.length; i++) ...[
              _dlServerCard(
                title: opts[i].label,
                badge: opts[i].bytes != null ? fmtBytes(opts[i].bytes!) : 'MP4',
                onTap: () => Navigator.pop(ctx, opts[i]),
              ),
              if (i < opts.length - 1) const SizedBox(height: 8),
            ],
          ]),
        ),
      ),
    );
    if (opt == null || !mounted) return;
    await DownloadService.I.start(
      aniToFilm(
        m,
        okId: ok,
        id: _dlId,
        title: m.isTv ? '${m.title} S$_season E$_episode' : null,
        season: m.isTv ? _season : null,
        episode: m.isTv ? _episode : null,
      ),
      opt,
    );
    if (mounted) _snack('Download started. Check the Downloads tab.');
  }

  Future<void> _runAdminDownloadServer(AniDownloadServer srv) async {
    final m = widget.media;
    final url = srv.urlFor(m, _season, _episode);
    final dlTitle = m.isTv ? '${m.title} S$_season E$_episode' : m.title;
    final dlSub = m.isTv ? '${m.title} · S$_season E$_episode · ${srv.name}' : srv.name;
    final thumb = m.poster ?? m.backdrop ?? '';

    if (srv.sourceType == 'web') {
      await _openWebDownload(srv.name, url);
      return;
    }

    if (srv.sourceType == 'mp4') {
      _snack('Checking file size...');
      final bytes = await DownloadService.I.probeUrlSize(url);
      if (!mounted) return;
      await DownloadService.I.startDirectUrl(
        id: _dlId,
        title: dlTitle,
        subtitle: dlSub,
        thumb: thumb,
        url: url,
        qualityLabel: srv.name,
        bytes: bytes,
      );
      _snack('Download started. Check the Downloads tab.');
      return;
    }

    _snack('Fetching download options from ${srv.name}...');
    List<ResolvedDlOption> opts = const [];
    try {
      opts = srv.sourceType == 'hls'
          ? await DownloadService.I.parseHlsVariants(url)
          : await DownloadService.I.resolveApiOptions(url);
    } catch (_) {}
    if (!mounted) return;
    if (opts.isEmpty) {
      _snack('No downloadable streams returned by ${srv.name}.');
      return;
    }

    final pick = opts.length == 1
        ? opts.first
        : await showModalBottomSheet<ResolvedDlOption>(
            context: context,
            backgroundColor: AppTheme.surfaceDark,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
            builder: (ctx) => SafeArea(
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(height: 14),
                  Text('${srv.name} · Select Quality', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final o in opts)
                    ListTile(
                      leading: const Icon(Icons.download_rounded, color: AppTheme.primaryNeon),
                      title: Text(o.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      trailing: Text(o.bytes != null ? fmtBytes(o.bytes!) : (o.isHls ? 'HLS' : ''), style: const TextStyle(color: AppTheme.textMuted)),
                      onTap: () => Navigator.pop(ctx, o),
                    ),
                  const SizedBox(height: 10),
                ]),
              ),
            ),
          );
    if (pick == null || !mounted) return;

    if (pick.isHls) {
      await DownloadService.I.startHlsDownload(
        id: _dlId,
        title: dlTitle,
        subtitle: dlSub,
        thumb: thumb,
        m3u8Url: pick.url,
        qualityLabel: pick.label,
        headers: pick.headers,
      );
    } else {
      await DownloadService.I.startDirectUrl(
        id: _dlId,
        title: dlTitle,
        subtitle: dlSub,
        thumb: thumb,
        url: pick.url,
        qualityLabel: pick.label,
        bytes: pick.bytes,
        headers: pick.headers,
      );
    }
    if (mounted) _snack('Download started. Check the Downloads tab.');
  }

  static const _dlUa =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  bool _looksLikeMediaOrDl(String raw) {
    final u = raw.toLowerCase();
    final path = Uri.tryParse(u)?.path ?? u;
    return path.endsWith('.mp4') ||
        path.endsWith('.mkv') ||
        path.endsWith('.webm') ||
        path.endsWith('.mov') ||
        path.endsWith('.m3u8') ||
        u.contains('.mp4?') ||
        u.contains('.mkv?') ||
        u.contains('.m3u8?') ||
        u.contains('response-content-disposition=attachment') ||
        u.contains('mime=video') ||
        u.contains('download=1');
  }

  Future<void> _handleInterceptedUrl(
    String fileUrl,
    String serverName,
    String referer,
    WebViewController ctrl, {
    BuildContext? sheetCtx,
  }) async {
    if (!fileUrl.startsWith('http')) return;
    final m = widget.media;
    final dlTitle = m.isTv ? '${m.title} S$_season E$_episode' : m.title;
    final dlSub = m.isTv ? '${m.title} · S$_season E$_episode · $serverName' : serverName;
    final thumb = m.poster ?? m.backdrop ?? '';

    var cookie = '';
    try {
      final raw = await ctrl.runJavaScriptReturningResult('document.cookie');
      cookie = '$raw'.replaceAll('"', '').trim();
    } catch (_) {}

    final headers = <String, String>{
      'User-Agent': _dlUa,
      if (referer.startsWith('http')) 'Referer': referer,
      if (cookie.isNotEmpty) 'Cookie': cookie,
    };

    if (sheetCtx != null && sheetCtx.mounted) {
      Navigator.pop(sheetCtx);
    }
    if (mounted) _snack('Starting in-app download...');

    if (fileUrl.toLowerCase().contains('.m3u8')) {
      await DownloadService.I.startHlsDownload(
        id: _dlId,
        title: dlTitle,
        subtitle: dlSub,
        thumb: thumb,
        m3u8Url: fileUrl,
        qualityLabel: serverName,
        headers: headers,
      );
    } else {
      final bytes = await DownloadService.I.probeUrlSize(fileUrl, headers: headers);
      await DownloadService.I.startDirectUrl(
        id: _dlId,
        title: dlTitle,
        subtitle: dlSub,
        thumb: thumb,
        url: fileUrl,
        qualityLabel: serverName,
        bytes: bytes,
        headers: headers,
      );
    }
    if (mounted) _snack('Downloading inside app. Check the Downloads tab.');
  }

  Future<void> _openWebDownload(String serverName, String url) async {
    var currentPageUrl = url;
    var started = false;
    BuildContext? pageCtx;

    late final WebViewController ctrl;
    ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_dlUa)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'NoxDl',
        onMessageReceived: (msg) {
          if (started) return;
          final u = msg.message.trim();
          if (u.startsWith('http')) {
            started = true;
            _handleInterceptedUrl(u, serverName, currentPageUrl, ctrl, sheetCtx: pageCtx);
          }
        },
      )
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (u) {
          if (u.startsWith('http')) currentPageUrl = u;
        },
        onPageFinished: (u) {
          if (u.startsWith('http')) currentPageUrl = u;
          ctrl.runJavaScript('''
            (function(){
              if (window.__noxDlHooked) return;
              window.__noxDlHooked = true;
              document.addEventListener('click', function(e){
                var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
                if (!a) return;
                var h = a.href || '';
                var low = h.toLowerCase();
                if (a.hasAttribute('download') || low.includes('.mp4') || low.includes('.mkv') || low.includes('.m3u8') || low.includes('download=1') || low.includes('attachment')) {
                  e.preventDefault();
                  NoxDl.postMessage(h);
                }
              }, true);
              var origOpen = window.open;
              window.open = function(u){
                if (u && typeof u === 'string' && u.startsWith('http')) {
                  var low = u.toLowerCase();
                  if (low.includes('.mp4') || low.includes('.mkv') || low.includes('.m3u8') || low.includes('download') || low.includes('attachment')) {
                    NoxDl.postMessage(u);
                    return null;
                  }
                  location.href = u;
                }
                return null;
              };
            })();
          ''');
        },
        onNavigationRequest: (req) {
          if (_looksLikeMediaOrDl(req.url)) {
            if (!started) {
              started = true;
              _handleInterceptedUrl(req.url, serverName, currentPageUrl, ctrl, sheetCtx: pageCtx);
            }
            return NavigationDecision.prevent;
          }
          if (req.url.startsWith('http')) currentPageUrl = req.url;
          return NavigationDecision.navigate;
        },
      ))
      ..loadRequest(Uri.parse(url));

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) {
          pageCtx = ctx;
          return Scaffold(
            backgroundColor: AppTheme.background,
            appBar: AppBar(
              backgroundColor: AppTheme.surfaceDark,
              title: Text('Download · $serverName', style: const TextStyle(fontSize: 16)),
            ),
            body: WebViewWidget(controller: ctrl),
          );
        },
      ),
    );
  }

  Widget _metaPill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
  );

  Widget _dlButton() {
    return ValueListenableBuilder<List<DownloadItem>>(
      valueListenable: DownloadService.I.items,
      builder: (_, __, ___) {
        final item = DownloadService.I.byId(_dlId);
        IconData icon = Icons.download_rounded;
        if (item != null) {
          if (item.state == DlState.done) {
            icon = Icons.download_done_rounded;
          } else if (item.state != DlState.failed) {
            icon = Icons.downloading_rounded;
          }
        }
        return InkWell(
          onTap: _download,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.primaryNeon.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.primaryNeon.withValues(alpha: .6)),
            ),
            child: Icon(icon, color: AppTheme.primaryNeon, size: 22),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final land = MediaQuery.of(context).orientation == Orientation.landscape;
    final player = _playerArea(land);

    if (_mode == _AniMode.native && land != _lastLand) {
      _lastLand = land;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        SystemChrome.setEnabledSystemUIMode(land ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
      });
    }

    // Landscape: sirf player, poori screen. Isse overflow / yellow border nahi aata.
    if (land) {
      final body = Scaffold(backgroundColor: Colors.black, body: SizedBox.expand(child: player));
      if (_mode != _AniMode.native) return body;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _toggleNativeFs(true);
        },
        child: body,
      );
    }

    final m = widget.media;
    final epNums = m.isTv ? _epNums(_season) : <int>[];
    final chunks = (epNums.length / _rangeSize).ceil();
    final rng = chunks == 0 ? 0 : _range.clamp(0, chunks - 1).toInt();
    final visEps = epNums.skip(rng * _rangeSize).take(_rangeSize).toList();
    final curEp = m.isTv ? _epOf(_season, _episode) : null;
    final recommended = () {
      final pool = widget.all.where((x) => x.id != m.id).toList();
      final myCats = m.cats.toSet();
      final sameCat = pool.where((x) => x.cats.any(myCats.contains)).toList();
      final sameType = pool.where((x) => x.type == m.type && !sameCat.contains(x)).toList();
      final rest = pool.where((x) => !sameCat.contains(x) && !sameType.contains(x)).toList();
      return [...sameCat, ...sameType, ...rest].take(14).toList();
    }();
    final neon = AppTheme.primaryNeon;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 46,
            child: Row(children: [
              IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
              Expanded(child: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
              IconButton(icon: const Icon(Icons.refresh, color: Colors.white70, size: 20), onPressed: _reload),
              TextButton.icon(onPressed: _changeServer, icon: const Icon(Icons.dns_rounded, size: 18), label: Text(_server.name)),
            ]),
          ),
          AspectRatio(aspectRatio: 16 / 9, child: player),
          Expanded(
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(m.title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
                      _dlButton(),
                    ]),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      if ((_details?.rating ?? 0) > 0)
                        _metaPill('★ ${_details!.rating!.toStringAsFixed(1)}', AppTheme.accentGold),
                      if (m.year != null && m.year!.isNotEmpty)
                        _metaPill(m.year!, Colors.white70),
                      if ((_details?.runtime ?? 0) > 0)
                        _metaPill('${_details!.runtime} min', Colors.white70),
                      _metaPill(
                        m.isTv ? 'TV Series · S$_season E$_episode${curEp?.name != null ? ' · ${curEp!.name}' : ''}' : 'Movie',
                        AppTheme.primaryNeon,
                      ),
                      for (final g in (_details?.genres ?? const <String>[]))
                        _metaPill(g, Colors.white60),
                    ]),
                    if ((_details?.tagline ?? '').isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '"${_details!.tagline}"',
                        style: TextStyle(color: AppTheme.primaryNeon.withValues(alpha: 0.9), fontStyle: FontStyle.italic, fontSize: 13),
                      ),
                    ],
                    if (((_details?.overview ?? '').isNotEmpty ? _details!.overview : (m.overview ?? '')).isNotEmpty) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () => setState(() => _more = !_more),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(
                            (_details?.overview ?? '').isNotEmpty ? _details!.overview : m.overview!,
                            maxLines: _more ? null : 4,
                            overflow: _more ? null : TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, height: 1.45, fontSize: 13.5),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _more ? 'Show less' : 'Read full overview',
                            style: TextStyle(color: AppTheme.primaryNeon, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ]),
                      ),
                    ],
                    if ((_details?.director ?? '').isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(Icons.movie_creation_outlined, size: 15, color: AppTheme.primaryNeon.withValues(alpha: 0.9)),
                        const SizedBox(width: 6),
                        const Text('Director: ', style: TextStyle(color: AppTheme.textMuted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        Expanded(
                          child: Text(
                            _details!.director,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ]),
                    ],
                    if ((_details?.cast ?? const <AniCastMember>[]).isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Row(children: [
                        Container(width: 4, height: 18, decoration: BoxDecoration(color: AppTheme.primaryNeon, borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: 8),
                        const Text('Cast & Crew', style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800)),
                        const Spacer(),
                        Text('${_details!.cast.length} members', style: const TextStyle(color: AppTheme.textMuted, fontSize: 11.5)),
                      ]),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 168,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _details!.cast.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final c = _details!.cast[i];
                            return Container(
                              width: 96,
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceCard.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                SizedBox(
                                  width: 96,
                                  height: 108,
                                  child: c.photoUrl.isNotEmpty
                                      ? Image.network(
                                          c.photoUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Container(
                                            color: AppTheme.surfaceDark,
                                            child: const Icon(Icons.person_rounded, color: Colors.white38, size: 38),
                                          ),
                                        )
                                      : Container(
                                          color: AppTheme.surfaceDark,
                                          child: const Icon(Icons.person_rounded, color: Colors.white38, size: 38),
                                        ),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2)),
                                        if (c.character.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(c.character, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.15)),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ]),
                            );
                          },
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
              if (m.isTv) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 0, 8),
                    child: SizedBox(
                      height: 40,
                      child: Row(children: [
                        // Purana dropdown pill (waisa hi)
                        GestureDetector(
                          onTap: _pickSeason,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceDark,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: neon.withValues(alpha: .6)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text('Season $_season', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                              const SizedBox(width: 6),
                              Icon(Icons.keyboard_arrow_down_rounded, color: neon),
                            ]),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Naya: Season 1, Season 2... ek row me, swipe hoti hai
                        Expanded(
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.only(right: 16),
                            itemCount: _seasonNums().length,
                            separatorBuilder: (_, __) => const SizedBox(width: 8),
                            itemBuilder: (_, i) {
                              final s = _seasonNums()[i];
                              final on = s == _season;
                              return GestureDetector(
                                onTap: () {
                                  if (s != _season) {
                                    final e = _epNums(s);
                                    _setEpisode(s, e.isEmpty ? 1 : e.first);
                                  }
                                },
                                child: Container(
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(
                                    color: on ? neon.withValues(alpha: .18) : AppTheme.surfaceDark,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: on ? neon : Colors.white24),
                                  ),
                                  child: Text(
                                    'Season $s',
                                    style: TextStyle(color: on ? neon : Colors.white70, fontWeight: on ? FontWeight.w800 : FontWeight.w600),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                if (chunks > 1)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        itemCount: chunks,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final start = i * _rangeSize;
                          final end = (start + _rangeSize > epNums.length ? epNums.length : start + _rangeSize) - 1;
                          final on = i == rng;
                          return GestureDetector(
                            onTap: () => setState(() => _range = i),
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: on ? neon.withValues(alpha: .18) : AppTheme.surfaceDark,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: on ? neon : Colors.white24),
                              ),
                              child: Text(
                                '${epNums[start]}-${epNums[end]}',
                                style: TextStyle(color: on ? neon : Colors.white70, fontWeight: on ? FontWeight.w800 : FontWeight.w600, fontSize: 12),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                        (ctx, i) {
                      final n = visEps[i];
                      final nm = _epOf(_season, n)?.name;
                      return ListTile(
                        dense: true,
                        selected: _episode == n,
                        selectedTileColor: neon.withValues(alpha: .15),
                        textColor: Colors.white,
                        selectedColor: neon,
                        iconColor: Colors.white70,
                        leading: Icon(_episode == n ? Icons.play_circle_fill : Icons.play_circle_outline),
                        title: Text(nm != null ? 'Episode $n · $nm' : 'Episode $n'),
                        subtitle: Text('Season $_season', style: const TextStyle(color: AppTheme.textMuted)),
                        onTap: () => _setEpisode(_season, n),
                      );
                    },
                    childCount: visEps.length,
                  ),
                ),
              ],
              if (recommended.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18, bottom: 24),
                    child: FilmRow(
                      title: 'Recommended For You',
                      films: recommended.map((x) => aniToFilm(x)).toList(),
                      onFilmTap: (ShortFilm f) {
                        final t = widget.all.where((x) => 'ani_${x.id}' == '${f.id}');
                        if (t.isNotEmpty) openAni(context, t.first, widget.servers, widget.all, replace: true);
                      },
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}