import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// "No internet connection" page.
/// compact = true: chhoti jagah (player ke video area) ke liye.
class NoInternetView extends StatelessWidget {
  final VoidCallback onRetry;
  final bool busy;
  final bool compact;

  const NoInternetView({
    super.key,
    required this.onRetry,
    this.busy = false,
    this.compact = false,
  });

  Future<void> _openSettings() async {
    try {
      await AppSettings.openAppSettingsPanel(
          AppSettingsPanelType.internetConnectivity);
    } catch (_) {
      try {
        await AppSettings.openAppSettings(type: AppSettingsType.wifi);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final iconSize = compact ? 36.0 : 72.0;
    final titleSize = compact ? 15.0 : 20.0;
    final textSize = compact ? 12.0 : 14.0;

    return ColoredBox(
      color: compact ? Colors.black : AppTheme.background,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 12 : 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded,
                  size: iconSize, color: Colors.white54),
              SizedBox(height: compact ? 6 : 18),
              Text(
                'No internet connection',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: titleSize,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: compact ? 4 : 8),
              Text(
                'Check your Wi-Fi or mobile data and try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: textSize),
              ),
              SizedBox(height: compact ? 12 : 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openSettings,
                    icon: const Icon(Icons.settings_rounded, size: 18),
                    label: const Text('Turn on internet'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white38),
                      visualDensity:
                      compact ? VisualDensity.compact : VisualDensity.standard,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: busy ? null : onRetry,
                    icon: busy
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.black),
                    )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try again'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryNeon,
                      foregroundColor: Colors.black,
                      visualDensity:
                      compact ? VisualDensity.compact : VisualDensity.standard,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}