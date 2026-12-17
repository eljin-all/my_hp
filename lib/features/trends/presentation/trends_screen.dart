import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/trends/domain/entities/trend_report.dart';
import 'package:project_hp/features/trends/domain/services/trend_analytics.dart';

class TrendsScreen extends ConsumerStatefulWidget {
  const TrendsScreen({super.key});

  @override
  ConsumerState<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends ConsumerState<TrendsScreen> {
  int _periodIndex = 0;

  int get _days => _periodIndex == 0 ? 7 : 30;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diaryAsync = ref.watch(diaryProvider);
    final hpAsync = ref.watch(hpHistoryProvider);
    final loading = (!diaryAsync.hasValue && diaryAsync.isLoading) ||
        (!hpAsync.hasValue && hpAsync.isLoading);

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: 'Тренды',
              subtitle: 'Средние значения и наблюдения за период',
              onBack: () => Navigator.pop(context),
            ),
          ),
          if (loading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
                child: Builder(
                  builder: (context) {
                    final diary = diaryAsync.valueOrNull ?? const [];
                    final hp = hpAsync.valueOrNull ?? const [];
                    final report = TrendAnalytics.build(
                      diary: diary,
                      hpHistory: hp,
                      days: _days,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            GlassChip(
                              label: '7 дней',
                              selected: _periodIndex == 0,
                              onTap: () => setState(() => _periodIndex = 0),
                            ),
                            const SizedBox(width: 8),
                            GlassChip(
                              label: '30 дней',
                              selected: _periodIndex == 1,
                              onTap: () => setState(() => _periodIndex = 1),
                            ),
                            const Spacer(),
                            Text(
                              'Записей: ${report.diaryEntriesCount}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.45),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final width = (constraints.maxWidth - 10) / 2;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                _MetricCard(
                                  width: width,
                                  title: 'Настроение',
                                  icon: Icons.mood_rounded,
                                  color: AppPalette.pink,
                                  unit: 'из 5',
                                  series: report.mood,
                                  decimals: 1,
                                ),
                                _MetricCard(
                                  width: width,
                                  title: 'Энергия',
                                  icon: Icons.bolt_rounded,
                                  color: AppPalette.amber,
                                  unit: 'из 5',
                                  series: report.energy,
                                  decimals: 1,
                                ),
                                _MetricCard(
                                  width: width,
                                  title: 'Сон',
                                  icon: Icons.bedtime_rounded,
                                  color: AppPalette.primary,
                                  unit: 'ч',
                                  series: report.sleep,
                                  decimals: 1,
                                ),
                                _MetricCard(
                                  width: width,
                                  title: 'HP',
                                  icon: Icons.favorite_rounded,
                                  color: AppPalette.mint,
                                  unit: 'ед.',
                                  series: report.hp,
                                  decimals: 0,
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Наблюдения',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (report.insights.isEmpty)
                          GlassContainer(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.lightbulb_outline_rounded,
                                  size: 20,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.45),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    report.hasAnyData
                                        ? 'Пока недостаточно данных для закономерностей. '
                                            'Добавляйте записи дневника и замеры HP.'
                                        : 'Пока нет данных за этот период. '
                                            'Запишите день или измените здоровье.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      height: 1.4,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.58),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ...report.insights.map(
                            (insight) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _InsightCard(insight: insight),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          'Наблюдения носят информационный характер и не являются '
                          'медицинскими выводами.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.4),
                            height: 1.35,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final double width;
  final String title;
  final IconData icon;
  final Color color;
  final String unit;
  final TrendSeries series;
  final int decimals;

  const _MetricCard({
    required this.width,
    required this.title,
    required this.icon,
    required this.color,
    required this.unit,
    required this.series,
    required this.decimals,
  });

  String _format(double value) {
    final text = value.toStringAsFixed(decimals);
    return text.replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final average = series.average;
    final delta = series.delta;
    return SizedBox(
      width: width,
      child: GlassContainer(
        padding: const EdgeInsets.all(14),
        borderRadius: BorderRadius.circular(24),
        tint: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: 0.65),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              average == null ? '—' : '${_format(average)} $unit',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              delta == null
                  ? 'нет сравнения'
                  : '${delta >= 0 ? '+' : '−'}${_format(delta.abs())} к прошлому',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: delta == null
                    ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
                    : delta >= 0
                        ? AppPalette.mint
                        : AppPalette.amber,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              width: double.infinity,
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: series.values,
                  color: color,
                  gridColor: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  final TrendInsight insight;

  const _InsightCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, Color color) = switch (insight.type) {
      TrendInsightType.positive => (Icons.trending_up_rounded, AppPalette.mint),
      TrendInsightType.attention =>
        (Icons.warning_amber_rounded, AppPalette.amber),
      TrendInsightType.info =>
        (Icons.lightbulb_outline_rounded, AppPalette.primary),
    };
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  insight.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  insight.text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.35,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double?> values;
  final Color color;
  final Color gridColor;

  _SparklinePainter({
    required this.values,
    required this.color,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final nonNull = values.whereType<double>().toList();
    if (nonNull.length < 2 || values.length < 2) {
      final paint = Paint()
        ..color = gridColor.withValues(alpha: 0.1)
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
      return;
    }
    final minValue = nonNull.reduce((a, b) => a < b ? a : b);
    final maxValue = nonNull.reduce((a, b) => a > b ? a : b);
    final range = (maxValue - minValue).abs() < 0.001
        ? 1.0
        : maxValue - minValue;
    const pad = 4.0;
    final width = size.width;
    final height = size.height;
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) continue;
      final x = values.length == 1 ? width / 2 : i / (values.length - 1) * width;
      final y = pad +
          (1 - (value - minValue) / range) * (height - pad * 2);
      points.add(Offset(x, y));
    }
    if (points.length < 2) return;

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    final fill = Path.from(path)
      ..lineTo(points.last.dx, height)
      ..lineTo(points.first.dx, height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, 0, width, height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 2.2, Paint()..color = Colors.white);
      canvas.drawCircle(point, 1.4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.color != color;
  }
}
