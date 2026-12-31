import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// Loading ke time banner aur cards ki jagah glass skeleton.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  Widget _box(double? w, double h, [double r = 18]) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(r),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final banner = MediaQuery.sizeOf(context).height * 0.42;
    return Shimmer.fromColors(
      baseColor: const Color(0xFF15181F),
      highlightColor: const Color(0xFF323846),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _box(double.infinity, banner, 24),
            for (var row = 0; row < 2; row++) ...[
              const SizedBox(height: 22),
              _box(140, 16, 8),
              const SizedBox(height: 12),
              SizedBox(
                height: 170,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 4,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, __) => _box(115, 170),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
