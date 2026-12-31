import 'package:flutter/material.dart';

class PlatformCircles extends StatelessWidget {
  final Function(String) onPlatformSelected;

  const PlatformCircles({
    super.key,
    required this.onPlatformSelected,
  });

  @override
  Widget build(BuildContext context) {
    final platforms = [
      {
        'name': 'Prime Video',
        'color': const Color(0xFF00A8E1),
        'iconText': 'prime\nvideo',
      },
      {
        'name': 'Netflix',
        'color': const Color(0xFF141414),
        'iconText': 'N',
        'textColor': const Color(0xFFE50914),
      },
      {
        'name': 'Sony LIV',
        'color': const Color(0xFF1E1035),
        'iconText': 'SONY\nliv',
        'textColor': const Color(0xFFFF9900),
      },
      {
        'name': 'Crunchyroll',
        'color': const Color(0xFFFF6600),
        'iconText': '🍥',
      },
      {
        'name': 'JioHotstar',
        'color': const Color(0xFF5E00C6),
        'iconText': '★\nHotstar',
      },
    ];

    return SizedBox(
      height: 70,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: platforms.length,
        itemBuilder: (context, index) {
          final item = platforms[index];
          final color = item['color'] as Color;
          final name = item['name'] as String;
          final iconText = item['iconText'] as String;
          final textColor = (item['textColor'] as Color?) ?? Colors.white;

          return GestureDetector(
            onTap: () => onPlatformSelected(name),
            child: Container(
              margin: const EdgeInsets.only(right: 14),
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(color: Colors.white24, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.4),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  iconText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor,
                    fontSize: iconText.contains('\n') ? 9 : 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
