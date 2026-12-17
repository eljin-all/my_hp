import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:project_hp/core/theme/app_theme.dart';

class HpRing extends StatelessWidget {
  final int currentHp;
  final int maxHp;
  final double size;
  final Widget? child;

  const HpRing({
    super.key,
    required this.currentHp,
    required this.maxHp,
    this.size = 154,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final progress = maxHp <= 0 ? 0.0 : (currentHp / maxHp).clamp(0.0, 1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = _colorFor(progress);

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          return CustomPaint(
            painter: _RingPainter(
              progress: value,
              color: color,
              trackColor: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.white.withValues(alpha: 0.55),
            ),
            child: Center(child: child),
          );
        },
      ),
    );
  }

  Color _colorFor(double progress) {
    if (progress > 0.7) return AppPalette.mint;
    if (progress > 0.4) return AppPalette.amber;
    return AppPalette.danger;
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 9;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    if (progress <= 0) return;

    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      glow,
    );

    final gradient = SweepGradient(
      startAngle: -math.pi / 2,
      endAngle: math.pi * 1.5,
      colors: [
        color.withValues(alpha: 0.55),
        color,
        Color.lerp(color, Colors.white, 0.35) ?? color,
      ],
      stops: const [0, 0.55, 1],
    ).createShader(rect);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..shader = gradient;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      arc,
    );

    // Маленький блик на конце дуги.
    final angle = -math.pi / 2 + math.pi * 2 * progress;
    final end = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    canvas.drawCircle(
      end,
      3.6,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}
