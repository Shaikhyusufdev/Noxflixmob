import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';

/// Categories page: har category ka naam (upar) + uska bada poster (neeche).
/// Kisi bhi category par tap karte hi category ka naam Home ko wapas jata hai
/// (Navigator.pop), aur Home wahi category ka filter laga deta hai.
class CategoriesScreen extends StatelessWidget {
  /// Category ke naam (admin ke order me, 'All' ke bina)
  final List<String> categories;

  /// Home ka apna _filmsIn, taaki category ka matlab Home jaisa hi rahe
  final List<ShortFilm> Function(String category) filmsIn;

  /// Admin se upload kiye category posters: category naam (lowercase) -> image URL.
  /// Abhi khaali hai. Admin side jodne par yahan data aayega.
  /// Khaali ho to us category ki pehli film ka banner dikhta hai.
  final Map<String, String> posters;

  const CategoriesScreen({
    super.key,
    required this.categories,
    required this.filmsIn,
    this.posters = const {},
  });

  String? _posterFor(String cat, List<ShortFilm> list) {
    final own = posters[cat.toLowerCase()];
    if (own != null && own.trim().isNotEmpty) return own.trim();
    for (final f in list) {
      if (f.bannerUrl.trim().isNotEmpty) return f.bannerUrl.trim();
    }
    for (final f in list) {
      if (f.thumbnailUrl.trim().isNotEmpty) return f.thumbnailUrl.trim();
    }
    return null;
  }

  Widget _placeholder() {
    return Container(
      color: AppTheme.surfaceDark,
      child: const Center(
        child: Icon(Icons.collections_rounded,
            color: AppTheme.textMuted, size: 40),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Jis category me kuch hai wahi dikhao (Home ki rows ki tarah)
    final items = <MapEntry<String, List<ShortFilm>>>[];
    for (final c in categories) {
      final list = filmsIn(c);
      if (list.isNotEmpty) items.add(MapEntry(c, list));
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Categories',
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: items.isEmpty
          ? const Center(
        child: Text(
          'No categories yet',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
        ),
      )
          : ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final cat = items[i].key;
          final list = items[i].value;
          final poster = _posterFor(cat, list);

          return Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(cat),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Naam wala box
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            cat,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        Text(
                          '${list.length}',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: AppTheme.primaryNeon,
                          size: 12,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Bada poster
                  AspectRatio(
                    aspectRatio: 1.45,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (poster == null)
                            _placeholder()
                          else
                            CachedNetworkImage(
                              imageUrl: poster,
                              fit: BoxFit.cover,
                              placeholder: (context, url) =>
                                  Container(color: AppTheme.surfaceDark),
                              errorWidget: (context, url, error) =>
                                  _placeholder(),
                            ),
                          // halka neeche ka gradient
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.45),
                                ],
                                begin: Alignment.center,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}