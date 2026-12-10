import 'package:material_ui/material_ui.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';
import 'video_card.dart';

/// Shared single-pass GPU shimmer wrapper using one [RepaintBoundary] and one
/// [ShaderMask] sweep so an entire skeleton grid costs 1 animated layer instead of 48.
class _BiliShimmerHost extends StatefulWidget {
  final Widget child;

  const _BiliShimmerHost({required this.child});

  @override
  State<_BiliShimmerHost> createState() => _BiliShimmerHostState();
}

class _BiliShimmerHostState extends State<_BiliShimmerHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = BiliMotion.reduceMotion(context);
    if (reduce) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    if (reduce) return widget.child;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? BiliTheme.darkFill : BiliTheme.lightFill;
    final highlightColor =
        isDark ? const Color(0xFF353840) : const Color(0xFFFAFBFC);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        child: widget.child,
        builder: (context, child) {
          final t = _ctrl.value;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              return LinearGradient(
                begin: Alignment(-1.8 + t * 3.6, -0.25),
                end: Alignment(-0.7 + t * 3.6, 0.25),
                colors: [baseColor, highlightColor, baseColor],
              ).createShader(bounds);
            },
            child: child,
          );
        },
      ),
    );
  }
}

Color _skeletonBlockColor(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? BiliTheme.darkFill : BiliTheme.lightFill;
}

/// Authentic bilibili.com 16:9 shimmer skeleton grid matching `.bili-video-card__skeleton`.
class BiliVideoSkeletonGrid extends StatelessWidget {
  final int itemCount;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;

  const BiliVideoSkeletonGrid({
    super.key,
    this.itemCount = 12,
    this.padding = const EdgeInsets.fromLTRB(24, 16, 24, 16),
    this.shrinkWrap = false,
  });

  @override
  Widget build(BuildContext context) {
    final blockColor = _skeletonBlockColor(context);

    return _BiliShimmerHost(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = calcVideoGridCrossAxisCount(constraints.maxWidth);
          return GridView.builder(
            padding: padding,
            shrinkWrap: shrinkWrap,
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
            itemCount: itemCount,
            itemBuilder: (context, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: blockColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FractionallySizedBox(
                    widthFactor: 0.94,
                    child: Container(
                      height: 16,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blockColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FractionallySizedBox(
                    widthFactor: 0.70,
                    child: Container(
                      height: 16,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blockColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: 0.48,
                    child: Container(
                      height: 13,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blockColor,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// 3:4 portrait poster skeleton grid for Bangumi & Cinema tabs.
class BiliPosterSkeletonGrid extends StatelessWidget {
  final int itemCount;
  final EdgeInsetsGeometry padding;

  const BiliPosterSkeletonGrid({
    super.key,
    this.itemCount = 12,
    this.padding = const EdgeInsets.fromLTRB(24, 16, 24, 16),
  });

  @override
  Widget build(BuildContext context) {
    final blockColor = _skeletonBlockColor(context);
    return _BiliShimmerHost(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = (constraints.maxWidth / 195).floor().clamp(3, 7);
          return GridView.builder(
            padding: padding,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: 18,
              crossAxisSpacing: 16,
              childAspectRatio: 0.62,
            ),
            itemCount: itemCount,
            itemBuilder: (context, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        color: blockColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: 0.86,
                    child: Container(
                      height: 15,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blockColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  FractionallySizedBox(
                    widthFactor: 0.52,
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blockColor,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Comment list skeleton matching Bilibili desktop 42px avatar + body + indented sub-reply layout.
class BiliCommentSkeletonList extends StatelessWidget {
  final int itemCount;
  final EdgeInsetsGeometry padding;

  const BiliCommentSkeletonList({
    super.key,
    this.itemCount = 5,
    this.padding = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final blockColor = _skeletonBlockColor(context);
    return _BiliShimmerHost(
      child: Padding(
        padding: padding,
        child: Column(
          children: List.generate(itemCount, (i) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: blockColor,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 118,
                          height: 13,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: blockColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FractionallySizedBox(
                          widthFactor: 0.92,
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: blockColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        FractionallySizedBox(
                          widthFactor: i.isEven ? 0.65 : 0.45,
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: blockColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Container(
                              width: 56,
                              height: 11,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: blockColor,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Container(
                              width: 40,
                              height: 11,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: blockColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Generic card/row list skeleton for Messages, Dynamics, and User search lists.
class BiliListSkeleton extends StatelessWidget {
  final int itemCount;
  final EdgeInsetsGeometry padding;
  final double avatarSize;

  const BiliListSkeleton({
    super.key,
    this.itemCount = 6,
    this.padding = const EdgeInsets.all(20),
    this.avatarSize = 40,
  });

  @override
  Widget build(BuildContext context) {
    final blockColor = _skeletonBlockColor(context);
    return _BiliShimmerHost(
      child: ListView.separated(
        padding: padding,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, index) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: blockColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 120 + (index % 3) * 28.0,
                      height: 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: blockColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: index.isEven ? 0.88 : 0.72,
                      child: Container(
                        height: 13,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: blockColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
