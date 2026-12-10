import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../core/theme/bili_motion.dart';
import '../core/theme/bili_theme.dart';
import '../core/utils/format_utils.dart';

/// Official Bilibili LV0-LV6 color-coded vector shield badge.
/// LV6 renders the signature red-orange gradient shield with golden lightning accent!
class BiliLevelBadge extends StatelessWidget {
  final int level;

  const BiliLevelBadge({super.key, required this.level});

  static Color colorForLevel(int lv) {
    return switch (lv) {
      <= 1 => const Color(0xFF8C919A),
      2 => const Color(0xFF3FA66F),
      3 => const Color(0xFF2F94BA),
      4 => const Color(0xFFE07834),
      5 => const Color(0xFFFF6C00),
      _ => const Color(0xFFFF3333),
    };
  }

  @override
  Widget build(BuildContext context) {
    final safeLevel = level.clamp(0, 6);
    final isLv6 = safeLevel >= 6;
    final c = colorForLevel(safeLevel);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isLv6 ? 5 : 4.5,
        vertical: 1.5,
      ),
      decoration: BoxDecoration(
        color: isLv6 ? null : c,
        gradient: isLv6
            ? const LinearGradient(
                colors: [Color(0xFFFF4D2D), Color(0xFFFF1E56)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        borderRadius: BorderRadius.circular(BiliTheme.rXs),
        boxShadow: isLv6
            ? [
                BoxShadow(
                  color: const Color(0xFFFF2E4D).withValues(alpha: 0.28),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'LV',
            style: BiliTheme.textStyle(
              color: Colors.white.withValues(alpha: 0.96),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              height: 1.1,
            ),
          ),
          Text(
            '$safeLevel',
            style: BiliTheme.textStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (isLv6) ...[
            const SizedBox(width: 2),
            CustomPaint(
              size: const Size(7, 9),
              painter: const _Lv6BoltPainter(),
            ),
          ],
        ],
      ),
    );
  }
}

class _Lv6BoltPainter extends CustomPainter {
  const _Lv6BoltPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.65, 0)
      ..lineTo(w * 0.12, h * 0.56)
      ..lineTo(w * 0.50, h * 0.56)
      ..lineTo(w * 0.35, h)
      ..lineTo(w * 0.90, h * 0.42)
      ..lineTo(w * 0.52, h * 0.42)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFE57F));
  }

  @override
  bool shouldRepaint(covariant _Lv6BoltPainter oldDelegate) => false;
}

/// Official Bilibili pink-to-rose linear gradient VIP pill badge.
class BiliVipBadge extends StatelessWidget {
  final String label;
  final double maxWidth;

  const BiliVipBadge({
    super.key,
    this.label = '大会员',
    this.maxWidth = 104,
  });

  @override
  Widget build(BuildContext context) {
    final text = FormatUtils.safeText(label, '大会员');
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF6699), Color(0xFFFB7299), Color(0xFFFF4D88)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: BiliTheme.textStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Authentic hollow/filled compact UP micro-badge seen on bilibili.com cards & comments.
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
        borderRadius: BorderRadius.circular(BiliTheme.rXs),
      ),
      child: Text(
        'UP',
        maxLines: 1,
        style: BiliTheme.textStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : base,
          letterSpacing: 0.1,
          height: 1.15,
        ),
      ),
    );
  }
}

/// Official Bilibili outlined pink `置顶` comment badge.
class BiliPinnedTag extends StatelessWidget {
  const BiliPinnedTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: BiliTheme.biliPink, width: 1.0),
        borderRadius: BorderRadius.circular(BiliTheme.rXs),
      ),
      child: Text(
        '置顶',
        style: BiliTheme.textStyle(
          color: BiliTheme.biliPink,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.15,
        ),
      ),
    );
  }
}

/// Official Bilibili `热评` hot comment highlight badge.
class BiliHotCommentTag extends StatelessWidget {
  const BiliHotCommentTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFFF6699).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(BiliTheme.rXs),
      ),
      child: Text(
        '热评',
        style: BiliTheme.textStyle(
          color: BiliTheme.biliPink,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.15,
        ),
      ),
    );
  }
}

/// Interactive blinking Bilibili small-TV vector emblem!
/// Plays a quick playful blink on mount (only when interactive / [blinkOnMount])
/// or whenever tapped. Decorative instances spawn zero timers or controllers.
class BiliTvMark extends StatefulWidget {
  final double size;
  final Color color;
  final VoidCallback? onTap;
  final bool? blinkOnMount;

  const BiliTvMark({
    super.key,
    this.size = 28,
    this.color = BiliTheme.biliPink,
    this.onTap,
    this.blinkOnMount,
  });

  @override
  State<BiliTvMark> createState() => _BiliTvMarkState();
}

class _BiliTvMarkState extends State<BiliTvMark>
    with SingleTickerProviderStateMixin {
  AnimationController? _blinkCtrl;
  Timer? _mountBlinkTimer;

  bool get _shouldBlinkOnMount => widget.blinkOnMount ?? (widget.onTap != null);

  AnimationController _ensureController() {
    return _blinkCtrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
  }

  @override
  void initState() {
    super.initState();
    if (_shouldBlinkOnMount) {
      _ensureController();
      _mountBlinkTimer = Timer(const Duration(milliseconds: 450), () {
        if (mounted && !BiliMotion.reduceMotion(context)) {
          _blinkCtrl?.forward(from: 0);
        }
      });
    }
  }

  @override
  void dispose() {
    _mountBlinkTimer?.cancel();
    _blinkCtrl?.dispose();
    super.dispose();
  }

  void triggerBlink() {
    if (!mounted || BiliMotion.reduceMotion(context)) return;
    final created = _blinkCtrl == null;
    final ctrl = _ensureController();
    if (created) {
      setState(() {});
    }
    ctrl.forward(from: 0);
  }

  void _handleTap() {
    triggerBlink();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = BiliMotion.reduceMotion(context);
    final ctrl = _blinkCtrl;
    final child = RepaintBoundary(
      child: ctrl == null
          ? CustomPaint(
              size: Size(widget.size * 1.14, widget.size),
              painter: _BiliTvMarkPainter(color: widget.color, blink: 0),
            )
          : AnimatedBuilder(
              animation: ctrl,
              builder: (context, _) {
                final blink = reduce ? 0.0 : math.sin(ctrl.value * math.pi);
                return CustomPaint(
                  size: Size(widget.size * 1.14, widget.size),
                  painter: _BiliTvMarkPainter(color: widget.color, blink: blink),
                );
              },
            ),
    );

    if (widget.onTap == null) {
      return ExcludeSemantics(child: child);
    }

    return Semantics(
      button: true,
      label: '返回首页',
      onTap: _handleTap,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _handleTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: child,
        ),
      ),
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

    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.09, h * 0.27, w * 0.82, h * 0.59),
      Radius.circular(h * 0.18),
    );
    canvas.drawRRect(body, stroke);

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

/// Official-style `bilibili` brand header logo mark (small-TV + custom rounded-stroke `bilibili` vector wordmark).
class BiliBrandLogo extends StatefulWidget {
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
  State<BiliBrandLogo> createState() => _BiliBrandLogoState();
}

class _BiliBrandLogoState extends State<BiliBrandLogo> {
  final GlobalKey<_BiliTvMarkState> _tvKey = GlobalKey<_BiliTvMarkState>();

  void _handleTap() {
    _tvKey.currentState?.triggerBlink();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final wordmarkHeight = (widget.iconSize * 0.74).clamp(16.0, 26.0);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (widget.showTvIcon) ...[
          BiliTvMark(
            key: _tvKey,
            size: widget.iconSize,
            color: widget.color,
            blinkOnMount: widget.onTap != null,
          ),
          const SizedBox(width: 8),
        ],
        CustomPaint(
          size: Size(wordmarkHeight * 3.65, wordmarkHeight),
          painter: _BiliWordmarkPainter(color: widget.color),
        ),
      ],
    );

    if (widget.onTap != null) {
      return Semantics(
        button: true,
        label: '返回首页',
        onTap: _handleTap,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _handleTap();
                return null;
              },
            ),
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleTap,
              child: content,
            ),
          ),
        ),
      );
    }
    return content;
  }
}

/// Custom rounded geometric vector `bilibili` wordmark matching official bilibili.com branding.
class _BiliWordmarkPainter extends CustomPainter {
  final Color color;
  const _BiliWordmarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final sw = h * 0.145;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = color;

    double x = sw * 0.7;
    final top = h * 0.12;
    final mid = h * 0.44;
    final bot = h * 0.86;
    final bowlW = h * 0.44;
    final gap = h * 0.20;

    void drawB() {
      canvas.drawLine(Offset(x, top), Offset(x, bot), p);
      final bowl = Path()
        ..moveTo(x, mid)
        ..lineTo(x + bowlW * 0.45, mid)
        ..cubicTo(
          x + bowlW * 1.15,
          mid,
          x + bowlW * 1.15,
          bot,
          x + bowlW * 0.45,
          bot,
        )
        ..lineTo(x, bot);
      canvas.drawPath(bowl, p);
      x += bowlW + gap * 1.08;
    }

    void drawI() {
      canvas.drawCircle(Offset(x, h * 0.21), sw * 0.56, dot);
      canvas.drawLine(Offset(x, mid), Offset(x, bot), p);
      x += gap * 1.15;
    }

    void drawL() {
      final path = Path()
        ..moveTo(x, top)
        ..lineTo(x, bot - h * 0.08)
        ..quadraticBezierTo(x, bot, x + h * 0.10, bot);
      canvas.drawPath(path, p);
      x += gap * 1.38;
    }

    // b i l i b i l i
    drawB();
    drawI();
    drawL();
    drawI();
    drawB();
    drawI();
    drawL();
    drawI();
  }

  @override
  bool shouldRepaint(covariant _BiliWordmarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
