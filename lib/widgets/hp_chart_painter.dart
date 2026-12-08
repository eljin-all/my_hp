import 'dart:math' as math;

import 'package:flutter/material.dart';

class HpChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> history;
  final int currentHp;
  final int maxHp;
  final int? hoveredIndex;
  final Color lineColor;
  final Color pointColor;
  final Color gridColor;
  final Color textColor;
  final List<Color> fillGradientColors;

  HpChartPainter({
    required this.history,
    required this.currentHp,
    required this.maxHp,
    this.hoveredIndex,
    required this.lineColor,
    required this.pointColor,
    required this.gridColor,
    required this.textColor,
    required this.fillGradientColors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (history.length < 2) return;

    const paddingLeft = 38.0;
    const paddingRight = 12.0;
    const paddingTop = 14.0;
    const paddingBottom = 30.0;

    final chartWidth = size.width - paddingLeft - paddingRight;
    final chartHeight = size.height - paddingTop - paddingBottom;
    if (chartWidth <= 0 || chartHeight <= 0 || maxHp <= 0) return;

    final times = history
        .map((e) => DateTime.tryParse(e['time'] as String? ?? ''))
        .whereType<DateTime>()
        .toList();
    if (times.length != history.length) return;

    final minTime = times.first.millisecondsSinceEpoch;
    final maxTime = times.last.millisecondsSinceEpoch;
    final timeRange = (maxTime - minTime).toDouble();
    if (timeRange <= 0) return;
    final sameDay = times.first.year == times.last.year &&
        times.first.month == times.last.month &&
        times.first.day == times.last.day;

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    // Горизонтальные линии и подписи.
    for (var i = 0; i <= 2; i++) {
      final value = (maxHp * i / 2).round();
      final y = paddingTop + chartHeight - (value / maxHp) * chartHeight;
      canvas.drawLine(
        Offset(paddingLeft, y),
        Offset(size.width - paddingRight, y),
        gridPaint,
      );
      textPainter.text = TextSpan(
        text: value.toString(),
        style: TextStyle(
          fontSize: 10,
          color: textColor.withValues(alpha: 0.55),
          fontWeight: FontWeight.w600,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(paddingLeft - textPainter.width - 8, y - 6),
      );
    }

    // Подписи дат.
    final labelStep = math.max(1, (times.length / 3).ceil());
    for (var i = 0; i < times.length; i += labelStep) {
      final t = times[i];
      final x = paddingLeft +
          ((t.millisecondsSinceEpoch - minTime) / timeRange) * chartWidth;
      final label = sameDay
          ? '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'
          : '${t.day}.${t.month}';
      textPainter.text = TextSpan(
        text: label,
        style: TextStyle(
          fontSize: 10,
          color: textColor.withValues(alpha: 0.55),
          fontWeight: FontWeight.w600,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(
          (x - textPainter.width / 2)
              .clamp(paddingLeft, size.width - paddingRight - textPainter.width),
          size.height - paddingBottom + 8,
        ),
      );
    }

    // Точки.
    final points = <Offset>[];
    for (var i = 0; i < history.length; i++) {
      final hp = ((history[i]['hp'] as num?)?.toDouble() ?? 0)
          .clamp(0, maxHp)
          .toDouble();
      final t = times[i].millisecondsSinceEpoch;
      final x = paddingLeft + ((t - minTime) / timeRange) * chartWidth;
      final y = paddingTop + chartHeight - (hp / maxHp) * chartHeight;
      points.add(Offset(x, y));
    }

    final path = _smoothPath(points);

    // Заливка под линией.
    final fillPath = Path.from(path)
      ..lineTo(points.last.dx, size.height - paddingBottom)
      ..lineTo(points.first.dx, size.height - paddingBottom)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: fillGradientColors,
      ).createShader(
        Rect.fromLTWH(
          paddingLeft,
          paddingTop,
          chartWidth,
          chartHeight,
        ),
      );
    canvas.drawPath(fillPath, fillPaint);

    // Свечение линии.
    final glowPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawPath(path, glowPaint);

    // Сама линия.
    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          lineColor.withValues(alpha: 0.65),
          lineColor,
          Color.lerp(lineColor, const Color(0xFFFFB86B), 0.4) ?? lineColor,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, 0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Точки.
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final isHovered = hoveredIndex == i;
      if (isHovered) {
        canvas.drawLine(
          Offset(point.dx, paddingTop),
          Offset(point.dx, size.height - paddingBottom),
          Paint()
            ..color = lineColor.withValues(alpha: 0.25)
            ..strokeWidth = 1,
        );
      }
      canvas.drawCircle(
        point,
        isHovered ? 6.5 : 2.8,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        point,
        isHovered ? 4.5 : 1.8,
        Paint()..color = isHovered ? lineColor : pointColor,
      );
    }
  }

  Path _smoothPath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    if (points.length < 3) {
      for (var i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }
      return path;
    }

    for (var i = 0; i < points.length - 1; i++) {
      final p0 = i == 0 ? points[i] : points[i - 1];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = i + 2 < points.length ? points[i + 2] : p2;

      final cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
      );
      final cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
      );
      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant HpChartPainter oldDelegate) {
    return oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.currentHp != currentHp ||
        oldDelegate.maxHp != maxHp ||
        oldDelegate.history != history ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.pointColor != pointColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.textColor != textColor;
  }
}
