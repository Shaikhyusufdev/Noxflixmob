import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// "1.0.1" > "1.0.0" ? true
bool isNewerVersion(String latest, String current) {
  List<int> p(String v) =>
      v.split('+').first.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final a = p(latest), b = p(current);
  for (var i = 0; i < 4; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

Future<void> showForceUpdate(BuildContext context,
    {required String message, required String url, required String version}) {
  const neon = Color(0xFF00E5FF);
  return showDialog(
    context: context,
    barrierDismissible: false, // bahar tap se band nahi hoga
    builder: (_) => PopScope(
      canPop: false, // back button se bhi band nahi hoga
      child: Dialog(
        backgroundColor: const Color(0xFF14141F),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: neon, width: 1.2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.system_update_rounded, color: neon, size: 54),
              const SizedBox(height: 14),
              const Text('Update Available',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('Version $version',
                  style: const TextStyle(color: neon, fontSize: 13)),
              const SizedBox(height: 12),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 14, height: 1.4)),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: neon,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24)),
                  ),
                  onPressed: () => launchUrl(Uri.parse(url),
                      mode: LaunchMode.externalApplication),
                  child: const Text('UPDATE NOW',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, letterSpacing: 1)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}