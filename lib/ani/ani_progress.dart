import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Continue Watching: kaunsa ANI title, kaunsa season/episode (phone me save)
class AniProgress {
  final int id, season, episode, at;
  AniProgress({required this.id, required this.season, required this.episode, required this.at});

  static const _k = 'ani_continue';

  static Future<List<AniProgress>> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw == null) return [];
      return [
        for (final e in (jsonDecode(raw) as List))
          AniProgress(
            id: (e['id'] as num).toInt(),
            season: (e['s'] as num).toInt(),
            episode: (e['e'] as num).toInt(),
            at: (e['t'] as num).toInt(),
          )
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(int id, int season, int episode) async {
    try {
      final l = await load();
      l.removeWhere((x) => x.id == id);
      l.insert(0, AniProgress(id: id, season: season, episode: episode, at: DateTime.now().millisecondsSinceEpoch));
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _k,
        jsonEncode([for (final x in l.take(12)) {'id': x.id, 's': x.season, 'e': x.episode, 't': x.at}]),
      );
    } catch (_) {}
  }

  static Future<void> remove(int id) async {
    final l = await load();
    l.removeWhere((x) => x.id == id);
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _k,
      jsonEncode([for (final x in l) {'id': x.id, 's': x.season, 'e': x.episode, 't': x.at}]),
    );
  }
}