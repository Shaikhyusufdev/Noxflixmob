import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/short_film.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Film / episode ke neeche ek "Share" button.
/// Dabane par popup khulta hai:
///   Share for App     -> link dabane par NoxFlix app us video par khulta hai
///   Share for Website -> link browser me watch.php page kholta hai
class ShareBar extends StatelessWidget {
  final ShortFilm film;

  const ShareBar({super.key, required this.film});

  static const String _base = 'https://apknox.online/noxflixmob/watch.php';

  String get _id => Uri.encodeComponent('${film.id}');

  /// Website link (browser me khulta hai)
  String get _link => '$_base?id=$_id&i=1';

  /// App link (watch.php app kholne ki koshish karta hai, app na ho to page dikhta hai)
  String get _appLink => '$_base?id=$_id&open=app&i=1';

  String get _name {
    final s = film.seriesName;
    if (film.type != 'film' && s != null && s.isNotEmpty) {
      return '$s - ${film.title}';
    }
    return film.title;
  }

  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(milliseconds: 1400),
      ));
  }

  Future<void> _copy(BuildContext context, String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) _toast(context, 'Link copy ho gaya');
  }

  Future<void> _share(BuildContext context, String link,
      {bool forApp = false}) async {
    final text = forApp
        ? '🎬 $_name\nNoxFlix app me dekho 👇\n$link'
        : '🎬 $_name\nNoxFlix pe dekho 👇\n$link';
    ApiService.track('share', title: film.title);
    try {
      await SharePlus.instance.share(ShareParams(text: text, subject: _name));
    } catch (_) {
      // Share sheet na khule to link copy kar do
      await Clipboard.setData(ClipboardData(text: link));
      if (context.mounted) {
        _toast(context, 'Share nahi ho paya, link copy ho gaya');
      }
    }
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: Colors.white.withValues(alpha: 0.06),
          border:
          Border.all(color: AppTheme.primaryNeon.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppTheme.primaryNeon, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Popup ki ek row: title + hint + [Share] [Copy link]
  Widget _section({
    required IconData icon,
    required String title,
    required String hint,
    required VoidCallback onShare,
    required VoidCallback onCopy,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppTheme.primaryNeon, size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          hint,
          style: const TextStyle(color: Colors.white54, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _pill(Icons.share_rounded, 'Share', onShare),
            _pill(Icons.link_rounded, 'Copy link', onCopy),
          ],
        ),
      ],
    );
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),

              // Row 1: App
              _section(
                icon: Icons.smartphone_rounded,
                title: 'Share for App',
                hint: 'Link dabane par NoxFlix app is video par khulega',
                onShare: () {
                  Navigator.of(sheetCtx).pop();
                  _share(context, _appLink, forApp: true);
                },
                onCopy: () {
                  Navigator.of(sheetCtx).pop();
                  _copy(context, _appLink);
                },
              ),

              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(height: 1, color: Colors.white12),
              ),

              // Row 2: Website
              _section(
                icon: Icons.language_rounded,
                title: 'Share for Website',
                hint: 'Link browser me video page kholega',
                onShare: () {
                  Navigator.of(sheetCtx).pop();
                  _share(context, _link);
                },
                onCopy: () {
                  Navigator.of(sheetCtx).pop();
                  _copy(context, _link);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _pill(Icons.share_rounded, 'Share', () => _openSheet(context)),
      ],
    );
  }
}