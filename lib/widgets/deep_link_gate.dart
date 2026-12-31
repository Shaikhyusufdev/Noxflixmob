import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../screens/film_details_screen.dart';
import '../services/api_service.dart';

/// "Share for App" link (noxflix://video/<id>) aane par us film ki details screen kholta hai.
/// Splash ke baad MainShell ke saath hi banta hai, isliye splash ke beech me kuch nahi todta.
class DeepLinkGate extends StatefulWidget {
  final Widget child;
  const DeepLinkGate({super.key, required this.child});

  @override
  State<DeepLinkGate> createState() => _DeepLinkGateState();
}

class _DeepLinkGateState extends State<DeepLinkGate> {
  final AppLinks _links = AppLinks();
  StreamSubscription<Uri>? _sub;
  String? _lastId;
  DateTime? _lastAt;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final first = await _links.getInitialLink();
      if (first != null) _handle(first);
    } catch (e) {
      debugPrint('DEEPLINK initial error: $e');
    }
    if (!mounted) return;
    _sub = _links.uriLinkStream.listen(
      _handle,
      onError: (e) => debugPrint('DEEPLINK stream error: $e'),
    );
  }

  Future<void> _handle(Uri uri) async {
    debugPrint('DEEPLINK aaya: $uri');
    if (uri.scheme != 'noxflix' || uri.host != 'video') return;
    final id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
    if (id.isEmpty) return;

    // Kuch versions me same link do baar aata hai, to 3 sec ke andar dobara mat kholo
    final now = DateTime.now();
    if (_lastId == id &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(seconds: 3)) {
      return;
    }
    _lastId = id;
    _lastAt = now;

    final films = await ApiService.getFilms();
    ShortFilm? film;
    for (final f in films) {
      if ('${f.id}' == id) {
        film = f;
        break;
      }
    }
    if (!mounted) return;
    if (film == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ye video nahi mili')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => FilmDetailsScreen(film: film!)),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}