import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'screens/main_shell.dart';
import 'widgets/deep_link_gate.dart';
import 'package:media_kit/media_kit.dart';
import 'services/download_service.dart';
import 'services/push_service.dart'; // NEW
import 'services/app_cache.dart';
import '../ani/ani_home_screen.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set system UI navigation bar & status bar colors for dark glass theme
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) => debugPrint('FLUTTERERR ${d.exceptionAsString()}\n${d.stack}');
  MediaKit.ensureInitialized();
  ResolveCache.watchNetwork();

  try {
    await DownloadService.I.init();
  } catch (e) {
    debugPrint('DL init error: $e');
  }

  PushService.init(); // NEW (await mat lagana, startup slow nahi hoga)

  runApp(const NoxFlixApp());
}

class NoxFlixApp extends StatelessWidget {
  const NoxFlixApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NoxFlix Short Films OTT',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      // Pehle intro animation, phir MainShell (bottom bar wali main screen)
      // DeepLinkGate: "Share for App" link se aane par seedha us film par le jata hai
      home: const SplashScreen(next: DeepLinkGate(child: MainShell())),
    );
  }
}