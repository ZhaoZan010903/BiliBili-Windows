import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';

/// Official Bilibili LV0-LV6 color-coded level badge.
class BiliLevelBadge extends StatelessWidget {
  final int level;

  const BiliLevelBadge({super.key, required this.level});

  static Color colorForLevel(int lv) {
    return switch (lv) {
      <= 1 => const Color(0xFFBFBFBF),
      2 => const Color(0xFF95DDB2),
      3 => const Color(0xFF92D1E5),
      4 => const Color(0xFFFFB37C),
      5 => const Color(0xFFFF6C00),
      _ => const Color(0xFFFF0000),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = colorForLevel(level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'LV$level',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Official Bilibili VIP pill badge.
class BiliVipBadge extends StatelessWidget {
  final String label;

  const BiliVipBadge({super.key, this.label = '大会员'});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: BiliTheme.biliPink,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label.isEmpty ? '大会员' : label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
    );
  }
}

/// Authentic hollow/filled UP tag seen on bilibili.com video cards & comments.
class BiliUpTag extends StatelessWidget {
  final bool filled;
  final Color? color;

  const BiliUpTag({super.key, this.filled = false, this.color});

  @override
  Widget build(BuildContext context) {
    final base = color ??
        (filled
            ? BiliTheme.biliPink
            : (Theme.of(context).brightness == Brightness.dark
                ? BiliTheme.darkTextMuted
                : BiliTheme.lightTextMuted));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
      decoration: BoxDecoration(
        color: filled ? base : Colors.transparent,
        border: filled
            ? null
            : Border.all(color: base.withValues(alpha: 0.85), width: 1.0),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'UP',
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : base,
          height: 1.15,
        ),
      ),
    );
  }
}

/// Interactive blinking Bilibili small-TV vector emblem!
/// Plays a quick playful blink on mount or whenever tapped.
class BiliTvMark extends StatefulWidget {
  final double size;
  final Color color;
  final VoidCallback? onTap;

  const BiliTvMark({
    super.key,
    this.size = 28,
    this.color = BiliTheme.biliPink,
    this.onTap,
  });

  @override
  State<BiliTvMark> createState() => _BiliTvMarkState();
}

class _BiliTvMarkState extends State<BiliTvMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blinkCtrl;

  @override
  void initState() {
    super.initState();
    _blinkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _blinkCtrl.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _blinkCtrl.dispose();
    super.dispose();
  }

  void _triggerBlink() {
    _blinkCtrl.forward(from: 0);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    final child = AnimatedBuilder(
      animation: _blinkCtrl,
      builder: (context, _) {
        final blink = reduce ? 0.0 : math.sin(_blinkCtrl.value * math.pi);
        return CustomPaint(
          size: Size(widget.size * 1.14, widget.size),
          painter: _BiliTvMarkPainter(color: widget.color, blink: blink),
        );
      },
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: _triggerBlink, child: child),
    );
  }
}

class _BiliTvMarkPainter extends CustomPainter {
  final Color color;
  final double blink; // 0 = open eyes, 1 = closed blink

  _BiliTvMarkPainter({required this.color, this.blink = 0});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeW = h * 0.095;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Angled antennas
    canvas.drawLine(
      Offset(w * 0.24, h * 0.11),
      Offset(w * 0.40, h * 0.27),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.76, h * 0.11),
      Offset(w * 0.60, h * 0.27),
      stroke,
    );

    // Rounded TV chassis
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.09, h * 0.27, w * 0.82, h * 0.59),
      Radius.circular(h * 0.18),
    );
    canvas.drawRRect(body, stroke);

    // Subtle feet
    canvas.drawLine(
      Offset(w * 0.26, h * 0.87),
      Offset(w * 0.22, h * 0.94),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.74, h * 0.87),
      Offset(w * 0.78, h * 0.94),
      stroke,
    );

    // Expressive eyes with smooth vector blink interpolation
    final eyePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.092
      ..strokeCap = StrokeCap.round;

    final eyeHalfH = h * 0.06 * (1.0 - blink * 0.88);
    final eyeMidY = h * 0.54;

    canvas.drawLine(
      Offset(w * 0.34, eyeMidY - eyeHalfH),
      Offset(w * 0.31, eyeMidY + eyeHalfH),
      eyePaint,
    );
    canvas.drawLine(
      Offset(w * 0.66, eyeMidY - eyeHalfH),
      Offset(w * 0.69, eyeMidY + eyeHalfH),
      eyePaint,
    );

    // Signature cute cat-smile wave
    final mouthPath = Path()
      ..moveTo(w * 0.42, h * 0.68)
      ..quadraticBezierTo(w * 0.46, h * 0.73, w * 0.50, h * 0.68)
      ..quadraticBezierTo(w * 0.54, h * 0.73, w * 0.58, h * 0.68);
    canvas.drawPath(
      mouthPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.055
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BiliTvMarkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.blink != blink;
}

/// Official-style BILIBILI brand header logo mark (small-TV + bold BILIBILI wordmark).
class BiliBrandLogo extends StatelessWidget {
  final Color color;
  final double iconSize;
  final bool showTvIcon;
  final VoidCallback? onTap;

  const BiliBrandLogo({
    super.key,
    this.color = BiliTheme.biliPink,
    this.iconSize = 26,
    this.showTvIcon = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTvIcon) ...[
          BiliTvMark(size: iconSize, color: color, onTap: onTap),
          const SizedBox(width: 8),
        ],
        Text(
          'BILIBILI',
          style: TextStyle(
            color: color,
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
            height: 1.0,
          ),
        ),
      ],
    );
  }
}
