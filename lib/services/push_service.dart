import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Admin panel se bheji gayi notifications ke liye.
/// Har user topic "all" par subscribe hota hai.
class PushService {
  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
      final m = FirebaseMessaging.instance;
      await m.requestPermission(); // Android 13+ me permission popup
      await m.subscribeToTopic('all');
      debugPrint('PUSH subscribed to topic all');
    } catch (e) {
      // Push fail ho to bhi app normal chalni chahiye
      debugPrint('PUSH init error: $e');
    }
  }
}