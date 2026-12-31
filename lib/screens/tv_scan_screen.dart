import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/tv_link_service.dart';
import '../theme/app_theme.dart';
import 'tv_remote_screen.dart';

/// TV par dikhne wala QR scan karke pair karne ki screen.
/// QR format: "noxtv:<sessionId>" (ya "noxflix://pair?s=<id>")
class TvScanScreen extends StatefulWidget {
  const TvScanScreen({super.key});

  @override
  State<TvScanScreen> createState() => _TvScanScreenState();
}

class _TvScanScreenState extends State<TvScanScreen>
    with SingleTickerProviderStateMixin {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  late final AnimationController _line = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  bool _torchOn = false;
  bool _handled = false;
  String? _error;
  String? _sessionId; // scan hone ke baad yahan aata hai

  @override
  void initState() {
    super.initState();
    _resume();
  }

  /// Pehle se connected TV zinda ho to seedha remote kholo
  Future<void> _resume() async {
    await TvLinkService.load();
    if (TvLinkService.sid != null && await TvLinkService.alive()) {
      if (!mounted) return;
      _handled = true;
      _openRemote();
    }
  }

  void _openRemote() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const TvRemoteScreen()),
    );
  }

  void _showError(String msg) {
    setState(() => _error = msg);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _line.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handled) return;
    if (capture.barcodes.isEmpty) return;
    final raw = capture.barcodes.first.rawValue;
    if (raw == null) return;

    final id = TvLinkService.parse(raw);
    if (id == null) {
      _showError('Ye Nox TV ka QR nahi hai.\nTV par dikhne wala QR scan karo.');
      return;
    }

    _handled = true;
    await _controller.stop();
    if (!mounted) return;
    setState(() => _sessionId = id);

    final err = await TvLinkService.pair(id);
    if (!mounted) return;
    if (err == null) {
      _openRemote();
    } else {
      setState(() => _sessionId = null);
      _showError(err);
      _handled = false;
      await _controller.start();
    }
  }

  Future<void> _toggleTorch() async {
    await _controller.toggleTorch();
    if (mounted) setState(() => _torchOn = !_torchOn);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, _) {
          final screen = MediaQuery.sizeOf(context);
          final side = (screen.width * 0.7).clamp(200.0, 300.0);
          final window = Rect.fromCenter(
            center: Offset(screen.width / 2, screen.height * 0.42),
            width: side,
            height: side,
          );

          return Stack(
            children: [
              // Camera
              SizedBox(
                width: screen.width,
                height: screen.height,
                child: MobileScanner(
                  controller: _controller,
                  fit: BoxFit.cover,
                  onDetect: _onDetect,
                ),
              ),

              // Dark overlay + corners
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _ScanOverlayPainter(
                      window: window,
                      color: AppTheme.primaryNeon,
                    ),
                  ),
                ),
              ),

              // Scanning line
              if (_sessionId == null)
                AnimatedBuilder(
                  animation: _line,
                  builder: (context, _) {
                    final y = window.top + 14 + (window.height - 28) * _line.value;
                    return Positioned(
                      left: window.left + 16,
                      width: window.width - 32,
                      top: y,
                      child: Container(
                        height: 2.5,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNeon,
                          borderRadius: BorderRadius.circular(2),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryNeon.withValues(alpha: 0.7),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

              // Top bar
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const Expanded(
                        child: Text(
                          'Connect with TV',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                          color: _torchOn ? AppTheme.primaryNeon : Colors.white,
                        ),
                        onPressed: _toggleTorch,
                      ),
                    ],
                  ),
                ),
              ),

              // Hint / error text
              Positioned(
                left: 24,
                right: 24,
                top: window.bottom + 28,
                child: Column(
                  children: [
                    const Icon(Icons.tv_rounded, color: Colors.white70, size: 28),
                    const SizedBox(height: 10),
                    Text(
                      _error ?? 'TV par dikh rahe QR code ko\nis frame ke andar rakho',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _error == null ? Colors.white70 : Colors.redAccent,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              // Scan ho gaya, connect ho raha hai
              if (_sessionId != null)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.88),
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.primaryNeon.withValues(alpha: 0.15),
                            border: Border.all(color: AppTheme.primaryNeon, width: 2),
                          ),
                          child: const SizedBox(
                            width: 56,
                            height: 56,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'TV se connect ho raha hai...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Session: $_sessionId',
                          style: const TextStyle(color: Colors.white54, fontSize: 13),
                        ),
                        const SizedBox(height: 28),
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                            child: Text('Cancel'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ScanOverlayPainter extends CustomPainter {
  final Rect window;
  final Color color;
  const _ScanOverlayPainter({required this.window, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 24.0;
    const len = 38.0;

    // Andhera, beech mein cutout
    final bg = Path()..addRect(Offset.zero & size);
    final hole = Path()
      ..addRRect(RRect.fromRectAndRadius(window, const Radius.circular(radius)));
    canvas.drawPath(
      Path.combine(PathOperation.difference, bg, hole),
      Paint()..color = Colors.black.withValues(alpha: 0.65),
    );

    // Chaaron corners
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final l = window.left, t = window.top, r = window.right, b = window.bottom;
    const rad = Radius.circular(radius);

    canvas.drawPath(
        Path()
          ..moveTo(l, t + len)
          ..lineTo(l, t + radius)
          ..arcToPoint(Offset(l + radius, t), radius: rad)
          ..lineTo(l + len, t),
        p);
    canvas.drawPath(
        Path()
          ..moveTo(r - len, t)
          ..lineTo(r - radius, t)
          ..arcToPoint(Offset(r, t + radius), radius: rad)
          ..lineTo(r, t + len),
        p);
    canvas.drawPath(
        Path()
          ..moveTo(r, b - len)
          ..lineTo(r, b - radius)
          ..arcToPoint(Offset(r - radius, b), radius: rad)
          ..lineTo(r - len, b),
        p);
    canvas.drawPath(
        Path()
          ..moveTo(l + len, b)
          ..lineTo(l + radius, b)
          ..arcToPoint(Offset(l, b - radius), radius: rad)
          ..lineTo(l, b - len),
        p);
  }

  @override
  bool shouldRepaint(covariant _ScanOverlayPainter old) =>
      old.window != window || old.color != color;
}