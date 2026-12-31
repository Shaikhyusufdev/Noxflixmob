import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../theme/app_theme.dart';

/// Apni website ka link player ki tarah kholta hai. Portrait + landscape dono.
class PromoPlayerScreen extends StatefulWidget {
  final String url;
  final String title;
  const PromoPlayerScreen({super.key, required this.url, this.title = ''});
  @override
  State<PromoPlayerScreen> createState() => _PromoPlayerScreenState();
}

class _PromoPlayerScreenState extends State<PromoPlayerScreen> {
  late final WebViewController _ctrl;
  final GlobalKey _wvKey = GlobalKey();
  bool _inFs = false;
  void Function()? _exitFs;

  @override
  void initState() {
    super.initState();
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadRequest(Uri.parse(widget.url));
    final p = _ctrl.platform;
    if (p is AndroidWebViewController) {
      p.setMediaPlaybackRequiresUserGesture(false);
      p.setCustomWidgetCallbacks(
        onShowCustomWidget: (Widget w, void Function() onHidden) {
          if (!mounted || _inFs) return;
          _inFs = true;
          _exitFs = onHidden;
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
          Navigator.of(context).push(PageRouteBuilder(
            opaque: true,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => PopScope(
              onPopInvokedWithResult: (didPop, _) {
                if (didPop && _inFs) {
                  _inFs = false;
                  _exitFs?.call();
                  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
                }
              },
              child: Scaffold(backgroundColor: Colors.black, body: SizedBox.expand(child: w)),
            ),
          ));
        },
        onHideCustomWidget: () {
          final was = _inFs;
          _inFs = false;
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
          if (was && mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
        },
      );
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final land = MediaQuery.of(context).orientation == Orientation.landscape;
    final web = WebViewWidget(key: _wvKey, controller: _ctrl);

    if (land) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          SizedBox.expand(child: web),
          SafeArea(
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: Colors.black38),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 46,
            child: Row(children: [
              IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
              Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
              IconButton(icon: const Icon(Icons.refresh, color: Colors.white70, size: 20), onPressed: () => _ctrl.reload()),
            ]),
          ),
          Expanded(child: web),
        ]),
      ),
    );
  }
}