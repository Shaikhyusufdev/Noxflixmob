import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/ok_resolver.dart';
import '../theme/app_theme.dart';

enum _Fit { fit, fill, stretch }

/// true = video ke neeche peele rang me timing dikhti hai (speed check ke liye). Final release me false kar dena.
const bool _kShowTiming = false;

/// Landscape/rotate par video kali (black) ho to ise true karo (hardware decode band, software decode).
/// Pehle false rakh ke test karo.
const bool _kSoftwareDecode = false;

class NoxPlayerView extends StatefulWidget {
  final OkSource source;
  final String title;
  final double startAt;
  final bool isFullscreen;
  final VoidCallback onBack;
  final VoidCallback onToggleFullscreen;
  final ValueChanged<double> onPosition;
  final VoidCallback onReady;

  /// Saari qualities fail ho gayi (ya baar-baar connection toota). Parent decide karta hai aage kya karna hai.
  final ValueChanged<double> onFailed;
  final List<Widget> topActions;

  /// Alag ok.ru ID wali languages (admin me jo dusri language link ho)
  final List<String> audioLabels;
  final int audioIndex;
  final ValueChanged<int>? onAudioSelected;

  /// In-app rotated fullscreen (player ko RotatedBox se ghumaya gaya hai)
  final bool rotated;
  final int quarterTurns; // rotated me kitne quarter turn (1 ya 3)
  final VoidCallback? onFlipRotation; // ulta dikhe to direction badalne ka button

  const NoxPlayerView({
    super.key,
    required this.source,
    required this.title,
    this.startAt = 0,
    required this.isFullscreen,
    required this.onBack,
    required this.onToggleFullscreen,
    required this.onPosition,
    required this.onReady,
    required this.onFailed,
    this.topActions = const [],
    this.audioLabels = const [],
    this.audioIndex = 0,
    this.onAudioSelected,
    this.rotated = false,
    this.quarterTurns = 0,
    this.onFlipRotation,
  });

  @override
  State<NoxPlayerView> createState() => _NoxPlayerViewState();
}

class _NoxPlayerViewState extends State<NoxPlayerView> {
  static const Color _neon = AppTheme.primaryNeon;

  /// Isi video me rotate karne par quality wahi rahe (naya widget banta hai).
  /// Naya video khulne par hamesha sabse low quality se start hota hai.
  static String? _stickyId;
  static String? _stickyQ;

  late final Player _p = Player(
    configuration: const PlayerConfiguration(bufferSize: 64 * 1024 * 1024),
  );
  late final VideoController _vc = VideoController(
    _p,
    configuration: const VideoControllerConfiguration(
      enableHardwareAcceleration: !_kSoftwareDecode,
    ),
  );
  final List<StreamSubscription> _ss = [];

  final _pos = ValueNotifier<Duration>(Duration.zero);
  final _dur = ValueNotifier<Duration>(Duration.zero);

  List<AudioTrack> _aTracks = [];
  List<SubtitleTrack> _sTracks = [];
  AudioTrack? _aCur;
  SubtitleTrack? _sCur;
  String? _prefAudio; // pasand ki audio (quality badalne par wapas lagane ke liye)
  String? _prefSub; // null = jo ho, '' = off
  int _extSub = -1; // ok.ru ka external subtitle index (-1 = koi nahi)
  bool _subOffByUser = false; // user ne khud subtitle off/badla to auto-on mat karo
  double _subScale = 1.25; // subtitle size (1.0 = purana size). A- / A+ buttons se badalta hai

  int _qIndex = 0;
  int _tried = 0;
  bool _loading = true;
  bool _buffering = false;
  bool _playing = false;
  bool _controls = true;
  bool _dragging = false;
  double _dragValue = 0;
  bool _muted = false;
  double _speed = 1.0;
  _Fit _fit = _Fit.fit;
  bool _reportedFail = false;
  bool _readyReported = false;
  Timer? _hideTimer;
  Timer? _flashTimer;
  Timer? _startTimer;
  String? _flashText;
  Offset _lastTap = Offset.zero;

  // ── error / retry state ──
  bool _started = false; // is open ke baad video asal me chal pada?
  bool _reopening = false;
  int _midRetries = 0;
  int _sameRetries = 0; // start na hone par wahi quality dobara (back-and-play jaisa)
  DateTime _lastFailAt = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _openPos = Duration.zero;
  Duration _resumePos = Duration.zero; // retry par yahin se chalega

  // ── timing logs ──
  final Stopwatch _sw = Stopwatch();
  String? _timing; // screen par dikhne wala timing (debug)
  String _box = ''; // player box ka size (landscape debug)
  bool _metaLogged = false;

  @override
  void initState() {
    super.initState();
    _resumePos = Duration(milliseconds: (widget.startAt * 1000).round());
    _ss.add(_p.stream.position.listen((d) {
      _pos.value = d;
      widget.onPosition(d.inMilliseconds / 1000.0);
      if (_started) {
        _resumePos = d;
      } else if (_playing &&
          d > _openPos + const Duration(milliseconds: 250)) {
        _markStarted();
      }
    }));
    _ss.add(_p.stream.duration.listen((d) {
      _dur.value = d;
      if (d > Duration.zero) {
        if (!_metaLogged) {
          _metaLogged = true;
          debugPrint('PLAYER timing: metadata ${_sw.elapsedMilliseconds} ms');
          _timing =
          '${widget.source.qualities[_qIndex].name} | metadata ${_sw.elapsedMilliseconds} ms';
        }
        if (_loading && mounted) setState(() => _loading = false);
        if (!_readyReported) {
          _readyReported = true;
          widget.onReady();
        }
      }
    }));
    _ss.add(_p.stream.playing.listen((v) {
      if (mounted) setState(() => _playing = v);
    }));
    _ss.add(_p.stream.buffering.listen((v) {
      if (mounted) setState(() => _buffering = v);
    }));
    _ss.add(_p.stream.tracks.listen(_onTracks));
    _ss.add(_p.stream.track.listen((t) {
      if (mounted) {
        setState(() {
          _aCur = t.audio;
          _sCur = t.subtitle;
        });
      }
    }));
    _ss.add(_p.stream.error.listen((e) {
      debugPrint('PLAYER error: $e');
      if (_reportedFail || _reopening) return;
      if (_started) {
        _midRetry();
      } else {
        _tryNext();
      }
    }));
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedFit = prefs.getString('player_fit');
    _fit = _Fit.values
        .firstWhere((f) => f.name == savedFit, orElse: () => _Fit.fit);
    _subScale = prefs.getDouble('player_sub_scale') ?? 1.25;
    _qIndex = _pickQuality();
    if (!mounted) return;
    await _tune();
    if (!mounted) return;
    await _open(_resumePos);
  }

  Future<void> _setProp(String k, String v) async {
    try {
      final pl = _p.platform as dynamic;
      await pl.setProperty(k, v);
    } catch (e) {
      debugPrint('PLAYER prop $k skipped: $e');
    }
  }

  /// Jaldi start hone ke liye mpv settings
  Future<void> _tune() async {
    await _setProp('cache', 'yes');
    await _setProp('cache-pause-initial', 'no'); // buffer bharne ka wait mat karo
    await _setProp('demuxer-readahead-secs', '60'); // aage ka 60 sec buffer
    await _setProp('cache-secs', '60');
    await _setProp('demuxer-max-bytes', '${100 * 1024 * 1024}'); // buffer max 100 MB
    await _setProp('demuxer-max-back-bytes', '${20 * 1024 * 1024}');
    await _setProp('demuxer-lavf-analyzeduration', '1'); // stream analyse jaldi khatam
    await _setProp('demuxer-lavf-probesize', '1000000');
    await _setProp('network-timeout', '15');
    // Chalte video me connection abort ho (tcp ffurl_read -103) to ffmpeg khud reconnect kare,
    // hamare "reopen" se video replay jaisa na dikhe
    await _setProp('stream-lavf-o',
        'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_at_eof=1,reconnect_delay_max=5');
  }

  /// Default: sabse chhota mp4 (fast play). mp4 na ho tabhi HLS (low variant).
  int _pickQuality() {
    final qs = widget.source.qualities;
    if (qs.isEmpty) return 0;

    if (_stickyId == widget.source.id && _stickyQ != null) {
      final i = qs.indexWhere((q) => q.name == _stickyQ);
      if (i >= 0) return i;
    }

    var low = -1;
    for (var i = 0; i < qs.length; i++) {
      if (qs[i].hls) continue;
      if (low < 0 || qs[i].rank < qs[low].rank) low = i;
    }
    final hlsIdx = qs.indexWhere((q) => q.hls);

    // mp4 = 1 connection, jaldi start. HLS me master + variant + segment (kai round-trip) lagte hain.
    if (low >= 0) return low;
    if (hlsIdx >= 0) return hlsIdx;
    return 0;
  }

  List<int> _order(int first) {
    final n = widget.source.qualities.length;
    return [
      first,
      for (var i = first - 1; i >= 0; i--) i,
      for (var i = first + 1; i < n; i++) i,
    ];
  }

  Future<void> _open(Duration start, {bool play = true}) async {
    if (mounted) setState(() => _loading = true);
    _started = false;
    _openPos = start;
    _metaLogged = false;
    _sw
      ..reset()
      ..start();
    _startTimer?.cancel();
    if (play) {
      // 15 sec me video shuru na ho to pehle wahi quality dobara, phir agli quality
      _startTimer = Timer(const Duration(seconds: 15), () {
        if (!_started && mounted && !_reportedFail) {
          debugPrint('PLAYER start timeout (same retries: $_sameRetries)');
          if (_sameRetries < 1) {
            _sameRetries++;
            _open(_resumePos);
          } else {
            _sameRetries = 0;
            _tryNext();
          }
        }
      });
    }
    final q = widget.source.qualities[_qIndex];
    // HLS me hamesha sabse low variant se shuru (mpv default max uthata hai, wo slow start deta hai)
    await _setProp('hls-bitrate', q.hls ? 'min' : 'max');
    debugPrint('PLAYER open ${q.name} ${q.url}');
    try {
      await _p.open(
        Media(q.url, httpHeaders: OkResolver.playHeaders, start: start),
        play: play,
      );
    } catch (e) {
      debugPrint('PLAYER open failed: $e');
      _tryNext();
    }
  }

  void _markStarted() {
    _started = true;
    _tried = 0;
    _midRetries = 0;
    _sameRetries = 0;
    _startTimer?.cancel();
    _applyExtSub();
    debugPrint('PLAYER timing: first frame ${_sw.elapsedMilliseconds} ms');
    if (mounted) {
      setState(() => _timing =
      '${_timing ?? widget.source.qualities[_qIndex].name} | first frame ${_sw.elapsedMilliseconds} ms');
    }
  }

  /// Video shuru hone se pehle fail: agli quality try karo, sab fail ho to parent ko batao
  void _tryNext() {
    if (_reportedFail) return;
    final now = DateTime.now();
    if (now.difference(_lastFailAt) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastFailAt = now;
    final order = _order(_qIndex);
    _tried++;
    if (_tried >= order.length) {
      _fail();
      return;
    }
    _qIndex = order[1];
    _open(_resumePos);
  }

  /// Video chalte-chalte connection toota: wahi quality dobara, wahi position se (max 2 baar)
  Future<void> _midRetry() async {
    if (_reopening || _reportedFail) return;
    _midRetries++;
    if (_midRetries > 4) {
      _fail();
      return;
    }
    _reopening = true;
    _flash('Reconnecting...');
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    try {
      await _open(_resumePos);
    } catch (_) {}
    _reopening = false;
  }

  void _fail() {
    if (_reportedFail) return;
    _reportedFail = true;
    _startTimer?.cancel();
    widget.onFailed(_resumePos.inMilliseconds / 1000.0);
  }

  // ───────── tracks ─────────
  void _onTracks(Tracks t) {
    final a = t.audio.where((x) => x.id != 'auto' && x.id != 'no').toList();
    final s = t.subtitle.where((x) => x.id != 'auto' && x.id != 'no').toList();
    debugPrint('TRACKS audio=${a.length} subs=${s.length}');
    for (final x in a) {
      debugPrint('TRACK audio $x');
    }
    for (final x in s) {
      debugPrint('TRACK sub $x');
    }
    if (!mounted) return;
    setState(() {
      _aTracks = a;
      _sTracks = s;
    });
    // Quality badalne ke baad pehle wali choice wapas lagao
    if (_prefAudio != null) {
      for (final x in a) {
        if (_key(x.title, x.language, x.id) == _prefAudio) {
          _p.setAudioTrack(x);
          break;
        }
      }
    }
    if (_prefSub == '') {
      _p.setSubtitleTrack(SubtitleTrack.no());
    } else if (_prefSub != null) {
      for (final x in s) {
        if (_key(x.title, x.language, x.id) == _prefSub) {
          _p.setSubtitleTrack(x);
          break;
        }
      }
    }
  }

  /// Audio section tabhi dikhao jab tracks me asli alag naam/language ho
  bool get _hasRealAudio {
    if (_aTracks.length < 2) return false;
    final labels = <String>{};
    var withInfo = 0;
    for (final t in _aTracks) {
      final title = (t.title ?? '').trim();
      final lang = (t.language ?? '').trim();
      if (title.isNotEmpty || lang.isNotEmpty) {
        withInfo++;
        labels.add('${title.toLowerCase()}|${lang.toLowerCase()}');
      }
    }
    return withInfo >= 2 && labels.length >= 2;
  }

  String _key(String? title, String? lang, String id) =>
      '${title ?? ''}|${lang ?? ''}|$id';

  String _label(String? title, String? lang, String id, int i, String kind) {
    final t = (title ?? '').trim();
    final l = (lang ?? '').trim();
    if (t.isNotEmpty && l.isNotEmpty && t.toLowerCase() != l.toLowerCase()) {
      return '$t ($l)';
    }
    if (t.isNotEmpty) return t;
    if (l.isNotEmpty) return l;
    return '$kind ${i + 1}';
  }

  bool _isAudioSelected(int i) {
    final cur = _aCur;
    if (cur == null) return i == 0;
    if (cur.id == 'auto') return i == 0;
    return cur.id == _aTracks[i].id;
  }

  void _pickAudio(int i) {
    final t = _aTracks[i];
    _prefAudio = _key(t.title, t.language, t.id);
    _p.setAudioTrack(t);
    _flash('Audio: ${_label(t.title, t.language, t.id, i, 'Audio')}');
  }

  /// Video me ok.ru ka subtitle ho to shuru hote hi on ho jaye (website ki tarah)
  void _applyExtSub() {
    final subs = widget.source.subtitles;
    if (subs.isEmpty) return;
    if (_subOffByUser && _extSub < 0) return;
    _pickExt(_extSub >= 0 ? _extSub : 0, announce: false);
  }

  void _pickExt(int i, {bool announce = true}) {
    final s = widget.source.subtitles[i];
    _extSub = i;
    _subOffByUser = false;
    _prefSub = null;
    _p.setSubtitleTrack(
        SubtitleTrack.uri(s.url, title: s.label, language: s.lang));
    if (announce) _flash('Subtitles: ${s.label}');
    if (mounted) setState(() {});
  }

  void _pickSub(SubtitleTrack? t, int i) {
    _extSub = -1;
    _subOffByUser = true;
    if (t == null) {
      _prefSub = '';
      _p.setSubtitleTrack(SubtitleTrack.no());
      _flash('Subtitles off');
    } else {
      _prefSub = _key(t.title, t.language, t.id);
      _p.setSubtitleTrack(t);
      _flash('Subtitles: ${_label(t.title, t.language, t.id, i, 'Subtitle')}');
    }
  }

  // ───────── controls ─────────
  void _kickHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _playing && !_dragging) setState(() => _controls = false);
    });
  }

  void _toggleControls() {
    setState(() => _controls = !_controls);
    if (_controls) _kickHide();
  }

  void _togglePlay() {
    _p.playOrPause();
    _kickHide();
  }

  Future<void> _seekBy(int s) async {
    var t = _pos.value + Duration(seconds: s);
    if (t < Duration.zero) t = Duration.zero;
    if (t > _dur.value) t = _dur.value;
    await _p.seek(t);
    _flash('${s > 0 ? '+' : ''}$s s');
    _kickHide();
  }

  void _onDoubleTap() {
    final w = context.size?.width ?? 300;
    if (_lastTap.dx < w / 3) {
      _seekBy(-10);
    } else if (_lastTap.dx > w * 2 / 3) {
      _seekBy(10);
    } else {
      _togglePlay();
    }
  }

  void _toggleMute() {
    _muted = !_muted;
    _p.setVolume(_muted ? 0 : 100);
    setState(() {});
    _flash(_muted ? 'Muted' : 'Sound on');
    _kickHide();
  }

  Future<void> _setFit(_Fit f) async {
    setState(() => _fit = f);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('player_fit', f.name);
  }

  Future<void> _cycleFit() async {
    final next = _Fit.values[(_fit.index + 1) % _Fit.values.length];
    await _setFit(next);
    _flash(_fitLabel(next));
    _kickHide();
  }

  String _fitLabel(_Fit f) => f == _Fit.fit
      ? 'Fit'
      : f == _Fit.fill
      ? 'Fill'
      : 'Stretch';

  BoxFit get _boxFit => _fit == _Fit.fit
      ? BoxFit.contain
      : _fit == _Fit.fill
      ? BoxFit.cover
      : BoxFit.fill;

  void _setSpeed(double s) {
    _speed = s;
    _p.setRate(s);
    setState(() {});
  }

  Future<void> _switchQuality(int i) async {
    if (i == _qIndex) return;
    final pos = _pos.value;
    final wasPlaying = _playing;
    _qIndex = i;
    _tried = 0;
    _resumePos = pos;
    // Isi video me rotate karne par ye quality bani rahe
    _stickyId = widget.source.id;
    _stickyQ = widget.source.qualities[i].name;
    await _open(pos, play: wasPlaying);
  }

  void _flash(String t) {
    _flashTimer?.cancel();
    if (mounted) setState(() => _flashText = t);
    _flashTimer = Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _flashText = null);
    });
  }

  // ───────── settings (portrait: bottom sheet, landscape: right side panel) ─────────

  /// Glass (blur + transparent) background: settings panel / sheet ke liye
  Widget _glass({required Widget child, BorderRadius? radius}) {
    return ClipRRect(
      borderRadius: radius ?? BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0x59000000), // 35% black; text na padh paye to 0x80000000 karo
            border: Border.all(color: Colors.white.withOpacity(0.15)),
            borderRadius: radius,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _chip(String text, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? _neon : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? _neon : Colors.white24),
        ),
        child: Text(text,
            style: TextStyle(
                color: selected ? Colors.black : Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(t,
        style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5)),
  );

  /// Subtitle size badlo (A- / A+). Yaad rehta hai, agle videos me bhi wahi size.
  Future<void> _setSubScale(double v) async {
    final nv = v.clamp(0.6, 3.0).toDouble();
    if (mounted) setState(() => _subScale = nv);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('player_sub_scale', nv);
  }

  Widget _sizeBtn(String text, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _settingsBody(BuildContext ctx, void Function(VoidCallback) setS) {
    final qs = widget.source.qualities;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_hasRealAudio) ...[
          _title('AUDIO'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < _aTracks.length; i++)
              _chip(
                  _label(_aTracks[i].title, _aTracks[i].language,
                      _aTracks[i].id, i, 'Audio'),
                  _isAudioSelected(i), () {
                _pickAudio(i);
                setS(() {});
              }),
          ]),
        ],
        if (widget.audioLabels.length > 1) ...[
          _title('AUDIO LANGUAGE'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < widget.audioLabels.length; i++)
              _chip(widget.audioLabels[i], i == widget.audioIndex, () {
                Navigator.of(ctx).pop();
                widget.onAudioSelected?.call(i);
              }),
          ]),
        ],
        if (_sTracks.isNotEmpty || widget.source.subtitles.isNotEmpty) ...[
          _title('SUBTITLES'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _chip('Off', (_sCur == null || _sCur!.id == 'no') && _extSub < 0,
                    () {
                  _pickSub(null, 0);
                  setS(() {});
                }),
            for (var i = 0; i < widget.source.subtitles.length; i++)
              _chip(widget.source.subtitles[i].label, _extSub == i, () {
                _pickExt(i);
                setS(() {});
              }),
            for (var i = 0; i < _sTracks.length; i++)
              _chip(
                  _label(_sTracks[i].title, _sTracks[i].language,
                      _sTracks[i].id, i, 'Subtitle'),
                  _sCur?.id == _sTracks[i].id && _extSub < 0, () {
                _pickSub(_sTracks[i], i);
                setS(() {});
              }),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            const Text('Size',
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 14),
            _sizeBtn('A-', () {
              _setSubScale(_subScale - 0.15);
              setS(() {});
            }),
            const SizedBox(width: 12),
            Text('${(_subScale * 100).round()}%',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
            const SizedBox(width: 12),
            _sizeBtn('A+', () {
              _setSubScale(_subScale + 0.15);
              setS(() {});
            }),
          ]),
        ],
        _title('QUALITY'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < qs.length; i++)
            _chip(qs[i].hls ? 'Low (fast)' : qs[i].label, i == _qIndex, () {
              Navigator.of(ctx).pop();
              _switchQuality(i);
            }),
        ]),
        _title('SCREEN FIT'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in _Fit.values)
            _chip(_fitLabel(f), f == _fit, () {
              _setFit(f);
              setS(() {});
            }),
        ]),
        _title('SPEED'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
            _chip('${s}x', s == _speed, () {
              _setSpeed(s);
              setS(() {});
            }),
        ]),
      ],
    );
  }

  void _openSettings() {
    _hideTimer?.cancel();
    final mq = MediaQuery.of(context);
    final land = mq.orientation == Orientation.landscape;

    // Rotated me notch/status-bar padding nahi lagta (wo ghumta nahi)
    Widget rotatedPanel(Widget c) =>
        widget.rotated ? c : SafeArea(child: c);

    Future<dynamic> f;
    if (land) {
      // Landscape: video dikhta rahe, isliye right side panel
      final width = math.min(360.0, mq.size.width * 0.55);
      f = showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close',
        barrierColor: Colors.black26,
        transitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (ctx, _, __) {
          Widget panel(double w) => Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: Colors.transparent,
              child: _glass(
                child: SizedBox(
                  width: w,
                  height: double.infinity,
                  child: rotatedPanel(
                    StatefulBuilder(
                      builder: (ctx, setS) => SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: _settingsBody(ctx, setS),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          if (!widget.rotated) return panel(width);
          // Window portrait hai, isliye panel ko bhi player ke saath ghumao
          return RotatedBox(
            quarterTurns: widget.quarterTurns,
            child: LayoutBuilder(
              builder: (_, c) => panel(math.min(360.0, c.maxWidth * 0.55)),
            ),
          );
        },
        transitionBuilder: (ctx, anim, _, child) => widget.rotated
            ? FadeTransition(opacity: anim, child: child)
            : SlideTransition(
          position:
          Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
              .animate(CurvedAnimation(
              parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );
    } else {
      f = showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black26,
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.85),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => _glass(
          radius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: StatefulBuilder(
            builder: (ctx, setS) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _settingsBody(ctx, setS),
              ),
            ),
          ),
        ),
      );
    }
    f.whenComplete(_kickHide);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _flashTimer?.cancel();
    _startTimer?.cancel();
    for (final s in _ss) {
      s.cancel();
    }
    _p.dispose();
    super.dispose();
  }

  // ───────── UI ─────────
  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Widget _safe(Widget c) => widget.isFullscreen ? SafeArea(child: c) : c;

  Widget _icon(IconData i, VoidCallback onTap, {Color color = Colors.white}) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(i, color: color, size: 22),
      ),
    );
  }

  Widget _topBar() {
    final hasTracks = _hasRealAudio ||
        _sTracks.isNotEmpty ||
        widget.source.subtitles.isNotEmpty;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Color(0x00000000)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
      child: _safe(Row(children: [
        _icon(Icons.arrow_back_ios_new_rounded, widget.onBack),
        Expanded(
          child: Text(widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
        ),
        ...widget.topActions,
        if (hasTracks)
          _icon(Icons.closed_caption_rounded, _openSettings,
              color:
              (_sCur != null && _sCur!.id != 'no') ? _neon : Colors.white),
        _icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            _toggleMute,
            color: _muted ? _neon : Colors.white),
        _icon(Icons.settings_rounded, _openSettings),
      ])),
    );
  }

  Widget _center() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _icon(Icons.replay_10_rounded, () => _seekBy(-10)),
        const SizedBox(width: 18),
        if (!_buffering && !_loading)
          GestureDetector(
            onTap: _togglePlay,
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black54,
                border: Border.all(color: _neon.withOpacity(0.8), width: 1.5),
              ),
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          )
        else
          const SizedBox(width: 58, height: 58),
        const SizedBox(width: 18),
        _icon(Icons.forward_10_rounded, () => _seekBy(10)),
      ],
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xCC000000), Color(0x00000000)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 14, 4, 4),
      child: _safe(ValueListenableBuilder<Duration>(
        valueListenable: _pos,
        builder: (_, pos, __) => ValueListenableBuilder<Duration>(
          valueListenable: _dur,
          builder: (_, dur, __) {
            final maxMs =
            dur.inMilliseconds <= 0 ? 1.0 : dur.inMilliseconds.toDouble();
            final curMs =
            (_dragging ? _dragValue : pos.inMilliseconds.toDouble())
                .clamp(0.0, maxMs)
                .toDouble();
            return Row(children: [
              Text(_fmt(Duration(milliseconds: curMs.round())),
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 14),
                    activeTrackColor: _neon,
                    inactiveTrackColor: Colors.white24,
                    thumbColor: _neon,
                  ),
                  child: Slider(
                    value: curMs,
                    min: 0,
                    max: maxMs,
                    onChangeStart: (_) => setState(() => _dragging = true),
                    onChanged: (x) => setState(() => _dragValue = x),
                    onChangeEnd: (x) async {
                      await _p.seek(Duration(milliseconds: x.round()));
                      if (mounted) setState(() => _dragging = false);
                      _kickHide();
                    },
                  ),
                ),
              ),
              Text(_fmt(dur),
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              if (widget.isFullscreen && widget.onFlipRotation != null)
                _icon(Icons.screen_rotation_rounded, widget.onFlipRotation!),
              _icon(Icons.aspect_ratio_rounded, _cycleFit),
              _icon(
                widget.isFullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                widget.onToggleFullscreen,
              ),
            ]);
          },
        ),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: LayoutBuilder(builder: (context, box) {
        _box = '${box.maxWidth.toInt()}x${box.maxHeight.toInt()}';
        return Stack(
          fit: StackFit.expand,
          children: [
            Video(
              // Rotate/fullscreen par naya Video widget (naya texture), taaki kali screen na aaye
              key: ValueKey('nox_video_${widget.isFullscreen}'),
              controller: _vc,
              controls: NoVideoControls,
              fit: _boxFit,
              subtitleViewConfiguration: SubtitleViewConfiguration(
                style: TextStyle(
                  fontSize: (widget.isFullscreen ? 26 : 15) * _subScale,
                  color: Colors.white,
                  backgroundColor: const Color(0xAA000000),
                ),
                padding: EdgeInsets.fromLTRB(16, 16, 16, _controls ? 56 : 16),
              ),
            ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                onDoubleTapDown: (d) => _lastTap = d.localPosition,
                onDoubleTap: _onDoubleTap,
              ),
            ),
            if (_kShowTiming && _timing != null)
              Positioned(
                left: 12,
                bottom: 56,
                child: IgnorePointer(
                  child: Text('$_box${widget.rotated ? ' (rotated)' : ''} | ${_timing!}',
                      style: const TextStyle(
                          color: Colors.yellowAccent, fontSize: 11)),
                ),
              ),
            if (_loading || _buffering)
              const Center(
                child: CircularProgressIndicator(color: _neon, strokeWidth: 2.5),
              ),
            if (_flashText != null)
              Positioned(
                top: 64,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(_flashText!,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13)),
                    ),
                  ),
                ),
              ),
            if (_controls) ...[
              Positioned(top: 0, left: 0, right: 0, child: _topBar()),
              Center(child: _center()),
              Positioned(bottom: 0, left: 0, right: 0, child: _bottomBar()),
            ],
          ],
        );
      }),
    );
  }
}