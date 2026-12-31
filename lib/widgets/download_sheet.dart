import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../services/download_service.dart';
import '../theme/app_theme.dart';

void _toast(BuildContext c, String m) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
}

/// Quality popup (bottom sheet). Download starts as soon as a quality is picked.
/// The ad has already played before the player opens, so no second ad here.
Future<void> showDownloadSheet(BuildContext context, ShortFilm film) async {
  final dl = DownloadService.I;
  await dl.init();
  if (!context.mounted) return;

  final cur = dl.byId('${film.id}');
  if (cur != null && cur.state != DlState.failed) {
    _toast(
      context,
      cur.state == DlState.done
          ? 'Already downloaded'
          : 'Download in progress. Check the Downloads tab.',
    );
    return;
  }

  // Start fetching qualities + sizes as soon as the sheet opens
  final future = dl.options(film.okRuVideoId).catchError((_) => <DlOption>[]);

  final pick = await showModalBottomSheet<DlOption>(
    context: context,
    backgroundColor: AppTheme.surfaceDark,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Text(
                'Download quality',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                film.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppTheme.textMuted, fontSize: 12),
              ),
            ),
            FutureBuilder<List<DlOption>>(
              future: future,
              builder: (_, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppTheme.primaryNeon,
                        ),
                      ),
                    ),
                  );
                }
                final opts = snap.data ?? const <DlOption>[];
                if (opts.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Text(
                      'Download is not available for this video right now.',
                      style: TextStyle(
                          color: AppTheme.textSecondary, fontSize: 14),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final o in opts)
                      ListTile(
                        leading: const Icon(Icons.download_rounded,
                            color: AppTheme.primaryNeon),
                        title: Text(
                          o.label,
                          style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w600),
                        ),
                        trailing: Text(
                          o.bytes != null ? fmtBytes(o.bytes!) : '',
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 13),
                        ),
                        onTap: () => Navigator.pop(ctx, o),
                      ),
                    const SizedBox(height: 8),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );

  if (pick == null || !context.mounted) return;
  await dl.start(film, pick);
  if (context.mounted) {
    _toast(context, 'Download started • Check the Downloads tab');
  }
}

/// Download icon for the player. It changes by itself:
/// download -> progress ring -> done tick -> retry.
class DownloadButton extends StatelessWidget {
  final ShortFilm film;
  final double size;
  final Color color;

  const DownloadButton({
    super.key,
    required this.film,
    this.size = 24,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<DownloadItem>>(
      valueListenable: DownloadService.I.items,
      builder: (context, list, _) {
        DownloadItem? it;
        for (final e in list) {
          if (e.id == '${film.id}') it = e;
        }

        Widget icon;
        if (it == null) {
          icon = Icon(Icons.download_rounded, color: color, size: size);
        } else if (it.state == DlState.done) {
          icon = Icon(Icons.download_done_rounded,
              color: AppTheme.primaryNeon, size: size);
        } else if (it.state == DlState.failed) {
          icon = Icon(Icons.refresh_rounded,
              color: Colors.orangeAccent, size: size);
        } else {
          icon = SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: it.progress > 0 ? it.progress : null,
                  strokeWidth: 2.5,
                  color: AppTheme.primaryNeon,
                  backgroundColor: Colors.white24,
                ),
                Icon(Icons.arrow_downward_rounded,
                    color: color, size: size * 0.5),
              ],
            ),
          );
        }

        return IconButton(
          tooltip: 'Download',
          icon: icon,
          onPressed: () => showDownloadSheet(context, film),
        );
      },
    );
  }
}