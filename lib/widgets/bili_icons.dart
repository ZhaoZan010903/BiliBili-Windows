import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';

enum BiliNavIconType { home, shorts, dynamic, partition, message, mine }

/// Custom Bilibili-authentic vector sidebar icons (outlined when idle, filled when active)
/// with restrained Emil-grade vector animations (220ms easeOut, RepaintBoundary isolated).
class BiliNavVectorIcon extends StatefulWidget {
  final BiliNavIconType type;
  final bool active;
  final Color color;
  final double size;

  const BiliNavVectorIcon({
    super.key,
    required this.type,
    required this.active,
    required this.color,
    this.size = 22,
  });

  @override
  State<BiliNavVectorIcon> createState() => _BiliNavVectorIconState();
}

class _BiliNavVectorIconState extends State<BiliNavVectorIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: BiliMotion.navIcon,
    );
  }

  @override
  void didUpdateWidget(covariant BiliNavVectorIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      if (!BiliMotion.reduceMotion(context)) {
        _ctrl.forward(from: 0);
      }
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
    final staticPaint = CustomPaint(
      size: Size.square(widget.size),
      painter: _BiliNavIconPainter(
        type: widget.type,
        active: widget.active,
        color: widget.color,
      ),
    );
    if (reduce) return staticPaint;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        child: staticPaint,
        builder: (context, child) {
          final t = BiliMotion.easeOutExpo.transform(_ctrl.value);
          final scale = _ctrl.isAnimating
              ? (1.0 - math.sin(t * math.pi) * 0.08 + math.sin(t * math.pi * 2) * 0.04)
              : 1.0;
          final spinAngle =
              (widget.type == BiliNavIconType.dynamic && _ctrl.isAnimating)
                  ? t * math.pi
                  : 0.0;

          return Transform.scale(
            scale: scale,
            child: Transform.rotate(
              angle: spinAngle,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _BiliNavIconPainter extends CustomPainter {
  final BiliNavIconType type;
  final bool active;
  final Color color;

  _BiliNavIconPainter({
    required this.type,
    required this.active,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.082
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (type) {
      case BiliNavIconType.home:
        _paintHome(canvas, s, stroke, fill);
      case BiliNavIconType.shorts:
        _paintShorts(canvas, s, stroke, fill);
      case BiliNavIconType.dynamic:
        _paintWindmill(canvas, s, stroke, fill);
      case BiliNavIconType.partition:
        _paintPartition(canvas, s, stroke, fill);
      case BiliNavIconType.message:
        _paintMessage(canvas, s, stroke, fill);
      case BiliNavIconType.mine:
        _paintMineTv(canvas, s, stroke, fill);
    }
  }

  void _paintHome(Canvas canvas, double s, Paint stroke, Paint fill) {
    final house = Path()
      ..moveTo(s * 0.14, s * 0.45)
      ..lineTo(s * 0.45, s * 0.17)
      ..quadraticBezierTo(s * 0.50, s * 0.125, s * 0.55, s * 0.17)
      ..lineTo(s * 0.86, s * 0.45)
      ..quadraticBezierTo(s * 0.90, s * 0.49, s * 0.85, s * 0.52)
      ..lineTo(s * 0.82, s * 0.52)
      ..lineTo(s * 0.82, s * 0.80)
      ..quadraticBezierTo(s * 0.82, s * 0.87, s * 0.74, s * 0.87)
      ..lineTo(s * 0.26, s * 0.87)
      ..quadraticBezierTo(s * 0.18, s * 0.87, s * 0.18, s * 0.80)
      ..lineTo(s * 0.18, s * 0.52)
      ..lineTo(s * 0.15, s * 0.52)
      ..quadraticBezierTo(s * 0.10, s * 0.49, s * 0.14, s * 0.45)
      ..close();

    if (active) {
      canvas.drawPath(house, fill);
      final door = RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.41, s * 0.56, s * 0.18, s * 0.22),
        Radius.circular(s * 0.09),
      );
      canvas.drawRRect(door, Paint()..color = Colors.white);
    } else {
      canvas.drawPath(house, stroke);
      canvas.drawLine(
        Offset(s * 0.42, s * 0.70),
        Offset(s * 0.58, s * 0.70),
        stroke,
      );
    }
  }

  void _paintShorts(Canvas canvas, double s, Paint stroke, Paint fill) {
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.18, s * 0.13, s * 0.64, s * 0.74),
      Radius.circular(s * 0.16),
    );
    final tri = Path()
      ..moveTo(s * 0.43, s * 0.37)
      ..lineTo(s * 0.64, s * 0.50)
      ..lineTo(s * 0.43, s * 0.63)
      ..close();

    if (active) {
      canvas.drawRRect(frame, fill);
      canvas.drawPath(
        tri,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawRRect(frame, stroke);
      canvas.drawPath(tri, fill);
    }
  }

  void _paintWindmill(Canvas canvas, double s, Paint stroke, Paint fill) {
    final cx = s * 0.5;
    final cy = s * 0.5;
    canvas.save();
    canvas.translate(cx, cy);

    for (int i = 0; i < 4; i++) {
      final blade = Path()
        ..moveTo(0, 0)
        ..lineTo(0, -s * 0.36)
        ..quadraticBezierTo(s * 0.24, -s * 0.36, s * 0.24, -s * 0.14)
        ..quadraticBezierTo(s * 0.24, 0, 0, 0)
        ..close();

      if (active) {
        canvas.drawPath(blade, fill);
      } else {
        canvas.drawPath(blade, stroke);
      }
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();

    canvas.drawCircle(
      Offset(cx, cy),
      s * 0.085,
      Paint()..color = active ? Colors.white : color,
    );
  }

  void _paintPartition(Canvas canvas, double s, Paint stroke, Paint fill) {
    final paint = active ? fill : stroke;
    final r = Radius.circular(s * 0.09);
    const box = 0.30;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(s * 0.15, s * 0.15, s * box, s * box), r),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(s * 0.15, s * 0.55, s * box, s * box), r),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(s * 0.55, s * 0.55, s * box, s * box), r),
      paint,
    );
    canvas.save();
    canvas.translate(s * 0.70, s * 0.30);
    canvas.rotate(math.pi / 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: s * 0.26, height: s * 0.26),
        Radius.circular(s * 0.06),
      ),
      paint,
    );
    canvas.restore();
  }

  void _paintMessage(Canvas canvas, double s, Paint stroke, Paint fill) {
    final bubble = Path()
      ..moveTo(s * 0.24, s * 0.17)
      ..lineTo(s * 0.76, s * 0.17)
      ..quadraticBezierTo(s * 0.88, s * 0.17, s * 0.88, s * 0.30)
      ..lineTo(s * 0.88, s * 0.62)
      ..quadraticBezierTo(s * 0.88, s * 0.75, s * 0.76, s * 0.75)
      ..lineTo(s * 0.42, s * 0.75)
      ..lineTo(s * 0.22, s * 0.87)
      ..lineTo(s * 0.24, s * 0.75)
      ..quadraticBezierTo(s * 0.12, s * 0.75, s * 0.12, s * 0.62)
      ..lineTo(s * 0.12, s * 0.30)
      ..quadraticBezierTo(s * 0.12, s * 0.17, s * 0.24, s * 0.17)
      ..close();

    if (active) {
      canvas.drawPath(bubble, fill);
      final dot = Paint()..color = Colors.white;
      canvas.drawCircle(Offset(s * 0.35, s * 0.46), s * 0.055, dot);
      canvas.drawCircle(Offset(s * 0.50, s * 0.46), s * 0.055, dot);
      canvas.drawCircle(Offset(s * 0.65, s * 0.46), s * 0.055, dot);
    } else {
      canvas.drawPath(bubble, stroke);
      canvas.drawCircle(Offset(s * 0.35, s * 0.46), s * 0.048, fill);
      canvas.drawCircle(Offset(s * 0.50, s * 0.46), s * 0.048, fill);
      canvas.drawCircle(Offset(s * 0.65, s * 0.46), s * 0.048, fill);
    }
  }

  void _paintMineTv(Canvas canvas, double s, Paint stroke, Paint fill) {
    canvas.drawLine(Offset(s * 0.30, s * 0.14), Offset(s * 0.43, s * 0.28), stroke);
    canvas.drawLine(Offset(s * 0.70, s * 0.14), Offset(s * 0.57, s * 0.28), stroke);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.13, s * 0.28, s * 0.74, s * 0.56),
      Radius.circular(s * 0.16),
    );
    if (active) {
      canvas.drawRRect(body, fill);
      final faceStroke = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.08
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(s * 0.36, s * 0.49), Offset(s * 0.36, s * 0.58), faceStroke);
      canvas.drawLine(Offset(s * 0.64, s * 0.49), Offset(s * 0.64, s * 0.58), faceStroke);
      final smile = Path()
        ..moveTo(s * 0.41, s * 0.67)
        ..quadraticBezierTo(s * 0.50, s * 0.75, s * 0.59, s * 0.67);
      canvas.drawPath(smile, faceStroke);
    } else {
      canvas.drawRRect(body, stroke);
      canvas.drawLine(Offset(s * 0.36, s * 0.49), Offset(s * 0.36, s * 0.58), stroke);
      canvas.drawLine(Offset(s * 0.64, s * 0.49), Offset(s * 0.64, s * 0.58), stroke);
      final smile = Path()
        ..moveTo(s * 0.41, s * 0.67)
        ..quadraticBezierTo(s * 0.50, s * 0.75, s * 0.59, s * 0.67);
      canvas.drawPath(smile, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliNavIconPainter oldDelegate) =>
      oldDelegate.type != type ||
      oldDelegate.active != active ||
      oldDelegate.color != color;
}

/// Official Bilibili VideoCard rounded TV-box Play Count icon (replaces generic `play_arrow`).
class BiliPlayCountIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliPlayCountIcon({super.key, required this.color, this.size = 15});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.12, size),
      painter: _BiliPlayCountPainter(color),
    );
  }
}

class _BiliPlayCountPainter extends CustomPainter {
  final Color color;
  _BiliPlayCountPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (h * 0.105).clamp(1.1, 2.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.14, w * 0.84, h * 0.72),
        Radius.circular(h * 0.22),
      ),
      stroke,
    );
    final tri = Path()
      ..moveTo(w * 0.41, h * 0.35)
      ..lineTo(w * 0.66, h * 0.50)
      ..lineTo(w * 0.41, h * 0.65)
      ..close();
    canvas.drawPath(tri, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BiliPlayCountPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Official Bilibili VideoCard rounded Danmaku Count icon (box with flying bars).
class BiliDanmakuCountIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliDanmakuCountIcon({super.key, required this.color, this.size = 15});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.12, size),
      painter: _BiliDanmakuCountPainter(color),
    );
  }
}

class _BiliDanmakuCountPainter extends CustomPainter {
  final Color color;
  _BiliDanmakuCountPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (h * 0.105).clamp(1.1, 2.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.14, w * 0.84, h * 0.72),
        Radius.circular(h * 0.22),
      ),
      stroke,
    );
    // Two flying danmaku bars inside
    canvas.drawLine(Offset(w * 0.26, h * 0.39), Offset(w * 0.52, h * 0.39), stroke);
    canvas.drawLine(Offset(w * 0.64, h * 0.39), Offset(w * 0.74, h * 0.39), stroke);
    canvas.drawLine(Offset(w * 0.26, h * 0.61), Offset(w * 0.36, h * 0.61), stroke);
    canvas.drawLine(Offset(w * 0.48, h * 0.61), Offset(w * 0.74, h * 0.61), stroke);
  }

  @override
  bool shouldRepaint(covariant _BiliDanmakuCountPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Official Bilibili `稍后再看` playlist + play-triangle icon (replaces Material clock).
class BiliWatchLaterIcon extends StatelessWidget {
  final Color color;
  final double size;
  final bool added;

  const BiliWatchLaterIcon({
    super.key,
    required this.color,
    this.size = 18,
    this.added = false,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliWatchLaterPainter(color: color, added: added),
    );
  }
}

class _BiliWatchLaterPainter extends CustomPainter {
  final Color color;
  final bool added;
  _BiliWatchLaterPainter({required this.color, required this.added});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(s * 0.14, s * 0.24), Offset(s * 0.84, s * 0.24), p);
    canvas.drawLine(Offset(s * 0.14, s * 0.50), Offset(s * 0.54, s * 0.50), p);
    canvas.drawLine(Offset(s * 0.14, s * 0.76), Offset(s * 0.46, s * 0.76), p);

    if (added) {
      final check = Path()
        ..moveTo(s * 0.56, s * 0.68)
        ..lineTo(s * 0.68, s * 0.80)
        ..lineTo(s * 0.88, s * 0.54);
      canvas.drawPath(check, p);
    } else {
      final tri = Path()
        ..moveTo(s * 0.63, s * 0.52)
        ..lineTo(s * 0.88, s * 0.68)
        ..lineTo(s * 0.63, s * 0.84)
        ..close();
      canvas.drawPath(tri, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliWatchLaterPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.added != added;
}

/// Official Bilibili `⚡ 充电` lightning bolt icon.
class BiliChargeVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliChargeVectorIcon({super.key, required this.color, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliChargePainter(color),
    );
  }
}

class _BiliChargePainter extends CustomPainter {
  final Color color;
  _BiliChargePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final path = Path()
      ..moveTo(s * 0.58, s * 0.08)
      ..lineTo(s * 0.20, s * 0.54)
      ..lineTo(s * 0.48, s * 0.54)
      ..lineTo(s * 0.38, s * 0.92)
      ..lineTo(s * 0.80, s * 0.44)
      ..lineTo(s * 0.52, s * 0.44)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BiliChargePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Clean rounded refresh vector arrow (`换一换`).
class BiliRefreshVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliRefreshVectorIcon({super.key, required this.color, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliRefreshPainter(color),
    );
  }
}

class _BiliRefreshPainter extends CustomPainter {
  final Color color;
  _BiliRefreshPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.105
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final rect = Rect.fromCircle(center: Offset(s * 0.5, s * 0.5), radius: s * 0.34);
    canvas.drawArc(rect, -math.pi * 0.2, math.pi * 1.55, false, p);
    final arrow = Path()
      ..moveTo(s * 0.66, s * 0.15)
      ..lineTo(s * 0.82, s * 0.28)
      ..lineTo(s * 0.64, s * 0.36);
    canvas.drawPath(arrow, p);
  }

  @override
  bool shouldRepaint(covariant _BiliRefreshPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Official Bilibili `回到顶部` up-arrow with top bar vector icon.
class BiliBackToTopIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliBackToTopIcon({super.key, required this.color, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliBackToTopPainter(color),
    );
  }
}

class _BiliBackToTopPainter extends CustomPainter {
  final Color color;
  _BiliBackToTopPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.105
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(s * 0.20, s * 0.20), Offset(s * 0.80, s * 0.20), p);
    final arrow = Path()
      ..moveTo(s * 0.26, s * 0.54)
      ..lineTo(s * 0.50, s * 0.32)
      ..lineTo(s * 0.74, s * 0.54);
    canvas.drawPath(arrow, p);
    canvas.drawLine(Offset(s * 0.50, s * 0.34), Offset(s * 0.50, s * 0.84), p);
  }

  @override
  bool shouldRepaint(covariant _BiliBackToTopPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Reusable official Bilibili right-edge floating `回到顶部` button (40x40 rounded pill).
/// Automatically fades & scales in when [controller] scrolls past [threshold].
class BiliBackToTopButton extends StatefulWidget {
  final ScrollController controller;
  final double threshold;

  const BiliBackToTopButton({
    super.key,
    required this.controller,
    this.threshold = 420.0,
  });

  @override
  State<BiliBackToTopButton> createState() => _BiliBackToTopButtonState();
}

class _BiliBackToTopButtonState extends State<BiliBackToTopButton> {
  final ValueNotifier<bool> _visible = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
    _onScroll();
  }

  @override
  void didUpdateWidget(covariant BiliBackToTopButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
      _onScroll();
    }
  }

  void _onScroll() {
    if (!widget.controller.hasClients) {
      if (_visible.value) _visible.value = false;
      return;
    }
    final show = widget.controller.offset > widget.threshold;
    if (_visible.value != show) _visible.value = show;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    _visible.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    BiliSafeScroll.animateTo(
      context,
      widget.controller,
      0,
      duration: const Duration(milliseconds: 280),
      curve: BiliMotion.easeOutExpo,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _visible,
      builder: (context, show, _) {
        return BiliOriginPopover(
          visible: show,
          origin: Alignment.bottomCenter,
          builder: (_) => _BackToTopSurface(onTap: _scrollToTop),
        );
      },
    );
  }
}

class _BackToTopSurface extends StatefulWidget {
  final VoidCallback onTap;

  const _BackToTopSurface({required this.onTap});

  @override
  State<_BackToTopSurface> createState() => _BackToTopSurfaceState();
}

class _BackToTopSurfaceState extends State<_BackToTopSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final fgColor = _hovered ? primary : theme.colorScheme.onSurface;
    final labelColor =
        _hovered ? primary : theme.colorScheme.onSurfaceVariant;

    return BiliTooltip(
      message: '回到顶部',
      preferBelow: false,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: BiliPressScale(
          semanticLabel: '回到顶部',
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: BiliMotion.resolveDuration(context, BiliMotion.hover),
            curve: BiliMotion.easeOutExpo,
            width: 40,
            height: 46,
            decoration: BoxDecoration(
              color: _hovered
                  ? (isDark ? BiliTheme.darkFill : BiliTheme.lightBg)
                  : (isDark ? BiliTheme.darkCard : BiliTheme.lightCanvas),
              borderRadius: BorderRadius.circular(BiliTheme.rMd),
              border: Border.all(
                color: _hovered
                    ? primary.withValues(alpha: 0.48)
                    : (isDark ? BiliTheme.darkDivider : BiliTheme.lightDivider),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: _hovered
                        ? (isDark ? 0.42 : 0.13)
                        : (isDark ? 0.30 : 0.08),
                  ),
                  blurRadius: _hovered ? 14 : 10,
                  offset: Offset(0, _hovered ? 4 : 3),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BiliBackToTopIcon(
                  color: fgColor,
                  size: 14,
                ),
                const SizedBox(height: 2),
                Text(
                  '顶部',
                  style: BiliTheme.textStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    height: 1.15,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean rounded Bilibili search magnifier icon.
class BiliSearchVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliSearchVectorIcon({super.key, required this.color, this.size = 18});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliSearchPainter(color),
    );
  }
}

class _BiliSearchPainter extends CustomPainter {
  final Color color;
  _BiliSearchPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.10
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(s * 0.45, s * 0.45), s * 0.28, p);
    canvas.drawLine(Offset(s * 0.66, s * 0.66), Offset(s * 0.85, s * 0.85), p);
  }

  @override
  bool shouldRepaint(covariant _BiliSearchPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Official Bilibili top-bar message envelope icon (replaces generic bell).
class BiliMessageEnvelopeIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliMessageEnvelopeIcon({super.key, required this.color, this.size = 19});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliEnvelopePainter(color),
    );
  }
}

class _BiliEnvelopePainter extends CustomPainter {
  final Color color;
  _BiliEnvelopePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.12, s * 0.22, s * 0.76, s * 0.56),
        Radius.circular(s * 0.12),
      ),
      p,
    );
    final flap = Path()
      ..moveTo(s * 0.16, s * 0.28)
      ..lineTo(s * 0.50, s * 0.54)
      ..lineTo(s * 0.84, s * 0.28);
    canvas.drawPath(flap, p);
  }

  @override
  bool shouldRepaint(covariant _BiliEnvelopePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Rounded smiling emoji trigger icon for Bilibili comment composer.
class BiliEmojiVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliEmojiVectorIcon({super.key, required this.color, this.size = 18});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliEmojiPainter(color),
    );
  }
}

class _BiliEmojiPainter extends CustomPainter {
  final Color color;
  _BiliEmojiPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.092
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(s * 0.5, s * 0.5), s * 0.38, p);
    final dot = Paint()..color = color;
    canvas.drawCircle(Offset(s * 0.37, s * 0.42), s * 0.052, dot);
    canvas.drawCircle(Offset(s * 0.63, s * 0.42), s * 0.052, dot);
    final smile = Path()
      ..moveTo(s * 0.34, s * 0.58)
      ..quadraticBezierTo(s * 0.50, s * 0.72, s * 0.66, s * 0.58);
    canvas.drawPath(smile, p);
  }

  @override
  bool shouldRepaint(covariant _BiliEmojiPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Clean rounded `@` mention vector icon for Bilibili comment toolbar.
class BiliAtVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliAtVectorIcon({super.key, required this.color, this.size = 18});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliAtPainter(color),
    );
  }
}

class _BiliAtPainter extends CustomPainter {
  final Color color;
  _BiliAtPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.092
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(s * 0.49, s * 0.50), s * 0.16, p);
    final outer = Path()
      ..moveTo(s * 0.65, s * 0.34)
      ..lineTo(s * 0.65, s * 0.58)
      ..quadraticBezierTo(s * 0.65, s * 0.68, s * 0.75, s * 0.66)
      ..quadraticBezierTo(s * 0.86, s * 0.62, s * 0.86, s * 0.48)
      ..arcTo(
        Rect.fromCircle(center: Offset(s * 0.50, s * 0.50), radius: s * 0.36),
        0,
        math.pi * 1.62,
        false,
      );
    canvas.drawPath(outer, p);
  }

  @override
  bool shouldRepaint(covariant _BiliAtPainter oldDelegate) =>
      oldDelegate.color != color;
}

// =============================================================================
// AUTHENTIC BILIBILI PLAYER VECTOR ICON SUITE
// =============================================================================

/// Official Bilibili Danmaku Settings (`弹幕设置` sliders inside rounded TV screen).
class BiliDanmakuSettingsIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliDanmakuSettingsIcon({
    super.key,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.12, size),
      painter: _BiliDanmakuSettingsPainter(color),
    );
  }
}

class _BiliDanmakuSettingsPainter extends CustomPainter {
  final Color color;
  _BiliDanmakuSettingsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.68),
        Radius.circular(h * 0.20),
      ),
      p,
    );
    canvas.drawLine(Offset(w * 0.24, h * 0.39), Offset(w * 0.76, h * 0.39), p);
    canvas.drawLine(Offset(w * 0.24, h * 0.61), Offset(w * 0.76, h * 0.61), p);
    final knob = Paint()..color = color;
    canvas.drawCircle(Offset(w * 0.62, h * 0.39), h * 0.085, knob);
    canvas.drawCircle(Offset(w * 0.38, h * 0.61), h * 0.085, knob);
  }

  @override
  bool shouldRepaint(covariant _BiliDanmakuSettingsPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Official Bilibili Player Volume icon (`level`: 0 mute, 1 low, 2 high).
class BiliVolumeVectorIcon extends StatelessWidget {
  final int level;
  final Color color;
  final double size;

  const BiliVolumeVectorIcon({
    super.key,
    required this.level,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliVolumePainter(level: level, color: color),
    );
  }
}

class _BiliVolumePainter extends CustomPainter {
  final int level;
  final Color color;
  _BiliVolumePainter({required this.level, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final speaker = Path()
      ..moveTo(s * 0.14, s * 0.38)
      ..lineTo(s * 0.31, s * 0.38)
      ..lineTo(s * 0.50, s * 0.22)
      ..quadraticBezierTo(s * 0.54, s * 0.19, s * 0.54, s * 0.25)
      ..lineTo(s * 0.54, s * 0.75)
      ..quadraticBezierTo(s * 0.54, s * 0.81, s * 0.50, s * 0.78)
      ..lineTo(s * 0.31, s * 0.62)
      ..lineTo(s * 0.14, s * 0.62)
      ..quadraticBezierTo(s * 0.10, s * 0.62, s * 0.10, s * 0.56)
      ..lineTo(s * 0.10, s * 0.44)
      ..quadraticBezierTo(s * 0.10, s * 0.38, s * 0.14, s * 0.38)
      ..close();
    canvas.drawPath(speaker, fill);

    if (level <= 0) {
      canvas.drawLine(Offset(s * 0.66, s * 0.38), Offset(s * 0.88, s * 0.62), stroke);
      canvas.drawLine(Offset(s * 0.88, s * 0.38), Offset(s * 0.66, s * 0.62), stroke);
    } else {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(s * 0.54, s * 0.50), radius: s * 0.16),
        -math.pi * 0.35,
        math.pi * 0.70,
        false,
        stroke,
      );
      if (level >= 2) {
        canvas.drawArc(
          Rect.fromCircle(center: Offset(s * 0.54, s * 0.50), radius: s * 0.30),
          -math.pi * 0.38,
          math.pi * 0.76,
          false,
          stroke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BiliVolumePainter oldDelegate) =>
      oldDelegate.level != level || oldDelegate.color != color;
}

/// Official Bilibili Player Settings Gear icon.
class BiliSettingsGearIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliSettingsGearIcon({super.key, required this.color, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliGearPainter(color),
    );
  }
}

class _BiliGearPainter extends CustomPainter {
  final Color color;
  _BiliGearPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s * 0.5, s * 0.5);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.095
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(c, s * 0.26, p);
    canvas.drawCircle(c, s * 0.09, Paint()..color = color);
    for (int i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawLine(
        Offset(c.dx + math.cos(a) * s * 0.28, c.dy + math.sin(a) * s * 0.28),
        Offset(c.dx + math.cos(a) * s * 0.40, c.dy + math.sin(a) * s * 0.40),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BiliGearPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Official Bilibili Widescreen (`宽屏模式`) rounded screen with outward/inward horizontal arrows.
class BiliWidescreenIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliWidescreenIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.15, size),
      painter: _BiliWidescreenPainter(active: active, color: color),
    );
  }
}

class _BiliWidescreenPainter extends CustomPainter {
  final bool active;
  final Color color;
  _BiliWidescreenPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.18, w * 0.84, h * 0.64),
        Radius.circular(h * 0.16),
      ),
      p,
    );
    if (active) {
      // Inward arrows (> <)
      final left = Path()
        ..moveTo(w * 0.26, h * 0.38)
        ..lineTo(w * 0.39, h * 0.50)
        ..lineTo(w * 0.26, h * 0.62);
      final right = Path()
        ..moveTo(w * 0.74, h * 0.38)
        ..lineTo(w * 0.61, h * 0.50)
        ..lineTo(w * 0.74, h * 0.62);
      canvas.drawPath(left, p);
      canvas.drawPath(right, p);
    } else {
      // Outward arrows (< >)
      final left = Path()
        ..moveTo(w * 0.39, h * 0.38)
        ..lineTo(w * 0.26, h * 0.50)
        ..lineTo(w * 0.39, h * 0.62);
      final right = Path()
        ..moveTo(w * 0.61, h * 0.38)
        ..lineTo(w * 0.74, h * 0.50)
        ..lineTo(w * 0.61, h * 0.62);
      canvas.drawPath(left, p);
      canvas.drawPath(right, p);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliWidescreenPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Official Bilibili Web-Fullscreen (`网页全屏`) browser frame + diagonal corner chevrons.
class BiliWebFullscreenIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliWebFullscreenIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.15, size),
      painter: _BiliWebFsPainter(active: active, color: color),
    );
  }
}

class _BiliWebFsPainter extends CustomPainter {
  final bool active;
  final Color color;
  _BiliWebFsPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.68),
        Radius.circular(h * 0.16),
      ),
      p,
    );
    if (active) {
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.28, h * 0.44)
          ..lineTo(w * 0.42, h * 0.44)
          ..lineTo(w * 0.42, h * 0.30),
        p,
      );
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.72, h * 0.56)
          ..lineTo(w * 0.58, h * 0.56)
          ..lineTo(w * 0.58, h * 0.70),
        p,
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.26, h * 0.48)
          ..lineTo(w * 0.26, h * 0.32)
          ..lineTo(w * 0.42, h * 0.32),
        p,
      );
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.74, h * 0.52)
          ..lineTo(w * 0.74, h * 0.68)
          ..lineTo(w * 0.58, h * 0.68),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BiliWebFsPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Official Bilibili Picture-in-Picture (`画中画`) rounded frame + inset bottom-right window.
class BiliPipIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliPipIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.15, size),
      painter: _BiliPipPainter(active: active, color: color),
    );
  }
}

class _BiliPipPainter extends CustomPainter {
  final bool active;
  final Color color;
  _BiliPipPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.68),
        Radius.circular(h * 0.16),
      ),
      p,
    );
    final inset = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.48, h * 0.46, w * 0.36, h * 0.28),
      Radius.circular(h * 0.08),
    );
    canvas.drawRRect(inset, active ? (Paint()..color = color) : p);
  }

  @override
  bool shouldRepaint(covariant _BiliPipPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Official Bilibili OS Fullscreen (`全屏`) 4-corner bracket icon.
class BiliFullscreenIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliFullscreenIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliFsPainter(active: active, color: color),
    );
  }
}

class _BiliFsPainter extends CustomPainter {
  final bool active;
  final Color color;
  _BiliFsPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.095
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (!active) {
      // Outward 4 corners
      canvas.drawPath(Path()..moveTo(s * 0.16, s * 0.36)..lineTo(s * 0.16, s * 0.18)..lineTo(s * 0.36, s * 0.18), p);
      canvas.drawPath(Path()..moveTo(s * 0.64, s * 0.18)..lineTo(s * 0.84, s * 0.18)..lineTo(s * 0.84, s * 0.36), p);
      canvas.drawPath(Path()..moveTo(s * 0.84, s * 0.64)..lineTo(s * 0.84, s * 0.82)..lineTo(s * 0.64, s * 0.82), p);
      canvas.drawPath(Path()..moveTo(s * 0.36, s * 0.82)..lineTo(s * 0.16, s * 0.82)..lineTo(s * 0.16, s * 0.64), p);
    } else {
      // Inward 4 corners
      canvas.drawPath(Path()..moveTo(s * 0.16, s * 0.36)..lineTo(s * 0.36, s * 0.36)..lineTo(s * 0.36, s * 0.18), p);
      canvas.drawPath(Path()..moveTo(s * 0.64, s * 0.18)..lineTo(s * 0.64, s * 0.36)..lineTo(s * 0.84, s * 0.36), p);
      canvas.drawPath(Path()..moveTo(s * 0.84, s * 0.64)..lineTo(s * 0.64, s * 0.64)..lineTo(s * 0.64, s * 0.82), p);
      canvas.drawPath(Path()..moveTo(s * 0.36, s * 0.82)..lineTo(s * 0.36, s * 0.64)..lineTo(s * 0.16, s * 0.64), p);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliFsPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Official Bilibili CC Subtitle icon.
class BiliSubtitleVectorIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliSubtitleVectorIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 1.15, size),
      painter: _BiliSubPainter(active: active, color: color),
    );
  }
}

class _BiliSubPainter extends CustomPainter {
  final bool active;
  final Color color;
  _BiliSubPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.16, w * 0.84, h * 0.68),
        Radius.circular(h * 0.18),
      ),
      p,
    );
    canvas.drawLine(Offset(w * 0.24, h * 0.56), Offset(w * 0.56, h * 0.56), p);
    canvas.drawLine(Offset(w * 0.66, h * 0.56), Offset(w * 0.76, h * 0.56), p);
    canvas.drawLine(Offset(w * 0.24, h * 0.70), Offset(w * 0.42, h * 0.70), p);
    canvas.drawLine(Offset(w * 0.52, h * 0.70), Offset(w * 0.76, h * 0.70), p);
  }

  @override
  bool shouldRepaint(covariant _BiliSubPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Official Bilibili Next / Prev Episode rounded play-bar vector icon.
class BiliNextEpisodeIcon extends StatelessWidget {
  final Color color;
  final double size;
  final bool reversed;

  const BiliNextEpisodeIcon({
    super.key,
    required this.color,
    this.size = 20,
    this.reversed = false,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliNextEpPainter(color: color, reversed: reversed),
    );
  }
}

class _BiliNextEpPainter extends CustomPainter {
  final Color color;
  final bool reversed;
  _BiliNextEpPainter({required this.color, required this.reversed});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.save();
    if (reversed) {
      canvas.translate(s, 0);
      canvas.scale(-1, 1);
    }
    final tri = Path()
      ..moveTo(s * 0.22, s * 0.24)
      ..lineTo(s * 0.64, s * 0.50)
      ..lineTo(s * 0.22, s * 0.76)
      ..close();
    canvas.drawPath(tri, Paint()..color = color);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.68, s * 0.24, s * 0.12, s * 0.52),
        Radius.circular(s * 0.05),
      ),
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BiliNextEpPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.reversed != reversed;
}

/// Iconic official Bilibili bottom-right translucent small-TV Play watermark when paused!
class BiliPausedTvWatermark extends StatelessWidget {
  final double size;
  final VoidCallback? onTap;

  const BiliPausedTvWatermark({super.key, this.size = 56, this.onTap});

  @override
  Widget build(BuildContext context) {
    final widget = CustomPaint(
      size: Size(size * 1.15, size),
      painter: const _BiliPausedTvPainter(),
    );
    if (onTap == null) return ExcludeSemantics(child: widget);
    return BiliPressScale(
      semanticLabel: '继续播放',
      onTap: onTap,
      child: widget,
    );
  }
}

class _BiliPausedTvPainter extends CustomPainter {
  const _BiliPausedTvPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.78);
    final antenna = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.065
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(w * 0.28, h * 0.08), Offset(w * 0.42, h * 0.25), antenna);
    canvas.drawLine(Offset(w * 0.72, h * 0.08), Offset(w * 0.58, h * 0.25), antenna);

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.24, w * 0.84, h * 0.64),
      Radius.circular(h * 0.22),
    );
    canvas.drawRRect(body, fill);

    // Cutout play triangle
    final tri = Path()
      ..moveTo(w * 0.42, h * 0.40)
      ..lineTo(w * 0.68, h * 0.56)
      ..lineTo(w * 0.42, h * 0.72)
      ..close();
    canvas.drawPath(tri, Paint()..color = const Color(0xCC18191C));
  }

  @override
  bool shouldRepaint(covariant _BiliPausedTvPainter oldDelegate) => false;
}

/// Authentic mini Bilibili small-TV head scrubber knob for [BiliProgressBar].
void paintBiliScrubberTvThumb(
  Canvas canvas,
  Offset center,
  double radius,
  Color accentColor,
) {
  final w = radius * 2.3;
  final h = radius * 1.9;
  final left = center.dx - w / 2;
  final top = center.dy - h / 2;

  // Soft outer glow
  canvas.drawCircle(
    center,
    radius * 1.35,
    Paint()..color = accentColor.withValues(alpha: 0.28),
  );

  // Tiny antennas
  final ant = Paint()
    ..color = Colors.white
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(
    Offset(left + w * 0.28, top - 2.2),
    Offset(left + w * 0.42, top + 0.5),
    ant,
  );
  canvas.drawLine(
    Offset(left + w * 0.72, top - 2.2),
    Offset(left + w * 0.58, top + 0.5),
    ant,
  );

  // Crisp white TV shell with pink border
  final rect = RRect.fromRectAndRadius(
    Rect.fromLTWH(left, top, w, h),
    Radius.circular(h * 0.34),
  );
  canvas.drawRRect(rect, Paint()..color = Colors.white);
  canvas.drawRRect(
    rect,
    Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6,
  );

  // Cute pink eyes
  final eye = Paint()..color = accentColor;
  canvas.drawCircle(Offset(center.dx - w * 0.16, center.dy), 1.3, eye);
  canvas.drawCircle(Offset(center.dx + w * 0.16, center.dy), 1.3, eye);
}

// =============================================================================
// AUTHENTIC BILIBILI ACTION VECTOR ICONS
// =============================================================================

/// Authentic Bilibili rounded thumbs-up vector icon.
class BiliLikeVectorIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliLikeVectorIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliThumbPainter(active: active, color: color, flipped: false),
    );
  }
}

/// Authentic Bilibili rounded thumbs-down vector icon for comment dislike.
class BiliDislikeVectorIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliDislikeVectorIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliThumbPainter(active: active, color: color, flipped: true),
    );
  }
}

class _BiliThumbPainter extends CustomPainter {
  final bool active;
  final Color color;
  final bool flipped;

  _BiliThumbPainter({
    required this.active,
    required this.color,
    required this.flipped,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.save();
    if (flipped) {
      canvas.translate(s / 2, s / 2);
      canvas.rotate(math.pi);
      canvas.translate(-s / 2, -s / 2);
    }
    final paint = Paint()
      ..color = color
      ..style = active ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.088
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final cuff = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.13, s * 0.44, s * 0.17, s * 0.40),
      Radius.circular(s * 0.055),
    );
    canvas.drawRRect(cuff, paint);

    final hand = Path()
      ..moveTo(s * 0.36, s * 0.44)
      ..lineTo(s * 0.48, s * 0.18)
      ..quadraticBezierTo(s * 0.52, s * 0.12, s * 0.58, s * 0.15)
      ..quadraticBezierTo(s * 0.63, s * 0.19, s * 0.60, s * 0.30)
      ..lineTo(s * 0.58, s * 0.40)
      ..lineTo(s * 0.76, s * 0.40)
      ..quadraticBezierTo(s * 0.87, s * 0.40, s * 0.85, s * 0.52)
      ..lineTo(s * 0.81, s * 0.74)
      ..quadraticBezierTo(s * 0.79, s * 0.84, s * 0.68, s * 0.84)
      ..lineTo(s * 0.41, s * 0.84)
      ..quadraticBezierTo(s * 0.36, s * 0.84, s * 0.36, s * 0.78)
      ..close();
    canvas.drawPath(hand, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BiliThumbPainter oldDelegate) =>
      oldDelegate.active != active ||
      oldDelegate.color != color ||
      oldDelegate.flipped != flipped;
}

/// Authentic Bilibili Coin (`币`) vector icon with optional 3D Y-axis flip rotation!
class BiliCoinVectorIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;
  final double flipAngle;

  const BiliCoinVectorIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 18,
    this.flipAngle = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final painted = CustomPaint(
      size: Size.square(size),
      painter: _BiliCoinPainter(active: active, color: color),
    );
    if (flipAngle == 0.0) return painted;
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.002)
      ..rotateY(flipAngle);
    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: painted,
    );
  }
}

class _BiliCoinPainter extends CustomPainter {
  final bool active;
  final Color color;

  _BiliCoinPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = Offset(s * 0.5, s * 0.5);
    final radius = s * 0.41;

    if (active) {
      canvas.drawCircle(center, radius, Paint()..color = color);
    } else {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.085,
      );
    }

    final glyphPaint = Paint()
      ..color = active ? Colors.white : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.082
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(
      Offset(s * 0.62, s * 0.29),
      Offset(s * 0.36, s * 0.35),
      glyphPaint,
    );
    final body = Path()
      ..moveTo(s * 0.33, s * 0.66)
      ..lineTo(s * 0.33, s * 0.47)
      ..lineTo(s * 0.67, s * 0.47)
      ..lineTo(s * 0.67, s * 0.64)
      ..lineTo(s * 0.61, s * 0.67);
    canvas.drawPath(body, glyphPaint);
    canvas.drawLine(
      Offset(s * 0.50, s * 0.34),
      Offset(s * 0.50, s * 0.74),
      glyphPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BiliCoinPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Authentic Bilibili rounded 5-point Star vector icon for Favorite (`收藏`).
class BiliStarVectorIcon extends StatelessWidget {
  final bool active;
  final Color color;
  final double size;

  const BiliStarVectorIcon({
    super.key,
    required this.active,
    required this.color,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliStarPainter(active: active, color: color),
    );
  }
}

class _BiliStarPainter extends CustomPainter {
  final bool active;
  final Color color;

  _BiliStarPainter({required this.active, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s * 0.5;
    final cy = s * 0.52;
    final outerR = s * 0.41;
    final innerR = s * 0.20;
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = -math.pi / 2 + i * (math.pi / 5);
      final x = cx + math.cos(angle) * r;
      final y = cy + math.sin(angle) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final paint = Paint()
      ..color = color
      ..style = active ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.086
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BiliStarPainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.color != color;
}

/// Authentic Bilibili curved Share arrow vector icon.
class BiliShareVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliShareVectorIcon({
    super.key,
    required this.color,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliSharePainter(color: color),
    );
  }
}

class _BiliSharePainter extends CustomPainter {
  final Color color;
  _BiliSharePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(s * 0.16, s * 0.78)
      ..quadraticBezierTo(s * 0.22, s * 0.44, s * 0.58, s * 0.44)
      ..lineTo(s * 0.58, s * 0.24)
      ..lineTo(s * 0.85, s * 0.48)
      ..lineTo(s * 0.58, s * 0.72)
      ..lineTo(s * 0.58, s * 0.56)
      ..quadraticBezierTo(s * 0.34, s * 0.56, s * 0.16, s * 0.78);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _BiliSharePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Authentic Bilibili Comment bubble vector icon.
class BiliCommentVectorIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliCommentVectorIcon({
    super.key,
    required this.color,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliCommentPainter(color: color),
    );
  }
}

class _BiliCommentPainter extends CustomPainter {
  final Color color;
  _BiliCommentPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.086
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final bubble = Path()
      ..moveTo(s * 0.24, s * 0.18)
      ..lineTo(s * 0.76, s * 0.18)
      ..quadraticBezierTo(s * 0.88, s * 0.18, s * 0.88, s * 0.30)
      ..lineTo(s * 0.88, s * 0.62)
      ..quadraticBezierTo(s * 0.88, s * 0.74, s * 0.76, s * 0.74)
      ..lineTo(s * 0.42, s * 0.74)
      ..lineTo(s * 0.22, s * 0.86)
      ..lineTo(s * 0.24, s * 0.74)
      ..quadraticBezierTo(s * 0.12, s * 0.74, s * 0.12, s * 0.62)
      ..lineTo(s * 0.12, s * 0.30)
      ..quadraticBezierTo(s * 0.12, s * 0.18, s * 0.24, s * 0.18)
      ..close();
    canvas.drawPath(bubble, p);

    canvas.drawLine(Offset(s * 0.32, s * 0.40), Offset(s * 0.68, s * 0.40), p);
    canvas.drawLine(Offset(s * 0.32, s * 0.54), Offset(s * 0.56, s * 0.54), p);
  }

  @override
  bool shouldRepaint(covariant _BiliCommentPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Iconic pure-vector Bilibili Danmaku (`弹`) toggle icon with bottom-right `✓` / `✕` badge.
class BiliDanmakuToggleIcon extends StatefulWidget {
  final bool enabled;
  final Color color;
  final double size;

  const BiliDanmakuToggleIcon({
    super.key,
    required this.enabled,
    required this.color,
    this.size = 20,
  });

  @override
  State<BiliDanmakuToggleIcon> createState() => _BiliDanmakuToggleIconState();
}

class _BiliDanmakuToggleIconState extends State<BiliDanmakuToggleIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slashCtrl;
  late final CurvedAnimation _curved;

  @override
  void initState() {
    super.initState();
    _slashCtrl = AnimationController(
      vsync: this,
      value: widget.enabled ? 0.0 : 1.0,
      duration: const Duration(milliseconds: 175),
    );
    _curved = CurvedAnimation(
      parent: _slashCtrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
  }

  @override
  void didUpdateWidget(covariant BiliDanmakuToggleIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      final reduce = BiliMotion.reduceMotion(context);
      if (reduce) {
        _slashCtrl.value = widget.enabled ? 0.0 : 1.0;
      } else {
        if (widget.enabled) {
          _slashCtrl.reverse();
        } else {
          _slashCtrl.forward();
        }
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _slashCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, _) {
          return CustomPaint(
            size: Size(widget.size * 1.15, widget.size),
            painter: _BiliDanmakuIconPainter(
              color: widget.color,
              morphProgress: _curved.value,
            ),
          );
        },
      ),
    );
  }
}

class _BiliDanmakuIconPainter extends CustomPainter {
  final Color color;
  final double morphProgress; // 0.0 = enabled ✓, 1.0 = disabled ✕

  _BiliDanmakuIconPainter({
    required this.color,
    required this.morphProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = morphProgress.clamp(0.0, 1.0);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.088
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.06, h * 0.14, w * 0.80, h * 0.68),
      Radius.circular(h * 0.20),
    );
    canvas.drawRRect(box, stroke);

    // Pure geometric `弹`-inspired horizontal danmaku glyph bars (DPI/font independent)
    canvas.drawLine(Offset(w * 0.24, h * 0.36), Offset(w * 0.68, h * 0.36), stroke);
    canvas.drawLine(Offset(w * 0.24, h * 0.54), Offset(w * 0.50, h * 0.54), stroke);
    canvas.drawLine(Offset(w * 0.46, h * 0.27), Offset(w * 0.46, h * 0.68), stroke);

    // Corner status circle badge with smooth color lerp + subtle mid-morph pulse
    final badgeCenter = Offset(w * 0.80, h * 0.72);
    final badgeR = h * 0.20 * (1.0 + 0.07 * math.sin(t * math.pi));
    final badgeColor = Color.lerp(
      BiliTheme.biliPink,
      const Color(0xFF6B7078),
      t,
    )!;
    canvas.drawCircle(
      badgeCenter,
      badgeR,
      Paint()..color = badgeColor,
    );

    // Smooth scale + rotate cross-morph between ✓ (0.0 -> 0.55) and ✕ (0.45 -> 1.0)
    final checkPhase = (1.0 - t / 0.55).clamp(0.0, 1.0);
    if (checkPhase > 0.01) {
      canvas.save();
      canvas.translate(badgeCenter.dx, badgeCenter.dy);
      canvas.rotate((1.0 - checkPhase) * (math.pi * 0.28));
      canvas.scale(0.55 + 0.45 * checkPhase);
      final checkPaint = Paint()
        ..color = Colors.white.withValues(alpha: checkPhase)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.075
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final check = Path()
        ..moveTo(-badgeR * 0.48, 0)
        ..lineTo(-badgeR * 0.10, badgeR * 0.40)
        ..lineTo(badgeR * 0.52, -badgeR * 0.34);
      canvas.drawPath(check, checkPaint);
      canvas.restore();
    }

    final crossPhase = ((t - 0.45) / 0.55).clamp(0.0, 1.0);
    if (crossPhase > 0.01) {
      canvas.save();
      canvas.translate(badgeCenter.dx, badgeCenter.dy);
      canvas.rotate(-(1.0 - crossPhase) * (math.pi * 0.28));
      canvas.scale(0.55 + 0.45 * crossPhase);
      final crossPaint = Paint()
        ..color = Colors.white.withValues(alpha: crossPhase)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.075
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final r = badgeR * 0.40;
      canvas.drawLine(Offset(-r, -r), Offset(r, r), crossPaint);
      canvas.drawLine(Offset(r, -r), Offset(-r, r), crossPaint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _BiliDanmakuIconPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.morphProgress != morphProgress;
}

/// Smooth 160ms vector morph between Play triangle and Pause twin bars.
class BiliPlayPauseVectorIcon extends StatefulWidget {
  final bool playing;
  final Color color;
  final double size;

  const BiliPlayPauseVectorIcon({
    super.key,
    required this.playing,
    required this.color,
    this.size = 22,
  });

  @override
  State<BiliPlayPauseVectorIcon> createState() =>
      _BiliPlayPauseVectorIconState();
}

class _BiliPlayPauseVectorIconState extends State<BiliPlayPauseVectorIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final CurvedAnimation _curved;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      value: widget.playing ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 165),
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: BiliMotion.easeOutExpo,
      reverseCurve: BiliMotion.easeOutExit,
    );
  }

  @override
  void didUpdateWidget(covariant BiliPlayPauseVectorIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) {
      if (BiliMotion.reduceMotion(context)) {
        _ctrl.value = widget.playing ? 1.0 : 0.0;
      } else {
        if (widget.playing) {
          _ctrl.forward();
        } else {
          _ctrl.reverse();
        }
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, _) {
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _PlayPauseMorphPainter(
              progress: _curved.value,
              color: widget.color,
            ),
          );
        },
      ),
    );
  }
}

class _PlayPauseMorphPainter extends CustomPainter {
  final double progress;
  final Color color;

  _PlayPauseMorphPainter({required this.progress, required this.color});

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final t = progress.clamp(0.0, 1.0);

    final left = Path()
      ..moveTo(s * _lerp(0.26, 0.24, t), s * _lerp(0.18, 0.20, t))
      ..lineTo(s * _lerp(0.56, 0.42, t), s * _lerp(0.34, 0.20, t))
      ..lineTo(s * _lerp(0.56, 0.42, t), s * _lerp(0.66, 0.80, t))
      ..lineTo(s * _lerp(0.26, 0.24, t), s * _lerp(0.82, 0.80, t))
      ..close();

    final right = Path()
      ..moveTo(s * _lerp(0.55, 0.58, t), s * _lerp(0.335, 0.20, t))
      ..lineTo(s * _lerp(0.84, 0.76, t), s * _lerp(0.50, 0.20, t))
      ..lineTo(s * _lerp(0.84, 0.76, t), s * _lerp(0.50, 0.80, t))
      ..lineTo(s * _lerp(0.55, 0.58, t), s * _lerp(0.665, 0.80, t))
      ..close();

    canvas.drawPath(left, p);
    canvas.drawPath(right, p);
  }

  @override
  bool shouldRepaint(covariant _PlayPauseMorphPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Shared single-ticker phase clock for all mounted [BiliLiveEqualizerIcon]s.
/// Starts on the first visible listener and stops completely when subscriber
/// count drops to 0 (e.g. offscreen TickerMode or reduced motion).
class _SharedLiveEqClock {
  _SharedLiveEqClock._();
  static final _SharedLiveEqClock instance = _SharedLiveEqClock._();

  static const int _periodMicros = 900000; // 900ms loop
  final ValueNotifier<double> phase = ValueNotifier<double>(0.0);
  Ticker? _ticker;
  int _subscribers = 0;

  void retain() {
    _subscribers++;
    if (_subscribers == 1) {
      _ticker ??= Ticker(_onTick);
      if (!_ticker!.isActive) {
        _ticker!.start();
      }
    }
  }

  void release() {
    if (_subscribers <= 0) return;
    _subscribers--;
    if (_subscribers == 0) {
      _ticker?.stop();
    }
  }

  void _onTick(Duration elapsed) {
    phase.value = (elapsed.inMicroseconds % _periodMicros) / _periodMicros;
  }
}

/// 3-bar live streaming equalizer animation sharing a single app-wide [Ticker]
/// across all visible live cards (auto-pauses on reduceMotion or offscreen tabs).
class BiliLiveEqualizerIcon extends StatefulWidget {
  final Color color;
  final double size;

  const BiliLiveEqualizerIcon({
    super.key,
    this.color = Colors.white,
    this.size = 12,
  });

  @override
  State<BiliLiveEqualizerIcon> createState() => _BiliLiveEqualizerIconState();
}

class _BiliLiveEqualizerIconState extends State<BiliLiveEqualizerIcon> {
  bool _subscribed = false;

  void _syncSubscription() {
    final active = !BiliMotion.reduceMotion(context) &&
        TickerMode.valuesOf(context).enabled;
    if (active == _subscribed) return;
    _subscribed = active;
    if (active) {
      _SharedLiveEqClock.instance.retain();
    } else {
      _SharedLiveEqClock.instance.release();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSubscription();
  }

  @override
  void dispose() {
    if (_subscribed) {
      _subscribed = false;
      _SharedLiveEqClock.instance.release();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_subscribed) {
      return RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _LiveEqPainter(phase: 0.25, color: widget.color),
        ),
      );
    }
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: _SharedLiveEqClock.instance.phase,
        builder: (context, phase, _) {
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _LiveEqPainter(
              phase: phase,
              color: widget.color,
            ),
          );
        },
      ),
    );
  }
}

class _LiveEqPainter extends CustomPainter {
  final double phase;
  final Color color;

  _LiveEqPainter({required this.phase, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = size.width * 0.20
      ..strokeCap = StrokeCap.round;

    const offsets = [0.0, 0.35, 0.70];
    const xs = [0.20, 0.50, 0.80];
    for (int i = 0; i < 3; i++) {
      final v =
          0.28 + 0.62 * (0.5 + 0.5 * math.sin((phase + offsets[i]) * 2 * math.pi));
      final x = size.width * xs[i];
      final bottom = size.height * 0.88;
      final top = bottom - size.height * 0.74 * v;
      canvas.drawLine(Offset(x, bottom), Offset(x, top), p);
    }
  }

  @override
  bool shouldRepaint(covariant _LiveEqPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.color != color;
}

/// Custom vector dress-up hanger icon for Bilibili Theme Skin Center.
class BiliHangerIcon extends StatelessWidget {
  final Color color;
  final double size;

  const BiliHangerIcon({super.key, required this.color, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HangerPainter(color),
    );
  }
}

class _HangerPainter extends CustomPainter {
  final Color color;
  _HangerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final hook = Path()
      ..moveTo(s * 0.42, s * 0.25)
      ..quadraticBezierTo(s * 0.42, s * 0.14, s * 0.51, s * 0.14)
      ..quadraticBezierTo(s * 0.60, s * 0.14, s * 0.60, s * 0.23)
      ..quadraticBezierTo(s * 0.60, s * 0.30, s * 0.50, s * 0.36);
    canvas.drawPath(hook, p);
    final body = Path()
      ..moveTo(s * 0.50, s * 0.36)
      ..lineTo(s * 0.15, s * 0.67)
      ..quadraticBezierTo(s * 0.10, s * 0.74, s * 0.19, s * 0.76)
      ..lineTo(s * 0.81, s * 0.76)
      ..quadraticBezierTo(s * 0.90, s * 0.74, s * 0.85, s * 0.67)
      ..close();
    canvas.drawPath(body, p);
  }

  @override
  bool shouldRepaint(covariant _HangerPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Snappy (820ms) playful Bilibili vector small-TV loading indicator.
class BiliTvLoadingIndicator extends StatefulWidget {
  final double size;
  final String? label;

  const BiliTvLoadingIndicator({super.key, this.size = 42, this.label});

  @override
  State<BiliTvLoadingIndicator> createState() => _BiliTvLoadingIndicatorState();
}

class _BiliTvLoadingIndicatorState extends State<BiliTvLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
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
    final primary = Theme.of(context).colorScheme.primary;
    final reduce = BiliMotion.reduceMotion(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final t = reduce ? 0.0 : _ctrl.value;
              return CustomPaint(
                size: Size(widget.size * 1.15, widget.size),
                painter: _TvLoadingPainter(phase: t, color: primary),
              );
            },
          ),
        ),
        if (widget.label != null) ...[
          const SizedBox(height: 8),
          Text(
            widget.label!,
            style: BiliTheme.textStyle(
              fontSize: 12.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _TvLoadingPainter extends CustomPainter {
  final double phase;
  final Color color;

  _TvLoadingPainter({required this.phase, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bob = math.sin(phase * 2 * math.pi) * (h * 0.045);
    final wiggle = math.sin(phase * 2 * math.pi) * (w * 0.032);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.08
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate(0, bob);

    canvas.drawLine(
      Offset(w * 0.27 + wiggle, h * 0.12),
      Offset(w * 0.42, h * 0.28),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.73 - wiggle, h * 0.12),
      Offset(w * 0.58, h * 0.28),
      stroke,
    );

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.28, w * 0.76, h * 0.56),
      Radius.circular(h * 0.18),
    );
    canvas.drawRRect(body, stroke);

    final dotPaint = Paint()..color = BiliTheme.biliBlue;
    for (int i = 0; i < 3; i++) {
      final p = (phase + i * 0.22) % 1.0;
      final dy = -math.sin(p * math.pi) * (h * 0.095);
      canvas.drawCircle(
        Offset(w * (0.34 + i * 0.16), h * 0.58 + dy),
        h * 0.048,
        dotPaint,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TvLoadingPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.color != color;
}

// =============================================================================
// BILIBILI SMALL-TV EMPTY / ERROR / GUEST VECTOR ILLUSTRATIONS & PARTITION ICONS
// =============================================================================

enum BiliEmptyIllustrationType {
  empty,
  networkError,
  loginRequired,
  searchEmpty,
}

/// Expressive Bilibili small-TV vector illustration replacing generic Material
/// cloud-off / bare-text empty, error, and guest-gate states across the app.
class BiliEmptyStateIllustration extends StatelessWidget {
  final BiliEmptyIllustrationType type;
  final String message;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double size;

  const BiliEmptyStateIllustration({
    super.key,
    required this.type,
    required this.message,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.size = 76,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: CustomPaint(
                size: Size(size * 1.22, size),
                painter: _BiliEmptyTvPainter(
                  type: type,
                  primary: primary,
                  muted: isDark
                      ? const Color(0xFF4A4E57)
                      : const Color(0xFFC9CCD0),
                  surface: isDark
                      ? const Color(0xFF232529)
                      : const Color(0xFFF6F7F8),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: BiliTheme.textStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                height: 1.45,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: BiliTheme.textStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: isDark
                      ? BiliTheme.darkTextMuted
                      : BiliTheme.lightTextMuted,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              BiliPressScale(
                pressedScale: 0.965,
                child: FilledButton(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    textStyle: BiliTheme.textStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BiliEmptyTvPainter extends CustomPainter {
  final BiliEmptyIllustrationType type;
  final Color primary;
  final Color muted;
  final Color surface;

  _BiliEmptyTvPainter({
    required this.type,
    required this.primary,
    required this.muted,
    required this.surface,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final outline = Paint()
      ..color = type == BiliEmptyIllustrationType.loginRequired ? primary : muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.048
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Soft backdrop oval
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.88),
        width: w * 0.68,
        height: h * 0.14,
      ),
      Paint()..color = muted.withValues(alpha: 0.22),
    );

    // Antennas
    canvas.drawLine(Offset(w * 0.28, h * 0.10), Offset(w * 0.42, h * 0.26), outline);
    canvas.drawLine(Offset(w * 0.72, h * 0.10), Offset(w * 0.58, h * 0.26), outline);

    // TV chassis
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.26, w * 0.72, h * 0.54),
      Radius.circular(h * 0.14),
    );
    canvas.drawRRect(body, Paint()..color = surface);
    canvas.drawRRect(body, outline);

    // Expression based on state
    final face = Paint()
      ..color = type == BiliEmptyIllustrationType.networkError
          ? primary
          : outline.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.046
      ..strokeCap = StrokeCap.round;

    switch (type) {
      case BiliEmptyIllustrationType.networkError:
        // Dizzy X X eyes + wavy frown
        for (final cx in [w * 0.36, w * 0.64]) {
          canvas.drawLine(Offset(cx - 5, h * 0.45), Offset(cx + 5, h * 0.55), face);
          canvas.drawLine(Offset(cx + 5, h * 0.45), Offset(cx - 5, h * 0.55), face);
        }
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.40, h * 0.67)
            ..quadraticBezierTo(w * 0.50, h * 0.60, w * 0.60, h * 0.67),
          face,
        );
      case BiliEmptyIllustrationType.loginRequired:
        // Cute winking TV
        canvas.drawLine(Offset(w * 0.35, h * 0.45), Offset(w * 0.35, h * 0.55), face);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.58, h * 0.50)
            ..quadraticBezierTo(w * 0.64, h * 0.44, w * 0.70, h * 0.50),
          face,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.41, h * 0.63)
            ..quadraticBezierTo(w * 0.455, h * 0.69, w * 0.50, h * 0.63)
            ..quadraticBezierTo(w * 0.545, h * 0.69, w * 0.59, h * 0.63),
          face,
        );
      case BiliEmptyIllustrationType.searchEmpty:
        // Curious wide O O eyes + small magnifying glass badge
        canvas.drawCircle(Offset(w * 0.36, h * 0.50), h * 0.05, face);
        canvas.drawCircle(Offset(w * 0.64, h * 0.50), h * 0.05, face);
        canvas.drawLine(Offset(w * 0.44, h * 0.65), Offset(w * 0.56, h * 0.65), face);
        final glass = Paint()
          ..color = BiliTheme.biliBlue
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.045
          ..strokeCap = StrokeCap.round;
        canvas.drawCircle(Offset(w * 0.80, h * 0.70), h * 0.11, Paint()..color = surface);
        canvas.drawCircle(Offset(w * 0.80, h * 0.70), h * 0.11, glass);
        canvas.drawLine(Offset(w * 0.88, h * 0.78), Offset(w * 0.95, h * 0.86), glass);
      case BiliEmptyIllustrationType.empty:
        // Calm sleepy - - eyes + tiny dot mouth
        canvas.drawLine(Offset(w * 0.31, h * 0.50), Offset(w * 0.41, h * 0.50), face);
        canvas.drawLine(Offset(w * 0.59, h * 0.50), Offset(w * 0.69, h * 0.50), face);
        canvas.drawLine(Offset(w * 0.45, h * 0.65), Offset(w * 0.55, h * 0.65), face);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliEmptyTvPainter oldDelegate) =>
      oldDelegate.type != type ||
      oldDelegate.primary != primary ||
      oldDelegate.muted != muted;
}

/// Branded geometric vector emblems for Bilibili's 16 partitions (replaces generic Material icons).
class BiliPartitionVectorIcon extends StatelessWidget {
  final int rid;
  final Color color;
  final double size;

  const BiliPartitionVectorIcon({
    super.key,
    required this.rid,
    required this.color,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BiliPartitionPainter(rid: rid, color: color),
    );
  }
}

class _BiliPartitionPainter extends CustomPainter {
  final int rid;
  final Color color;
  _BiliPartitionPainter({required this.rid, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.092
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    switch (rid) {
      case 1: // 动画 — sparkles star
        final star = Path()
          ..moveTo(s * 0.5, s * 0.12)
          ..quadraticBezierTo(s * 0.5, s * 0.5, s * 0.88, s * 0.5)
          ..quadraticBezierTo(s * 0.5, s * 0.5, s * 0.5, s * 0.88)
          ..quadraticBezierTo(s * 0.5, s * 0.5, s * 0.12, s * 0.5)
          ..quadraticBezierTo(s * 0.5, s * 0.5, s * 0.5, s * 0.12);
        canvas.drawPath(star, p);
      case 3: // 音乐 — beamed eighth note
        canvas.drawCircle(Offset(s * 0.30, s * 0.72), s * 0.11, p);
        canvas.drawCircle(Offset(s * 0.70, s * 0.64), s * 0.11, p);
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.41, s * 0.72)
            ..lineTo(s * 0.41, s * 0.24)
            ..lineTo(s * 0.81, s * 0.16)
            ..lineTo(s * 0.81, s * 0.64),
          p,
        );
      case 4: // 游戏 — gamepad
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.12, s * 0.28, s * 0.76, s * 0.46),
            Radius.circular(s * 0.20),
          ),
          p,
        );
        canvas.drawLine(Offset(s * 0.28, s * 0.51), Offset(s * 0.42, s * 0.51), p);
        canvas.drawLine(Offset(s * 0.35, s * 0.44), Offset(s * 0.35, s * 0.58), p);
        canvas.drawCircle(Offset(s * 0.64, s * 0.46), s * 0.045, fill);
        canvas.drawCircle(Offset(s * 0.72, s * 0.55), s * 0.045, fill);
      case 36: // 知识 — graduation/book
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.14, s * 0.38)
            ..lineTo(s * 0.50, s * 0.20)
            ..lineTo(s * 0.86, s * 0.38)
            ..lineTo(s * 0.50, s * 0.56)
            ..close(),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.26, s * 0.46)
            ..lineTo(s * 0.26, s * 0.70)
            ..quadraticBezierTo(s * 0.50, s * 0.82, s * 0.74, s * 0.70)
            ..lineTo(s * 0.74, s * 0.46),
          p,
        );
      case 188: // 科技 — chip/CPU
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.26, s * 0.26, s * 0.48, s * 0.48),
            Radius.circular(s * 0.10),
          ),
          p,
        );
        for (final t in [0.38, 0.62]) {
          canvas.drawLine(Offset(s * t, s * 0.14), Offset(s * t, s * 0.26), p);
          canvas.drawLine(Offset(s * t, s * 0.74), Offset(s * t, s * 0.86), p);
          canvas.drawLine(Offset(s * 0.14, s * t), Offset(s * 0.26, s * t), p);
          canvas.drawLine(Offset(s * 0.74, s * t), Offset(s * 0.86, s * t), p);
        }
      case 119: // 鬼畜 — lightning wave
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.14, s * 0.54)
            ..lineTo(s * 0.34, s * 0.24)
            ..lineTo(s * 0.50, s * 0.76)
            ..lineTo(s * 0.68, s * 0.30)
            ..lineTo(s * 0.86, s * 0.54),
          p,
        );
      case 211: // 美食 — bowl + steam
        canvas.drawArc(
          Rect.fromLTWH(s * 0.16, s * 0.34, s * 0.68, s * 0.48),
          0,
          math.pi,
          false,
          p,
        );
        canvas.drawLine(Offset(s * 0.16, s * 0.56), Offset(s * 0.84, s * 0.56), p);
        canvas.drawLine(Offset(s * 0.38, s * 0.22), Offset(s * 0.38, s * 0.38), p);
        canvas.drawLine(Offset(s * 0.62, s * 0.22), Offset(s * 0.62, s * 0.38), p);
      case 181: // 影视 — clapperboard
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.14, s * 0.22, s * 0.72, s * 0.58),
            Radius.circular(s * 0.12),
          ),
          p,
        );
        canvas.drawLine(Offset(s * 0.14, s * 0.42), Offset(s * 0.86, s * 0.42), p);
        canvas.drawLine(Offset(s * 0.36, s * 0.22), Offset(s * 0.46, s * 0.42), p);
        canvas.drawLine(Offset(s * 0.60, s * 0.22), Offset(s * 0.70, s * 0.42), p);
      default: // Clean Bilibili rounded TV / channel emblem for remaining partitions
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.14, s * 0.22, s * 0.72, s * 0.56),
            Radius.circular(s * 0.16),
          ),
          p,
        );
        final tri = Path()
          ..moveTo(s * 0.43, s * 0.38)
          ..lineTo(s * 0.64, s * 0.50)
          ..lineTo(s * 0.43, s * 0.62)
          ..close();
        canvas.drawPath(tri, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _BiliPartitionPainter oldDelegate) =>
      oldDelegate.rid != rid || oldDelegate.color != color;
}
