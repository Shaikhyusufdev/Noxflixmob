import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../theme/app_theme.dart';
import 'ani_api.dart';

/// ANI title -> app ka ShortFilm, taaki home wale widgets (hero, row, card) chal sakein.
/// ⚠️ Agar yaha red error aaye (koi required field missing), to models/short_film.dart bhej do.
ShortFilm aniToFilm(AniMedia m, {String? okId, String? id, String? title, int? season, int? episode}) {
  return ShortFilm(
    id: id ?? 'ani_${m.id}',
    title: title ?? m.title,
    description: m.overview ?? '',
    okRuVideoId: okId ?? '',
    thumbnailUrl: m.poster ?? '',
    bannerUrl: m.backdrop ?? m.poster ?? '',
    creator: 'ANI',
    duration: m.isTv ? '${m.episodes ?? ''} episodes' : 'Movie',
    category: m.isTv ? 'TV Series' : 'Movies',
    rating: 0,
    year: m.year ?? '',
    seriesId: m.isTv ? 'ani_${m.id}' : null,
    seriesName: m.isTv ? m.title : null,
    type: m.isTv ? 'series' : 'film',

    season: season != null ? '$season' : null,
    episode: episode,
  );
}
Widget aniSectionTitle(String t) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  child: Row(children: [
    Container(width: 4, height: 18, decoration: BoxDecoration(color: AppTheme.primaryNeon, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 8),
    Text(t, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
  ]),
);

/// Server chunne ka bottom-sheet popup (har server ka alag bordered card)
Future<AniServer?> aniPickServer(BuildContext context, List<AniServer> servers, {AniServer? current}) {
  return showModalBottomSheet<AniServer>(
    context: context,
    backgroundColor: AppTheme.surfaceDark,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 10),
        Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 12),
        const Text('Select Server', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
            itemCount: servers.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final s = servers[i];
              final sel = s.id == current?.id;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.pop(ctx, s),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: sel ? AppTheme.primaryNeon.withValues(alpha: 0.14) : AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: sel ? AppTheme.primaryNeon : Colors.white.withValues(alpha: 0.16),
                        width: sel ? 1.4 : 1,
                      ),
                    ),
                    child: Row(children: [
                      Icon(Icons.dns_rounded, color: sel ? AppTheme.primaryNeon : Colors.white70, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.name,
                          style: TextStyle(
                            color: sel ? AppTheme.primaryNeon : Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      Icon(
                        sel ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                        color: sel ? AppTheme.primaryNeon : Colors.white38,
                        size: 20,
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    ),
  );
}

/// Season chunne ka scrollable popup
Future<int?> aniPickSeason(BuildContext context, int total, int current) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surfaceDark,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) {
      final h = MediaQuery.of(ctx).size.height * 0.55;
      return SafeArea(
        child: SizedBox(
          height: h,
          child: Column(children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 14),
            const Text('Select Season', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                itemCount: total,
                itemBuilder: (_, i) {
                  final n = i + 1;
                  final on = n == current;
                  return ListTile(
                    title: Text('Season $n', style: TextStyle(color: on ? AppTheme.primaryNeon : Colors.white, fontWeight: on ? FontWeight.w800 : FontWeight.w500)),
                    trailing: on ? Icon(Icons.check, color: AppTheme.primaryNeon) : null,
                    onTap: () => Navigator.pop(ctx, n),
                  );
                },
              ),
            ),
          ]),
        ),
      );
    },
  );
}