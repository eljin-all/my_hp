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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = progress > 0.7
        ? theme.colorScheme.primary
        : (progress > 0.4 ? AppPalette.amber : AppPalette.danger);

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
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFEEE7E5),
            ),
            child: Center(child: child),
          );
        },
      ),
    );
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

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}
