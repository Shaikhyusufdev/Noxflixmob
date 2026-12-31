import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/short_film.dart';
import '../services/download_service.dart';
import '../theme/app_theme.dart';
import 'player_screen.dart';

class DownloadsScreen extends StatefulWidget {
  /// Optional hook. If given, it is called instead of the built-in offline player.
  final void Function(DownloadItem item)? onPlay;

  const DownloadsScreen({super.key, this.onPlay});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  @override
  void initState() {
    super.initState();
    DownloadService.I.init();
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _confirmDelete(DownloadItem it) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        title: const Text('Delete download?',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Text(it.title,
            style: const TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok == true) await DownloadService.I.remove(it.id);
  }

  Future<void> _retry(DownloadItem it) async {
    final err = await DownloadService.I.retry(it.id);
    if (err != null && mounted) _snack(err);
  }

  void _play(DownloadItem it) {
    if (widget.onPlay != null) {
      widget.onPlay!(it);
      return;
    }
    if (it.filePath.isEmpty || !File(it.filePath).existsSync()) {
      _snack('File not found. Please download it again.');
      return;
    }
    // Play the downloaded file with the same player (no internet needed)
    final film = ShortFilm(
      id: it.id,
      title: it.title,
      description: '',
      okRuVideoId: it.okId,
      thumbnailUrl: it.thumb,
      bannerUrl: it.thumb,
      creator: it.subtitle,
      duration: '',
      category: '',
      rating: 0,
      year: '',
    );
    debugPrint('DL play offline: ${it.filePath}');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(film: film, offlinePath: it.filePath),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        title: const Text('Downloads',
            style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800)),
      ),
      body: ValueListenableBuilder<List<DownloadItem>>(
        valueListenable: DownloadService.I.items,
        builder: (context, list, _) {
          if (list.isEmpty) return _empty();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline_rounded,
                        size: 14, color: AppTheme.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Only visible inside this app • ${fmtBytes(DownloadService.I.usedBytes)} used',
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _tile(list[i]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _empty() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.download_for_offline_rounded,
                size: 64, color: AppTheme.textMuted),
            SizedBox(height: 12),
            Text('No downloads yet',
                style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
            SizedBox(height: 6),
            Text(
              'Tap the download icon while watching a video\nto save it here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(DownloadItem it) {
    final done = it.state == DlState.done;
    final failed = it.state == DlState.failed;
    final paused = it.state == DlState.paused;
    final pct = (it.progress * 100).round();

    String status;
    if (done) {
      status = '${it.qualityLabel} • ${fmtBytes(it.totalBytes)}';
    } else if (failed) {
      status = 'Failed';
    } else if (paused) {
      status = 'Paused • $pct%';
    } else if (it.state == DlState.queued) {
      status = 'Waiting...';
    } else {
      status =
      'Downloading • $pct%${it.totalBytes > 0 ? ' of ${fmtBytes(it.totalBytes)}' : ''}';
    }

    Widget action;
    if (done) {
      action = IconButton(
        icon: const Icon(Icons.play_circle_fill_rounded,
            color: AppTheme.primaryNeon, size: 30),
        onPressed: () => _play(it),
      );
    } else if (failed) {
      action = IconButton(
        icon: const Icon(Icons.refresh_rounded, color: Colors.orangeAccent),
        onPressed: () => _retry(it),
      );
    } else if (paused) {
      action = IconButton(
        icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
        onPressed: () => DownloadService.I.resume(it.id),
      );
    } else {
      action = IconButton(
        icon: const Icon(Icons.pause_rounded, color: Colors.white),
        onPressed: () => DownloadService.I.pause(it.id),
      );
    }

    return GestureDetector(
      onTap: done ? () => _play(it) : null,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.surfaceDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 96,
                height: 54,
                child: it.thumb.isNotEmpty
                    ? CachedNetworkImage(
                  imageUrl: it.thumb,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) =>
                      Container(color: Colors.black26),
                )
                    : Container(color: Colors.black26),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(it.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                  if (it.subtitle.isNotEmpty)
                    Text(it.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 11)),
                  const SizedBox(height: 4),
                  Text(status,
                      style: TextStyle(
                          color: failed
                              ? Colors.redAccent
                              : AppTheme.textSecondary,
                          fontSize: 12)),
                  if (!done && !failed) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: it.progress > 0 ? it.progress : null,
                        minHeight: 4,
                        color: AppTheme.primaryNeon,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            action,
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: Colors.white54, size: 22),
              onPressed: () => _confirmDelete(it),
            ),
          ],
        ),
      ),
    );
  }
}