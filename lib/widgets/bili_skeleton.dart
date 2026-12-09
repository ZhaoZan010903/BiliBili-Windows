import 'package:material_ui/material_ui.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';
import 'video_card.dart';

/// Authentic bilibili.com 16:9 shimmer skeleton grid matching `.bili-video-card__skeleton`
/// (6px cover, 10px top gap, 94% + 72% title lines, 50% subtitle bar, 1.2s gentle sweep).
class BiliVideoSkeletonGrid extends StatefulWidget {
  final int itemCount;

  const BiliVideoSkeletonGrid({super.key, this.itemCount = 12});

  @override
  State<BiliVideoSkeletonGrid> createState() => _BiliVideoSkeletonGridState();
}

class _BiliVideoSkeletonGridState extends State<BiliVideoSkeletonGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduce = BiliMotion.reduceMotion(context);
    final baseColor = isDark ? BiliTheme.darkFill : BiliTheme.lightFill;
    final highlightColor = isDark ? const Color(0xFF353840) : BiliTheme.lightCanvas;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 20,
            crossAxisSpacing: 16,
            childAspectRatio: calcVideoCardAspectRatio(
              constraints.maxWidth,
              cols,
            ),
          ),
          itemCount: widget.itemCount,
          itemBuilder: (context, index) {
            return AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final t = reduce ? 0.5 : _ctrl.value;
                final grad = LinearGradient(
                  begin: Alignment(-1.6 + t * 3.2, -0.3),
                  end: Alignment(-0.6 + t * 3.2, 0.3),
                  colors: [baseColor, highlightColor, baseColor],
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: grad,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FractionallySizedBox(
                      widthFactor: 0.94,
                      child: Container(
                        height: 17,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: grad,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    FractionallySizedBox(
                      widthFactor: 0.72,
                      child: Container(
                        height: 17,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: grad,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.5,
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: grad,
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
