import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Internet check: radio status + asli DNS lookup.
/// (Sirf connectivity_plus par bharosa nahi, wo Wi-Fi connected par bhi "online" bol sakta hai.)
class NetService {
  /// Turant (ms me) pata chalta hai ki phone ka network band hai ya nahi.
  static Future<bool> radioOffline() async {
    try {
      final r = await Connectivity().checkConnectivity();
      return r.contains(ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  /// Asli internet hai ya nahi.
  static Future<bool> hasInternet() async {
    if (await radioOffline()) return false;
    for (final host in const ['apknox.online', 'google.com']) {
      try {
        final res = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 4));
        if (res.isNotEmpty && res.first.rawAddress.isNotEmpty) return true;
      } catch (_) {}
    }
    return false;
  }

  /// Network badalte hi event aata hai (iske baad hasInternet() se confirm karo).
  static Stream<List<ConnectivityResult>> get changes =>
      Connectivity().onConnectivityChanged;
}