import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';

class TelegramJoinDialog extends StatelessWidget {
  final String telegramUrl;
  final VoidCallback onDismissed;

  const TelegramJoinDialog({
    super.key,
    this.telegramUrl = 'https://t.me/NOXHUB1',
    required this.onDismissed,
  });

  /// Check if user has already joined Telegram group
  static Future<bool> hasAlreadyJoined() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('has_joined_telegram') ?? false;
  }

  /// Mark user as already a member so popup never shows again
  static Future<void> markAsJoined() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_joined_telegram', true);
  }

  void _launchTelegram(BuildContext context) async {
    final Uri uri = Uri.parse(telegramUrl);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.inAppWebView);
      }
    } catch (e) {
      // Fallback
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: SingleChildScrollView(
            child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: const Color(0x99101218),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.3),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.8),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Telegram Icon Circle
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1E88E5).withValues(alpha: 0.2),
                border: Border.all(color: const Color(0xFF29B6F6), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF29B6F6).withValues(alpha: 0.4),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: const Icon(
                Icons.send_rounded,
                color: Color(0xFF29B6F6),
                size: 30,
              ),
            ),

            const SizedBox(height: 16),

            // Title
            const Text(
              'Join the NoxFlix community',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),

            const SizedBox(height: 8),

            // Subtitle
            const Text(
              'Get release updates, request titles, and reach support directly on Telegram.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 18),

            // Bullet Features List Box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: const Column(
                children: [
                  _FeatureRow(
                    icon: Icons.movie_filter_outlined,
                    title: 'New movie, series, and short film updates',
                  ),
                  SizedBox(height: 10),
                  _FeatureRow(
                    icon: Icons.add_to_photos_outlined,
                    title: 'Request titles you want added',
                  ),
                  SizedBox(height: 10),
                  _FeatureRow(
                    icon: Icons.support_agent_rounded,
                    title: 'Direct support and community feedback',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // Button 1: Join Telegram Channel
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () => _launchTelegram(context),
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                label: const Text(
                  'Join Telegram Channel',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00A0E9),
                  elevation: 6,
                  shadowColor: const Color(0xFF00A0E9).withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            const _Terms(),
            const SizedBox(height: 10),

            // Button 2: I'm already a member
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: () async {
                  await markAsJoined();
                  onDismissed();
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    "I'm already a member & agree",
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Button 3: Maybe later
            TextButton(
              onPressed: onDismissed,
              child: const Text(
                'Maybe later',
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;

  const _FeatureRow({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.primaryNeon, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _Terms extends StatefulWidget {
  const _Terms();

  @override
  State<_Terms> createState() => _TermsState();
}

class _TermsState extends State<_Terms> {
  bool _open = false;

  // Placeholder: baad me asli terms yahan
  static const _text =
      'Terms of Use: NoxFlix does not claim ownership or copyright of any movies, web series, videos, or other media shared here., '
      'All content is forwarded from third-party sources. We do not create, produce, or claim ownership of any copyrighted material. '
      'All rights belong to their respective owners and copyright holders.'
      'If you are the rightful copyright owner and have any concerns regarding content shared here, please contact us for its removal. '
      'Content can be added, changed or removed at any time.'
      'No copyright infringement is intended. '
      'services. Misuse of the app may result in blocked access. These terms '
      'may be updated, and continuing to use NoxFlix means you accept the '
      'latest version.';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          _text,
          maxLines: _open ? null : 2,
          overflow: _open ? TextOverflow.visible : TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: AppTheme.textSecondary, fontSize: 11.5, height: 1.4),
        ),
        TextButton(
          onPressed: () => setState(() => _open = !_open),
          child: Text(_open ? 'Read less' : 'Read more'),
        ),
      ],
    );
  }
}
