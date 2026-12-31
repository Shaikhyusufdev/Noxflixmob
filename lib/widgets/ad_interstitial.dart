import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/api_service.dart';

const String kAdUrl = 'https://apknox.online/noxflixmob/ad.html';
/// false = ads band (video seedha chalega). Wapas ads chalane ke liye true kar do.
const bool kAdsEnabled = false;
const String _adHtml = '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <style>
    html,body{margin:0;height:100%;background:#000;
      display:flex;align-items:center;justify-content:center}
  </style>
</head>
<body>
  <script>
    atOptions = {
      'key' : 'f212f47fed75dc31389bbfcdaf65ab53',
      'format' : 'iframe',
      'height' : 250,
      'width' : 300,
      'params' : {}
    };
  </script>
  <script src="https://www.highrevenueformat.com/f212f47fed75dc31389bbfcdaf65ab53/invoke.js"></script>
</body>
</html>
''';

class AdInterstitial extends StatefulWidget {
  final String adUrl;
  final int seconds;

  const AdInterstitial({super.key, required this.adUrl, this.seconds = 10});

  @override
  State<AdInterstitial> createState() => _AdInterstitialState();
}

class _AdInterstitialState extends State<AdInterstitial>
    with SingleTickerProviderStateMixin {
  static const Color _neon = Color(0xFF00E5FF); // glow ka colour

  late int _left;
  Timer? _timer;
  late final WebViewController _wc;
  late final AnimationController _pulse;
  bool _closed = false;

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    _timer?.cancel();
    Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _left = widget.seconds;
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

    // glow dhadakne wala effect
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    final adHost = Uri.parse(widget.adUrl).host;

    _wc = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(
          'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36')
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (req) {
          // ad ke iframe ko hamesha load hone do
          if (!req.isMainFrame) return NavigationDecision.navigate;
          final uri = Uri.parse(req.url);
          // user ne ad par click kiya -> external browser me kholo
          if (uri.host != adHost && uri.scheme.startsWith('http')) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onWebResourceError: (e) {
          debugPrint('AD error: ${e.description} (main: ${e.isForMainFrame})');
          // ad page hi load na ho to user ko mat atkao
          if (e.isForMainFrame == true) _close();
        },
      ))
      ..loadHtmlString(_adHtml, baseUrl: 'https://apknox.online/');

    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        ApiService.track('ad', title: 'interstitial');
        _close();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Widget _timerBadge() {
    final shown = _left < 0 ? 0 : _left;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final glow = 0.45 + (_pulse.value * 0.45); // 0.45 -> 0.90
        return Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withOpacity(0.9),
            border: Border.all(color: _neon, width: 2),
            boxShadow: [
              BoxShadow(
                color: _neon.withOpacity(glow),
                blurRadius: 12 + (_pulse.value * 14),
                spreadRadius: 2 + (_pulse.value * 3),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: CircularProgressIndicator(
                  value: (_left / widget.seconds).clamp(0.0, 1.0),
                  strokeWidth: 5,
                  color: _neon,
                  backgroundColor: Colors.white24,
                ),
              ),
              Text(
                '$shown',
                style: TextStyle(
                  color: _neon,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  shadows: [
                    Shadow(color: _neon.withOpacity(0.9), blurRadius: 12),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // timer khatam hone tak back band
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: WebViewWidget(controller: _wc)),

              // Bada glowing timer (top left)
              Positioned(top: 14, left: 14, child: _timerBadge()),

              // Neeche chhota sa message
              Positioned(
                left: 0,
                right: 0,
                bottom: 14,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _neon.withOpacity(0.6)),
                    ),
                    child: const Text(
                      'Your video will play after the ad',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ),

              // Neeche progress bar
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: ((widget.seconds - _left) / widget.seconds)
                      .clamp(0.0, 1.0),
                  minHeight: 4,
                  color: _neon,
                  backgroundColor: Colors.white12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sirf ad dikhata hai, timer khatam hote hi wapas aa jata hai
Future<void> showAd(BuildContext context) {
  return Navigator.of(context).push(PageRouteBuilder(
    opaque: true,
    transitionsBuilder: (_, a, __, child) =>
        FadeTransition(opacity: a, child: child),
    pageBuilder: (_, __, ___) => const AdInterstitial(adUrl: kAdUrl),
  ));
}

/// Ad dikhao, phir player kholo
Future<void> playWithAd(BuildContext context, Widget playerPage) async {
  /// await showAd(context); isko active kren se ads chlega
  if (kAdsEnabled) await showAd(context);
  if (!context.mounted) return;
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => playerPage));
}