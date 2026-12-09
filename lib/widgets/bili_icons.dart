import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';

enum BiliNavIconType { home, shorts, dynamic, partition, message, mine }

/// Custom Bilibili-authentic vector sidebar icons (outlined when idle, filled when active)
/// with restrained Emil-grade vector animations (e.g., Windmill spin on Dynamic tab select).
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
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void didUpdateWidget(covariant BiliNavVectorIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _ctrl.forward(from: 0);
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
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = reduce ? 1.0 : BiliMotion.easeOut.transform(_ctrl.value);
        final scale = (!reduce && _ctrl.isAnimating)
            ? (1.0 - math.sin(t * math.pi) * 0.08 + math.sin(t * math.pi * 2) * 0.04)
            : 1.0;
        final spinAngle =
            (!reduce && widget.type == BiliNavIconType.dynamic && _ctrl.isAnimating)
                ? t * math.pi
                : 0.0;

        return Transform.scale(
          scale: scale,
          child: Transform.rotate(
            angle: spinAngle,
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _BiliNavIconPainter(
                type: widget.type,
                active: widget.active,
                color: widget.color,
              ),
            ),
          ),
        );
      },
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

  /// Authentic rounded Bilibili Home house icon.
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
      // Clean white smiling door pill cutout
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

  /// Authentic Bilibili vertical Story/Shorts play frame icon.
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

  /// Iconic Bilibili 4-blade Windmill (风车) Dynamics icon!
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

    // Center pivot dot
    canvas.drawCircle(
      Offset(cx, cy),
      s * 0.085,
      Paint()..color = active ? Colors.white : color,
    );
  }

  /// Iconic Bilibili Channel/Partition 2x2 grid with rotated diamond accent.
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
    // Top-right rotated diamond (signature Bilibili channel motif)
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

  /// Bilibili rounded message bubble icon.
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

  /// Bilibili "我的" small-TV smiling profile icon.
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
    // Hook
    final hook = Path()
      ..moveTo(s * 0.42, s * 0.25)
      ..quadraticBezierTo(s * 0.42, s * 0.14, s * 0.51, s * 0.14)
      ..quadraticBezierTo(s * 0.60, s * 0.14, s * 0.60, s * 0.23)
      ..quadraticBezierTo(s * 0.60, s * 0.30, s * 0.50, s * 0.36);
    canvas.drawPath(hook, p);
    // Hanger triangle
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

/// Playful Bilibili vector small-TV loading indicator (replaces generic Material spinner).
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
      duration: const Duration(milliseconds: 1100),
    )..repeat();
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
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = reduce ? 0.0 : _ctrl.value;
            return CustomPaint(
              size: Size(widget.size * 1.15, widget.size),
              painter: _TvLoadingPainter(phase: t, color: primary),
            );
          },
        ),
        if (widget.label != null) ...[
          const SizedBox(height: 8),
          Text(
            widget.label!,
            style: TextStyle(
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
    final bob = math.sin(phase * 2 * math.pi) * (h * 0.04);
    final wiggle = math.sin(phase * 2 * math.pi) * (w * 0.03);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.08
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate(0, bob);

    // Wiggling antennas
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

    // Rounded TV body
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.28, w * 0.76, h * 0.56),
      Radius.circular(h * 0.18),
    );
    canvas.drawRRect(body, stroke);

    // 3 bouncing wave dots inside the TV screen
    final dotPaint = Paint()..color = BiliTheme.biliBlue;
    for (int i = 0; i < 3; i++) {
      final p = (phase + i * 0.22) % 1.0;
      final dy = -math.sin(p * math.pi) * (h * 0.09);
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
