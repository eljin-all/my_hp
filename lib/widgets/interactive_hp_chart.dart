import 'package:flutter/material.dart';

import 'hp_chart_painter.dart';

class InteractiveHpChart extends StatefulWidget {
  final List<Map<String, dynamic>> history;
  final int currentHp;
  final int maxHp;
  final ValueChanged<int>? onPointSelected;

  const InteractiveHpChart({
    super.key,
    required this.history,
    required this.currentHp,
    required this.maxHp,
    this.onPointSelected,
  });

  @override
  State<InteractiveHpChart> createState() => _InteractiveHpChartState();
}

class _InteractiveHpChartState extends State<InteractiveHpChart> {
  int? _hoveredIndex;

  @override
  void didUpdateWidget(covariant InteractiveHpChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.history != widget.history &&
        (_hoveredIndex ?? 0) >= widget.history.length) {
      _hoveredIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.history.length < 2) {
      return Center(
        child: Text(
          'Добавь ещё одну запись, чтобы увидеть динамику',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.55),
              ),
          textAlign: TextAlign.center,
        ),
      );
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          onTapUp: (details) => _handleTap(
            details.localPosition,
            constraints.biggest,
          ),
          child: CustomPaint(
            painter: HpChartPainter(
              history: widget.history,
              currentHp: widget.currentHp,
              maxHp: widget.maxHp,
              hoveredIndex: _hoveredIndex,
              lineColor: colorScheme.primary,
              pointColor: colorScheme.primary,
              gridColor: colorScheme.onSurface,
              textColor: colorScheme.onSurface,
              fillGradientColors: [
                colorScheme.primary.withValues(alpha: 0.22),
                colorScheme.primary.withValues(alpha: 0.02),
              ],
            ),
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }

  void _handleTap(Offset localPosition, Size size) {
    const paddingLeft = 38.0;
    const paddingRight = 12.0;
    final chartWidth = size.width - paddingLeft - paddingRight;
    if (chartWidth <= 0) return;

    final times = widget.history
        .map((e) => DateTime.tryParse(e['time'] as String? ?? ''))
        .whereType<DateTime>()
        .toList();
    if (times.length != widget.history.length || times.length < 2) return;

    final minTime = times.first.millisecondsSinceEpoch;
    final maxTime = times.last.millisecondsSinceEpoch;
    final timeRange = (maxTime - minTime).toDouble();
    if (timeRange <= 0) return;

    int? closestIndex;
    var minDistance = double.infinity;

    for (var i = 0; i < times.length; i++) {
      final t = times[i].millisecondsSinceEpoch;
      final x = paddingLeft + ((t - minTime) / timeRange) * chartWidth;
      final distance = (x - localPosition.dx).abs();
      if (distance < minDistance && distance < 26) {
        minDistance = distance;
        closestIndex = i;
      }
    }

    setState(() => _hoveredIndex = closestIndex);
    if (closestIndex != null) {
      widget.onPointSelected?.call(closestIndex);
    }
  }
}
