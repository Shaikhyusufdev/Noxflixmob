import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../services/net_service.dart';
import '../services/ok_resolver.dart';
import '../theme/app_theme.dart';
import '../widgets/no_internet_view.dart';
import '../widgets/nox_player_view.dart';
import '../widgets/share_bar.dart';
import '../services/watch_history.dart';
import '../widgets/download_sheet.dart';
import '../widgets/film_card.dart';

enum _Mode { resolving, native, web, offline, failed }

/// true  = native player (media_kit): quality/audio/subtitle controls, par start slow ho sakta hai
/// false = ok.ru WebView player: click karte hi jaldi chalta hai (purana tareeka)
const bool kUseNativePlayer = true;

/// true  = native player me "fullscreen" ka matlab: phone ki window rotate NAHI hoti (portrait lock),
///         player ko app ke andar 90 degree ghuma kar poori screen par bhar dete hain.
///         (landscape black-screen se bachne ka tareeka)
/// false = purana tareeka: asli screen rotation
const bool kRotateInApp = false;

/// Fullscreen me status/navigation bar chhupane (immersive).
const bool kFsImmersive = true;

/// Auto-rotate lock (har video me yaad rehta hai, app band hone tak)
bool _rotLockedGlobal = false;

class PlayerScreen extends StatefulWidget {
  final ShortFilm film;
  final List<ShortFilm> episodes;

  /// Downloaded file ka path. Diya ho to video internet ke bina isi file se chalega.
  final String? offlinePath;

  const PlayerScreen({
    super.key,
    required this.film,
    this.episodes = const [],
    this.offlinePath,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late WebViewController _ctrl;
  late ShortFilm _current;
  List<ShortFilm> _episodes = [];
  List<ShortFilm> _recent = []; // Recently added (sirf movies ke neeche)
  final GlobalKey _videoKey = GlobalKey();
  bool _isLoading = true;
  String? _selectedSeason;

  _Mode _mode = _Mode.resolving;
  OkSource? _src;
  int _token = 0;
  double _lastPos = 0;
  bool _lastFs = false;

  // kRotateInApp: in-app fullscreen
  bool _fakeFs = false;
  int _turns = 1; // 1 = clockwise, 3 = anti-clockwise

  // Phone ghumane par apne aap fullscreen (accelerometer se). Window portrait hi rehti hai.
  StreamSubscription? _accSub;
  bool _sensorLogged = false;
  double _accX = 0;
  bool _flipLocked = false; // left/right landscape button dabane ke baad us side par ruka hai
  bool _rotLocked = _rotLockedGlobal;
  int _oriState = 0; // 0 = portrait, 1/3 = landscape (quarter turns)
  int _oriCand = 0;
  DateTime _oriSince = DateTime.now();

  void _listenSensor() {
    _accSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.normalInterval)
        .listen((e) {
      if (!_sensorLogged) {
        _sensorLogged = true;
        debugPrint('FSLOG sensor started (x=${e.x.toStringAsFixed(1)} y=${e.y.toStringAsFixed(1)})');
      }
      _accX = e.x;
      // Left/right flip ke baad phone wapas seedha (portrait) ho jaye to lock hata do
      if (_flipLocked && e.y > 7.5) {
        _flipLocked = false;
        _applyOrientationPolicy();
      }
      if (!mounted || !kRotateInApp || _mode != _Mode.native || _rotLocked) {
        return;
      }
      int cand;
      if (e.x > 6.5) {
        cand = 1;
      } else if (e.x < -6.5) {
        cand = 3;
      } else if (e.y > 6.5) {
        cand = 0;
      } else {
        return; // beech ki position: kuch mat badlo
      }
      if (cand != _oriCand) {
        _oriCand = cand;
        _oriSince = DateTime.now();
        return;
      }
      if (cand == _oriState) return;
      if (DateTime.now().difference(_oriSince) <
          const Duration(milliseconds: 500)) {
        return;
      }
      _oriState = cand;
      debugPrint('FSLOG sensor -> $cand (x=${e.x.toStringAsFixed(1)} y=${e.y.toStringAsFixed(1)})');
      setState(() {
        if (cand == 0) {
          _fakeFs = false;
        } else {
          _turns = cand;
          _fakeFs = true;
        }
      });
    }, onError: (Object err) => debugPrint('FSLOG sensor error: $err'));
  }

  // Native fail hone par chupchap 2 baar naye link se dobara native try, phir Retry button
  int _nativeRetries = 0;
  bool _checking = false;
  StreamSubscription? _netSub;

  Widget? _fsWidget;
  VoidCallback? _fsExit;

  List<Map<String, String>> _audios = [];
  late String _audioId;
  double _resumeAt = 0;

  static const _bg = Color(0xFF000000);
  static const _chipBg = Color(0xFF1A1A1A);

  @override
  void initState() {
    super.initState();
    WatchHistory.add('${widget.film.id}');
    _current = widget.film;
    _audioId = _current.okRuVideoId;
    _episodes = widget.episodes;
    _selectedSeason = _current.season?.toString();
    _applyOrientationPolicy();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _initWebController();

    _loadAudios();
    _loadRecent();

    if (_episodes.isEmpty && _current.isSeries && widget.offlinePath == null) {
      _loadEpisodes();
    }

    // Net wapas aate hi offline page se apne aap chal pade
    _netSub = NetService.changes.listen((_) => _onNetChanged());
    _listenSensor();

    WidgetsBinding.instance.addPostFrameCallback((_) => _start());

    for (final ms in [300, 900]) {
      Future.delayed(Duration(milliseconds: ms), _applyOrientationPolicy);
    }
  }

  /// Native player (kRotateInApp) me window hamesha portrait lock; WebView me asli rotation allowed.
  void _applyOrientationPolicy() {
    if (!mounted || _fsWidget != null || _flipLocked) return;
    // Asli rotation + lock ON: jis orientation me ho wahi pakdo
    if (!kRotateInApp && _rotLocked) {
      final v = WidgetsBinding.instance.platformDispatcher.views.first;
      final land = v.physicalSize.width > v.physicalSize.height;
      SystemChrome.setPreferredOrientations(land
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp]);
      return;
    }
    final lock = kRotateInApp && _mode != _Mode.web;
    SystemChrome.setPreferredOrientations(
        lock ? [DeviceOrientation.portraitUp] : DeviceOrientation.values);
  }

  Future<void> _loadEpisodes() async {
    final sid = _current.seriesId;
    if (sid == null) return;
    final eps = await ApiService.getEpisodesBySeries(sid);
    if (!mounted) return;
    setState(() => _episodes = eps);
  }

  // ───────── helpers ─────────
  int _num(dynamic v) =>
      int.tryParse(RegExp(r'\d+').firstMatch('$v')?.group(0) ?? '') ?? 0;

  bool get _isSeries => _current.isSeries && _episodes.isNotEmpty;

  List<String> get _seasons {
    final set = <String>{};
    for (final e in _episodes) {
      set.add((e.season ?? '1').toString());
    }
    final list = set.toList()..sort((a, b) => _num(a).compareTo(_num(b)));
    return list;
  }

  List<ShortFilm> get _seasonEpisodes {
    final list = _episodes
        .where((e) => (e.season ?? '1').toString() == _selectedSeason)
        .toList()
      ..sort((a, b) => _num(a.episode).compareTo(_num(b.episode)));
    return list;
  }

  String _seasonLabel(String s) =>
      s.toLowerCase().contains('season') ? s : 'Season $s';

  String get _audioEmbedUrl =>
      _current.embedUrl.replaceAll(_current.okRuVideoId, _audioId);

  // ───────── START: pehle native player ─────────
  Future<void> _start({double startAt = 0, bool force = false}) async {
    if (!mounted) return;
    debugPrint('PLAYER start offlinePath=${widget.offlinePath}');
    if (!kUseNativePlayer) {
      _useWeb(startAt, why: 'native player disabled (kUseNativePlayer=false)');
      return;
    }
    final token = ++_token;
    setState(() {
      _mode = _Mode.resolving;
      _resumeAt = startAt;
      _src = null;
    });
    _applyOrientationPolicy();

    // Downloaded file: internet / resolver ki zaroorat nahi
    if (widget.offlinePath != null) {
      setState(() {
        _src = OkSource('offline_${_current.id}', [
          OkQuality(
            name: 'offline',
            label: 'Offline',
            rank: 0,
            url: widget.offlinePath!,
            hls: false,
          ),
        ]);
        _mode = _Mode.native;
      });
      return;
    }

    // Network band hai to resolver ka wait mat karo, seedha offline page
    if (await NetService.radioOffline()) {
      if (mounted && token == _token) _goOffline(startAt);
      return;
    }

    OkSource? src;
    try {
      src = await OkResolver.resolve(_audioId, force: force)
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('Resolve error: $e');
    }
    if (!mounted || token != _token) return;
    if (src == null || !src.hasPlayable) {
      _handleFailure(startAt, why: 'resolver returned no link');
      return;
    }

    setState(() {
      _src = src;
      _mode = _Mode.native;
    });
  }

  /// Native fail hua: offline ho to offline page, warna 2 baar chupchap retry, phir Retry button
  Future<void> _handleFailure(double pos, {required String why}) async {
    if (!mounted) return;
    debugPrint('PLAYER failure: $why');
    // Downloaded file nahi chali: "No internet" nahi, seedha Retry screen
    if (widget.offlinePath != null) {
      _goFailed(pos);
      return;
    }
    final online = await NetService.hasInternet();
    if (!mounted) return;
    if (!online) {
      _goOffline(pos);
      return;
    }
    if (_nativeRetries < 2) {
      _nativeRetries++;
      // Loader dikhta rahe, piche chupchap dobara try
      if (mounted) setState(() => _mode = _Mode.resolving);
      await Future.delayed(Duration(milliseconds: 400 * _nativeRetries));
      if (!mounted) return;
      await _start(startAt: pos, force: true);
      return;
    }
    _goFailed(pos);
  }

  /// Auto-retry khatam: user ko Retry button dikhao (naya full request)
  void _goFailed(double pos) {
    if (!mounted) return;
    _token++;
    _lastPos = pos;
    setState(() => _mode = _Mode.failed);
    _applyOrientationPolicy();
  }

  /// Retry button: counter reset, naya link nikalo, wahi position se
  void _retryFull() {
    _nativeRetries = 0;
    _start(startAt: _lastPos, force: true);
  }

  void _goOffline(double pos) {
    if (!mounted) return;
    _token++;
    _lastPos = pos;
    setState(() => _mode = _Mode.offline);
    _applyOrientationPolicy();
  }

  Future<void> _onNetChanged() async {
    if (!mounted || _mode != _Mode.offline) return;
    if (await NetService.hasInternet()) {
      if (mounted && _mode == _Mode.offline) _start(startAt: _lastPos);
    }
  }

  Future<void> _retryOnline() async {
    if (_checking) return;
    setState(() => _checking = true);
    final ok = await NetService.hasInternet();
    if (!mounted) return;
    setState(() => _checking = false);
    if (ok) {
      _start(startAt: _lastPos);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Still no internet connection'),
        duration: Duration(seconds: 2),
      ));
    }
  }

  /// ok.ru ka WebView player (sirf tab jab kUseNativePlayer=false ho). User ko koi technical message nahi dikhta.
  void _useWeb(double pos, {String why = ''}) {
    if (!mounted) return;
    _token++;
    debugPrint('WEB PLAYER: $why');
    setState(() {
      _mode = _Mode.web;
      _isLoading = true;
      _resumeAt = pos;
      _fakeFs = false; // WebView me asli rotation chalta hai
    });
    _applyOrientationPolicy();
    _ctrl.loadRequest(Uri.parse(_audioEmbedUrl));
  }

  // ───────── MULTI AUDIO (alag ok.ru ID wala) ─────────
  Future<void> _loadAudios() async {
    if (widget.offlinePath != null) return;
    final id = _current.id;
    final list = await ApiService.getAudios(id);
    if (!mounted || id != _current.id) return;
    setState(() => _audios = list);
  }

  Future<void> _switchAudio(Map<String, String> a) async {
    final id = a['id']!;
    if (id == _audioId) return;

    double pos = 0;
    if (_mode == _Mode.native) {
      pos = _lastPos;
    } else if (_mode == _Mode.web) {
      try {
        final r = await _ctrl.runJavaScriptReturningResult(
            "(function(){var v=document.querySelector('video');return v?v.currentTime:0;})()");
        pos = double.tryParse('$r'.replaceAll('"', '')) ?? 0;
      } catch (_) {}
    }
    if (!mounted) return;

    _audioId = id;
    _lastPos = pos;
    _nativeRetries = 0;
    await _start(startAt: pos);
  }

  void _applyResume() {
    final t = _resumeAt;
    if (t < 1 || _mode != _Mode.web) return;
    _resumeAt = 0;
    _ctrl.runJavaScript('''
      (function (t) {
        var n = 0;
        var i = setInterval(function () {
          var v = document.querySelector('video');
          if (v && v.readyState > 0) {
            try { v.currentTime = t; v.play(); } catch (e) {}
            clearInterval(i);
          }
          if (++n > 40) clearInterval(i);
        }, 500);
      })($t);
    ''');
  }

  void _showAudioMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14141F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Audio language',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ..._audios.map((a) {
                final sel = a['id'] == _audioId;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.headphones_rounded,
                      color: sel ? AppTheme.primaryNeon : Colors.white54),
                  title: Text(a['label'] ?? 'Audio',
                      style: TextStyle(
                          color: sel ? AppTheme.primaryNeon : Colors.white,
                          fontWeight: FontWeight.w600)),
                  trailing: sel
                      ? const Icon(Icons.check_circle_rounded,
                      color: AppTheme.primaryNeon)
                      : null,
                  onTap: () {
                    Navigator.of(context).pop();
                    _switchAudio(a);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _audioButton() {
    final cur = _audios.firstWhere((a) => a['id'] == _audioId,
        orElse: () => _audios.first);
    return GestureDetector(
      onTap: _showAudioMenu,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.primaryNeon.withOpacity(0.7)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.headphones_rounded, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(cur['label'] ?? 'Audio',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const Icon(Icons.arrow_drop_down_rounded,
                color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  // ───────── FULLSCREEN: native player ─────────
  void _toggleNativeFs(bool currentlyFs) {
    _flipLocked = false;
    // In-app rotation: window rotate nahi hoti, sirf player ghumta hai
    if (kRotateInApp && _mode != _Mode.web) {
      setState(() => _fakeFs = !currentlyFs);
      return;
    }

    // Purana tareeka: asli screen rotation
    if (currentlyFs) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (!mounted) return;
        _applyOrientationPolicy();
      });
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  /// Rotated fullscreen me kis taraf ghumana hai (phone ko doosri taraf ghumao to ye dabao)
  void _flipTurns() => setState(() => _turns = _turns == 1 ? 3 : 1);

  /// Landscape me left <-> right palto (phone ko physically ghumaye bina), button se
  void _flipLandscape() {
    if (kRotateInApp) {
      _flipTurns();
      return;
    }
    // x > 0: abhi landscapeLeft me hai -> right par jao, warna left par
    final toRight = _accX > 0;
    _flipLocked = true;
    SystemChrome.setPreferredOrientations([
      toRight ? DeviceOrientation.landscapeRight : DeviceOrientation.landscapeLeft,
    ]);
  }

  /// Fullscreen me status/navigation bar chhupao (portrait me wapas dikhao)
  void _applySystemUi(bool fs) {
    SystemChrome.setEnabledSystemUIMode(
        fs ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  /// Window portrait hai, par content ghuma hua: notch / bars ka padding bhi usi hisaab se ghumao
  EdgeInsets _rotPadding(EdgeInsets p) => _turns == 1
      ? EdgeInsets.fromLTRB(p.bottom, p.left, p.top, p.right)
      : EdgeInsets.fromLTRB(p.top, p.right, p.bottom, p.left);

  // ───────── FULLSCREEN: ok.ru WebView ka button ─────────
  void _enterFullscreen(Widget w, VoidCallback onHidden) {
    _fsExit = onHidden;
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (mounted) setState(() => _fsWidget = w);
  }

  void _leaveFullscreen() {
    if (_fsWidget == null) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _fsExit = null;
    if (mounted) setState(() => _fsWidget = null);

    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      _applyOrientationPolicy();
    });
  }

  void _closeFullscreen() {
    final exit = _fsExit;
    _leaveFullscreen();
    exit?.call();
  }

  // ───────── webview ─────────
  void _initWebController() {
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(
          'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36')
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted && _mode == _Mode.web) setState(() => _isLoading = true);
        },
        onPageFinished: (_) {
          if (_mode != _Mode.web) return;
          if (mounted) setState(() => _isLoading = false);
          _injectCleanup();
          _applyResume();
        },
        onWebResourceError: (e) async {
          debugPrint('WebView error: ${e.description}');
          if (_mode != _Mode.web) return;
          if (e.isForMainFrame ?? true) {
            if (!await NetService.hasInternet()) _goOffline(_lastPos);
          }
        },
        onNavigationRequest: (req) {
          if (!req.isMainFrame) return NavigationDecision.navigate;
          final host = Uri.tryParse(req.url)?.host ?? '';
          const allowed = ['ok.ru', 'okcdn.ru', 'mycdn.me', 'odnoklassniki.ru'];
          if (host.isEmpty || allowed.any((h) => host.endsWith(h))) {
            return NavigationDecision.navigate;
          }
          return NavigationDecision.prevent;
        },
      ));

    final platform = _ctrl.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setCustomWidgetCallbacks(
        onShowCustomWidget: (Widget widget, void Function() onHidden) {
          _enterFullscreen(widget, onHidden);
        },
        onHideCustomWidget: () {
          _leaveFullscreen();
        },
      );
    }
  }

  void _injectCleanup() {
    _ctrl.runJavaScript(r'''
      (function () {
        var css = `
          .vp_watermark, .vp-watermark, [class*="watermark"],
          .vp-share, [class*="share"],
          .vp-title, .vp-video-title, [class*="vp_title"],
          .vp-top-bar, [class*="top-bar"], [class*="topbar"],
          [class*="logo"], [class*="Logo"],
          .vp-more, [class*="more-link"],
          a[href*="ok.ru"], a[href*="vk.com"],
          .vp-link, [class*="vp_link"] {
            display: none !important;
            pointer-events: none !important;
          }
        `;
        var style = document.createElement('style');
        style.innerHTML = css;
        document.head.appendChild(style);
        window.open = function(){return null;};

        var st2 = document.createElement('style');
        st2.innerHTML = '* { -webkit-tap-highlight-color: transparent !important; }';
        document.head.appendChild(st2);

        var hideBusy = false;
        function hideSeekOverlay() {
          document.querySelectorAll('div, span').forEach(function (el) {
            var t = (el.textContent || '').trim();
            if (t.length < 20 && /^\d+\s*(seconds?|sec)$/i.test(t) && !el.querySelector('video')) {
              var n = el;
              while (n.parentElement && n.parentElement !== document.body &&
                     !n.parentElement.querySelector('video') &&
                     (n.parentElement.textContent || '').trim() === t) {
                n = n.parentElement;
              }
              n.style.setProperty('opacity', '0', 'important');
            }
          });
        }
        new MutationObserver(function () {
          if (hideBusy) return;
          hideBusy = true;
          setTimeout(function () { hideBusy = false; hideSeekOverlay(); }, 100);
        }).observe(document.documentElement, { childList: true, subtree: true, attributes: true });

        var hideRe = /^\s*(copy diagnostic info|video info)\s*$/i;
        var menuBusy = false;
        function trimMenu() {
          document.querySelectorAll('*').forEach(function (el) {
            if (el.children.length) return;
            var t = (el.textContent || '').trim();
            if (!t || t.length > 40 || !hideRe.test(t)) return;
            var row = el;
            while (row.parentElement && row.parentElement !== document.body &&
                   !row.parentElement.querySelector('video') &&
                   (row.parentElement.textContent || '').trim() === t) {
              row = row.parentElement;
            }
            row.style.setProperty('display', 'none', 'important');
          });
        }
        new MutationObserver(function () {
          if (menuBusy) return;
          menuBusy = true;
          setTimeout(function () { menuBusy = false; try { trimMenu(); } catch (e) {} }, 80);
        }).observe(document.documentElement, { childList: true, subtree: true });

        var tries = 0;
        function unmuteFix() {
          document.querySelectorAll('video').forEach(function (v) {
            if (v.muted || v.volume === 0) {
              v.muted = false;
              v.volume = 1;
              try { v.play(); } catch (e) {}
            }
          });
          document.querySelectorAll(
            '[class*="unmute" i], [aria-label*="nmute" i], [title*="nmute" i]'
          ).forEach(function (el) {
            if (!el.querySelector('video') && el.offsetWidth < 250 && el.offsetHeight < 250) {
              el.style.setProperty('display', 'none', 'important');
            }
          });
        }
        var t = setInterval(function () {
          unmuteFix();
          document.querySelectorAll('a[href*="ok.ru"], a[href*="vk.com"], [class*="watermark"]').forEach(function(el){ el.style.display='none'; });
          if (++tries > 60) clearInterval(t);
        }, 500);
        unmuteFix();
      })();
    ''');
  }

  Future<void> _loadRecent() async {
    if (widget.offlinePath != null) return;
    final all = await ApiService.getFilms();
    if (!mounted) return;
    setState(() => _recent = all.where((f) => f.type == 'film').toList());
  }

  List<Widget> _recentSection() {
    // Sirf movies ke neeche: episode / series ke neeche Recently Added nahi dikhega
    if (_current.type != 'film') return [];
    final shown = _recent.where((f) => f.id != _current.id).take(8).toList();
    if (shown.isEmpty) return [];
    return [
      const SizedBox(height: 22),
      const Text('Recently Added',
          style: TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      // Home ke Recently Added jaisa hi card (FilmCard), height bhi Home wali (225)
      SizedBox(
        height: FilmCard.rowHeight(context),
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: shown.length,
          itemBuilder: (_, i) => FilmCard(
            film: shown[i],
            onTap: () => _playEpisode(shown[i]),
          ),
        ),
      ),
    ];
  }

  Widget _recentCard(ShortFilm f) {
    final thumb = f.thumbnailUrl;
    return GestureDetector(
      onTap: () => _playEpisode(f),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumb.isNotEmpty)
              Image.network(thumb,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(color: _chipBg))
            else
              Container(color: _chipBg),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x33000000), Color(0xDD000000)],
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(f.audioTag,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(f.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _playEpisode(ShortFilm ep) {
    if (ep.id == _current.id) return;
    setState(() {
      _current = ep;
      _audios = [];
      _audioId = ep.okRuVideoId;
      _lastPos = 0;
    });
    _nativeRetries = 0;
    _start();
    _loadAudios();
  }

  @override
  void dispose() {
    _token++;
    _netSub?.cancel();
    _accSub?.cancel();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // ───────── UI ─────────
  Widget _backButton(bool fs) => Positioned(
    top: 6,
    left: 6,
    child: SafeArea(
      child: GestureDetector(
        onTap: () {
          if (fs) {
            _toggleNativeFs(true);
          } else {
            Navigator.of(context).pop();
          }
        },
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 18),
        ),
      ),
    ),
  );

  Widget _loader() => const Positioned.fill(
    child: ColoredBox(
      color: Colors.black,
      child: Center(
        child: CircularProgressIndicator(
            color: AppTheme.primaryNeon, strokeWidth: 2.5),
      ),
    ),
  );

  /// Video load nahi ho paya: sirf Retry button (naya full request)
  Widget _failedView() => Positioned.fill(
    child: ColoredBox(
      color: Colors.black,
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: Colors.white54, size: 38),
              const SizedBox(height: 10),
              const Text("Couldn't play this video",
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('Please try again',
                  style: TextStyle(color: Colors.white60, fontSize: 12)),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _retryFull,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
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
        ),
      ),
    ),
  );

  /// Auto-rotate lock: lock ON = phone ghumane par player rotate nahi hoga
  Widget _lockButton() => InkWell(
    onTap: () {
      setState(() {
        _rotLocked = !_rotLocked;
        _rotLockedGlobal = _rotLocked;
      });
      if (!kRotateInApp) _applyOrientationPolicy();
    },
    customBorder: const CircleBorder(),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Icon(
        _rotLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
        color: _rotLocked ? AppTheme.primaryNeon : Colors.white,
        size: 22,
      ),
    ),
  );

  Widget _videoBox(bool fs, {bool rotated = false}) {
    Widget inner;
    if (_mode == _Mode.native && _src != null) {
      final audioIdx = _audios.indexWhere((a) => a['id'] == _audioId);
      inner = NoxPlayerView(
        key: ValueKey('nox_${_current.id}_$_audioId'),
        source: _src!,
        title: _isSeries
            ? '${_current.seriesName ?? ''} E${_current.episode ?? ''}'
            : _current.title,
        startAt: _resumeAt,
        isFullscreen: fs,
        rotated: rotated,
        quarterTurns: rotated ? _turns : 0,
        onFlipRotation: (fs || rotated) ? _flipLandscape : null,
        onBack: () {
          if (fs) {
            _toggleNativeFs(true);
          } else {
            Navigator.of(context).pop();
          }
        },
        onToggleFullscreen: () => _toggleNativeFs(fs),
        onPosition: (s) => _lastPos = s,
        onReady: () => _nativeRetries = 0,
        onFailed: (s) => _handleFailure(s, why: 'native player failed'),
        audioLabels: _audios.map((a) => a['label'] ?? 'Audio').toList(),
        audioIndex: audioIdx < 0 ? 0 : audioIdx,
        onAudioSelected: (i) => _switchAudio(_audios[i]),
        topActions: [_lockButton()],
      );
    } else if (_mode == _Mode.web) {
      inner = Stack(
        children: [
          Positioned.fill(child: WebViewWidget(controller: _ctrl)),
          if (_isLoading) _loader(),
          if (_audios.length > 1)
            Positioned(
              top: 6,
              right: 6,
              child: SafeArea(child: _audioButton()),
            ),
          _backButton(fs),
        ],
      );
    } else if (_mode == _Mode.offline) {
      inner = Stack(
        children: [
          Positioned.fill(
            child: NoInternetView(
              compact: !fs,
              busy: _checking,
              onRetry: _retryOnline,
            ),
          ),
          _backButton(fs),
        ],
      );
    } else if (_mode == _Mode.failed) {
      inner = Stack(children: [_failedView(), _backButton(fs)]);
    } else {
      inner = Stack(children: [_loader(), _backButton(fs)]);
    }
    return KeyedSubtree(key: _videoKey, child: inner);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);

    // inApp = native flow me window portrait lock, fullscreen app ke andar ghuma kar
    final bool inApp = kRotateInApp && _mode != _Mode.web;
    final bool realLand = mq.orientation == Orientation.landscape;
    final bool fs = inApp ? _fakeFs : realLand;
    final bool rotated = inApp && fs;

    if (fs != _lastFs) {
      _lastFs = fs;
      debugPrint('FSLOG fs=$fs rotated=$rotated turns=$_turns size=${mq.size} mode=$_mode');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !kFsImmersive) return;
        _applySystemUi(fs);
        // Kuch phones par pehli baar bars wapas aa jaate hain, isliye thodi der baad dobara
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted && _lastFs == fs) _applySystemUi(fs);
        });
      });
    }

    final topPad = fs ? 0.0 : mq.padding.top;
    final videoH = fs ? mq.size.height : mq.size.width * 9 / 16;

    final Widget page = Scaffold(
      backgroundColor: _bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          fs
              ? const SizedBox.shrink()
              : Positioned(
            top: topPad + videoH,
            left: 0,
            right: 0,
            bottom: 0,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _header()),
                    DownloadButton(film: _current, size: 26),
                  ],
                ),
                const SizedBox(height: 12),
                ShareBar(film: _current),
                const SizedBox(height: 16),
                if (_isSeries)
                  ..._seriesSection()
                else
                  ..._filmSection(),
              ],
            ),
          ),
          if (rotated)
            Positioned.fill(
              child: RotatedBox(
                quarterTurns: _turns,
                child: MediaQuery(
                  // Child ko ghumi hui (landscape jaisi) screen dikhao:
                  // size swap, aur notch/status-bar ka padding hatao (wo ghumta nahi)
                  data: mq.copyWith(
                    size: Size(mq.size.height, mq.size.width),
                    padding: _rotPadding(mq.padding),
                    viewPadding: _rotPadding(mq.viewPadding),
                    viewInsets: EdgeInsets.zero,
                  ),
                  child: _videoBox(true, rotated: true),
                ),
              ),
            )
          else
            Positioned(
              top: topPad,
              left: 0,
              right: 0,
              height: videoH,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: !fs,
                child: _videoBox(fs),
              ),
            ),
        ],
      ),
    );

    return PopScope(
      canPop: _fsWidget == null && !fs,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_fsWidget != null) {
          _closeFullscreen();
        } else if (fs) {
          _toggleNativeFs(true);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          page,
          if (_fsWidget != null)
            Positioned.fill(
              child: ColoredBox(color: Colors.black, child: _fsWidget!),
            ),
        ],
      ),
    );
  }

  Widget _header() {
    final title =
    _isSeries ? (_current.seriesName ?? _current.title) : _current.title;
    final sub = _isSeries
        ? '${_seasonLabel((_current.season ?? '1').toString())} • Episode ${_current.episode ?? ''} • ${_current.title}'
        : 'NoxFlix • ${_current.creator}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(sub,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 13)),
      ],
    );
  }

  List<Widget> _filmSection() {
    final meta = <String>[
      _current.year,
      _current.duration,
      _current.category,
    ].where((s) => s.isNotEmpty && s != 'null').toList();

    final desc = _current.description.trim();

    return [
      if (meta.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: meta
              .map((m) => Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _chipBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(m,
                style: const TextStyle(
                    color: Colors.white70, fontSize: 12)),
          ))
              .toList(),
        ),
      const SizedBox(height: 18),
      const Text('Description',
          style: TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _chipBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          desc.isEmpty ? 'No description added.' : desc,
          style:
          const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
        ),
      ),
      ..._recentSection(), // Recently Added (sirf movies ke neeche)
    ];
  }

  List<Widget> _seriesSection() {
    final seasons = _seasons;
    if (_selectedSeason == null || !seasons.contains(_selectedSeason)) {
      _selectedSeason = seasons.first;
    }
    final eps = _seasonEpisodes;

    return [
      SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: seasons.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final s = seasons[i];
            final sel = s == _selectedSeason;
            return GestureDetector(
              onTap: () => setState(() => _selectedSeason = s),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                  border:
                  Border.all(color: sel ? Colors.white : Colors.white38),
                ),
                child: Text(_seasonLabel(s),
                    style: TextStyle(
                        color: sel ? Colors.black : Colors.white,
                        fontWeight: FontWeight.w600)),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 18),
      const Text('Episodes',
          style: TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: eps.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.5,
        ),
        itemBuilder: (_, i) => _episodeCard(eps[i]),
      ),
    ];
  }

  Widget _episodeCard(ShortFilm ep) {
    final selected = ep.id == _current.id;
    final thumb = ep.thumbnailUrl;
    return GestureDetector(
      onTap: () => _playEpisode(ep),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: selected ? Colors.white : Colors.transparent, width: 2.5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumb.isNotEmpty)
                Image.network(thumb,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: _chipBg))
              else
                Container(color: _chipBg),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x33000000), Color(0xDD000000)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Episode : ${ep.episode ?? ''}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(ep.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}