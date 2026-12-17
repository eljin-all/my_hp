import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/calendar/domain/services/health_calendar.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/diary/presentation/widgets/diary_entry_sheet.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';

class HealthCalendarScreen extends ConsumerStatefulWidget {
  const HealthCalendarScreen({super.key});

  @override
  ConsumerState<HealthCalendarScreen> createState() =>
      _HealthCalendarScreenState();
}

class _HealthCalendarScreenState extends ConsumerState<HealthCalendarScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);

  static const _monthNames = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];

  Future<void> _openDay(CalendarDaySummary day) async {
    final canAdd = HealthCalendar.canAddEntryForDate(day.date, DateTime.now());
    final pickedDate = await showGlassSheet<DateTime>(
      context,
      builder: (_) => _DayDetailsSheet(day: day, canAddEntry: canAdd),
    );
    if (pickedDate == null || !mounted) return;
    final saved = await showGlassSheet<bool>(
      context,
      builder: (_) => DiaryEntrySheet(date: pickedDate),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Запись добавлена в дневник')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diary = ref.watch(diaryProvider).valueOrNull ?? const <DiaryEntry>[];
    final hpHistory =
        ref.watch(hpHistoryProvider).valueOrNull ?? const <HpRecord>[];
    final data = HealthCalendar.buildMonth(
      year: _month.year,
      month: _month.month,
      diary: diary,
      hpHistory: hpHistory,
    );
    final today = DateTime.now();
    final cells = data.leadingEmpty + data.daysInMonth + data.trailingEmpty;

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: 'Календарь здоровья',
              subtitle: 'Дни с записями, настроением и HP',
              onBack: () => Navigator.pop(context),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlassContainer(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    child: Row(
                      children: [
                        GlassIconButton(
                          icon: Icons.chevron_left_rounded,
                          tooltip: 'Предыдущий месяц',
                          onTap: () => setState(() {
                            _month = HealthCalendar.shiftMonth(_month, -1);
                          }),
                        ),
                        Expanded(
                          child: Text(
                            '${_monthNames[_month.month - 1]} ${_month.year}',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        GlassIconButton(
                          icon: Icons.chevron_right_rounded,
                          tooltip: 'Следующий месяц',
                          onTap: () => setState(() {
                            _month = HealthCalendar.shiftMonth(_month, 1);
                          }),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (final label in const [
                        'Пн',
                        'Вт',
                        'Ср',
                        'Чт',
                        'Пт',
                        'Сб',
                        'Вс',
                      ])
                        Expanded(
                          child: Center(
                            child: Text(
                              label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.45),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: cells,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      childAspectRatio: 0.82,
                    ),
                    itemBuilder: (context, index) {
                      final dayIndex = index - data.leadingEmpty;
                      if (dayIndex < 0 || dayIndex >= data.days.length) {
                        return const SizedBox.shrink();
                      }
                      final day = data.days[dayIndex];
                      final isToday = day.date.year == today.year &&
                          day.date.month == today.month &&
                          day.date.day == today.day;
                      return _CalendarDayCell(
                        day: day,
                        isToday: isToday,
                        onTap: () => _openDay(day),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _LegendDot(color: AppPalette.mint, label: 'HP есть'),
                      const SizedBox(width: 14),
                      _LegendDot(color: AppPalette.pink, label: 'Дневник'),
                      const SizedBox(width: 14),
                      _LegendDot(color: AppPalette.primary, label: 'Сегодня'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  final CalendarDaySummary day;
  final bool isToday;
  final VoidCallback onTap;

  const _CalendarDayCell({
    required this.day,
    required this.isToday,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = day.latestEntry;
    final hp = day.lastHp;
    final hasData = day.hasData;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        decoration: BoxDecoration(
          color: hasData
              ? AppPalette.primary.withValues(alpha: 0.13)
              : Colors.white.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.04 : 0.28,
                ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isToday
                ? AppPalette.primary
                : Colors.white.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.08 : 0.55,
                  ),
            width: isToday ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              '${day.date.day}',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: isToday ? AppPalette.primary : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            if (entry != null)
              Text(
                entry.moodEmoji,
                style: const TextStyle(fontSize: 15),
              )
            else
              const SizedBox(height: 18),
            const Spacer(),
            if (hp != null)
              Text(
                '$hp',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: hp <= 30
                      ? AppPalette.danger
                      : hp <= 60
                          ? AppPalette.amber
                          : AppPalette.mint,
                ),
              )
            else
              const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _DayDetailsSheet extends StatelessWidget {
  final CalendarDaySummary day;
  final bool canAddEntry;

  const _DayDetailsSheet({
    required this.day,
    required this.canAddEntry,
  });

  String _dateLabel() {
    const months = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    return '${day.date.day} ${months[day.date.month - 1]} ${day.date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Text(
          _dateLabel(),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        if (day.entries.isEmpty && day.hpRecords.isEmpty)
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Text(
              'В этот день нет записей.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        if (day.entries.isNotEmpty) ...[
          Text(
            'Дневник',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          ...day.entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassContainer(
                padding: const EdgeInsets.all(14),
                borderRadius: BorderRadius.circular(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.moodEmoji, style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry.moodLabel} · энергия ${entry.energy}/5 · '
                            'сон ${entry.sleepHours.toStringAsFixed(1)} ч',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (entry.note.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              entry.note,
                              style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.35,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (day.hpRecords.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'HP за день',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final record in day.hpRecords)
                GlassPill(
                  label: '${record.hp} HP · '
                      '${record.time.hour.toString().padLeft(2, '0')}:'
                      '${record.time.minute.toString().padLeft(2, '0')}',
                  icon: Icons.favorite_rounded,
                  color: record.hp <= 30
                      ? AppPalette.danger
                      : record.hp <= 60
                          ? AppPalette.amber
                          : AppPalette.mint,
                ),
            ],
          ),
        ],
        if (canAddEntry) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              label: 'Добавить запись за этот день',
              icon: Icons.add_rounded,
              onTap: () => Navigator.pop(context, day.date),
            ),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}
