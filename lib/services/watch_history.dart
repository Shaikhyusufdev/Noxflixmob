import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Is device par user ne jo videos chalayi, unki list (latest pehle).
/// Har device/user ki apni alag hoti hai, naye user ki khaali.
class WatchHistory {
  static const _key = 'watch_history_ids';
  static const _max = 20;

  /// Home screen is ko sunta hai, list badalte hi row update ho jati hai.
  static final ValueNotifier<List<String>> notifier =
  ValueNotifier<List<String>>([]);

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    notifier.value = p.getStringList(_key) ?? [];
  }

  /// Video chalte hi call karo. Pehle se ho to sabse aage aa jati hai.
  static Future<void> add(String id) async {
    if (id.trim().isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final list = List<String>.from(p.getStringList(_key) ?? []);
    list.remove(id);
    list.insert(0, id);
    if (list.length > _max) list.removeRange(_max, list.length);
    await p.setStringList(_key, list);
    notifier.value = list;
  }

  static Future<void> remove(String id) async {
    final p = await SharedPreferences.getInstance();
    final list = List<String>.from(p.getStringList(_key) ?? []);
    list.remove(id);
    await p.setStringList(_key, list);
    notifier.value = list;
  }

  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
    notifier.value = [];
  }
}