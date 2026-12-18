import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/hp/presentation/hp_history_provider.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_builder.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_composer.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_providers.dart';

class WeeklySummaryScreen extends ConsumerStatefulWidget {
  const WeeklySummaryScreen({super.key});

  @override
  ConsumerState<WeeklySummaryScreen> createState() =>
      _WeeklySummaryScreenState();
}

class _WeeklySummaryScreenState extends ConsumerState<WeeklySummaryScreen> {
  bool _loading = false;
  WeeklySummaryResult? _aiResult;
  String? _error;
  final Set<String> _busyDays = <String>{};

  Future<WeeklySummaryInput> _loadInput() async {
    if (!ref.read(diaryProvider).hasValue) {
      await ref.read(diaryProvider.future);
    }
    if (!ref.read(hpHistoryProvider).hasValue) {
      await ref.read(hpHistoryProvider.future);
    }
    HealthState? health = ref.read(healthStateProvider).valueOrNull;
    if (health == null) {
      try {
        health = await ref.read(healthStateProvider.future);
      } catch (_) {
        health = null;
      }
    }
    final diary = ref.read(diaryProvider).requireValue;
    final hp = ref.read(hpHistoryProvider).requireValue;
    return WeeklySummaryBuilder.build(
      diary: diary,
      hpHistory: hp,
      selectedActivities: health?.selectedActivities ?? const [],
      activityParams: health?.activityParams ?? const {},
      now: ref.read(clockProvider).now(),
    );
  }

  Future<void> _generate() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final input = await _loadInput();
      if (!mounted) return;
      final useCase = ref.read(generateWeeklySummaryProvider);
      final client = ref.read(aiClientProvider);
      final result = await useCase.execute(input: input, client: client);
      if (!mounted) return;
      final planWeek = nextWeekStartOf(input.generatedAt);
      await ref
          .read(weeklyPlanProvider(planWeek).notifier)
          .saveSuggestions(result.plan);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _aiResult = result;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Не удалось собрать итоги недели: $error';
      });
    }
  }

  Future<void> _toggleDay(WeeklyPlanItem item, int dayIndex) async {
    final id = item.id;
    if (id == null) return;
    final key = '$id:$dayIndex';
    if (_busyDays.contains(key)) return;
    setState(() => _busyDays.add(key));
    try {
      await ref
          .read(weeklyPlanProvider(weekStartOf(item.weekStart)).notifier)
          .toggleDay(id, dayIndex);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сохранить отметку: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyDays.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diaryAsync = ref.watch(diaryProvider);
    final hpAsync = ref.watch(hpHistoryProvider);
    final health = ref.watch(healthStateProvider).valueOrNull;
    final now = ref.watch(clockProvider).now();
    final planWeek = nextWeekStartOf(now);
    final planAsync = ref.watch(weeklyPlanProvider(planWeek));
    final loadingData =
        (!diaryAsync.hasValue && diaryAsync.isLoading) ||
        (!hpAsync.hasValue && hpAsync.isLoading);

    return GlassScaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: GlassHeader(
              title: 'Итоги недели',
              subtitle: 'Сводка за неделю и план на следующую',
              onBack: () => Navigator.pop(context),
            ),
          ),
          if (loadingData)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 70),
                child: _buildContent(
                  context,
                  theme,
                  diary: diaryAsync.valueOrNull ?? const [],
                  hp: hpAsync.valueOrNull ?? const [],
                  health: health,
                  planAsync: planAsync,
                  now: now,
                  planWeek: planWeek,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ThemeData theme, {
    required List<DiaryEntry> diary,
    required List<HpRecord> hp,
    required HealthState? health,
    required AsyncValue<List<WeeklyPlanItem>> planAsync,
    required DateTime now,
    required DateTime planWeek,
  }) {
    final input = WeeklySummaryBuilder.build(
      diary: diary,
      hpHistory: hp,
      selectedActivities: health?.selectedActivities ?? const [],
      activityParams: health?.activityParams ?? const {},
      now: now,
    );
    final local = WeeklySummaryComposer.local(input);
    final summary = _aiResult ?? local;
    final planEnd = DateTime(planWeek.year, planWeek.month, planWeek.day + 6);
    final items = planAsync.valueOrNull ?? const <WeeklyPlanItem>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassContainer(
          padding: const EdgeInsets.all(18),
          borderRadius: BorderRadius.circular(28),
          strong: true,
          tint: AppPalette.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      summary.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        height: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  summary.usedAi
                      ? const GlassPill(
                          label: 'AI',
                          icon: Icons.auto_awesome_rounded,
                          color: AppPalette.primary,
                          filled: true,
                        )
                      : const GlassPill(
                          label: 'Локально',
                          icon: Icons.calculate_outlined,
                          color: AppPalette.mint,
                        ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${formatPlanDate(input.from)} — ${formatPlanDate(input.to)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.52),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                summary.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (summary.highlights.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final highlight in summary.highlights)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 17,
                            color: AppPalette.amber,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            highlight,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.4,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.75,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (_aiResult != null) ...[
          const SizedBox(height: 10),
          _StatusNote(status: _aiResult!.aiStatus),
        ],
        if (input.activities.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Что возвращало HP',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          GlassContainer(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            borderRadius: BorderRadius.circular(22),
            child: Column(
              children: [
                for (var i = 0; i < input.activities.length; i++) ...[
                  _ActivityImpactRow(impact: input.activities[i]),
                  if (i < input.activities.length - 1)
                    Divider(
                      height: 1,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.08,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'План на следующую неделю',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '${formatPlanDate(planWeek)} — ${formatPlanDate(planEnd)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          GlassContainer(
            padding: const EdgeInsets.all(16),
            child: Text(
              planAsync.isLoading
                  ? 'Загружаем план…'
                  : 'План пока пуст — обновите сводку.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          )
        else
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PlanItemCard(
                item: item,
                busyDays: _busyDays,
                onToggleDay: (day) => _toggleDay(item, day),
              ),
            ),
        const SizedBox(height: 4),
        if (_error != null) ...[
          GlassContainer(
            padding: const EdgeInsets.all(14),
            borderRadius: BorderRadius.circular(20),
            tint: AppPalette.danger,
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppPalette.danger,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        GlassButton(
          label: summary.usedAi ? 'Обновить с AI' : 'Собрать с AI',
          icon: Icons.auto_awesome_rounded,
          loading: _loading,
          onTap: _loading ? null : _generate,
        ),
        if (_loading) ...[
          const SizedBox(height: 8),
          Text(
            'Собираем итоги недели и план…',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'Итоги и план — не медицинские рекомендации: AI не ставит диагнозы '
          'и не назначает лечение. Отметки плана хранятся локально и входят '
          'в зашифрованный бэкап.',
          style: theme.textTheme.labelSmall?.copyWith(
            height: 1.4,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.48),
          ),
        ),
      ],
    );
  }
}

class _StatusNote extends StatelessWidget {
  final WeeklySummaryAiStatus status;

  const _StatusNote({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, Color color, String text) = switch (status) {
      WeeklySummaryAiStatus.used => (
        Icons.verified_outlined,
        AppPalette.mint,
        'Итоги сгенерированы AI по вашим данным; это не медицинское заключение.',
      ),
      WeeklySummaryAiStatus.notConfigured => (
        Icons.info_outline_rounded,
        AppPalette.primary,
        'AI не настроен — показаны локальные итоги и шаблонный план.',
      ),
      WeeklySummaryAiStatus.fallback => (
        Icons.cloud_off_rounded,
        AppPalette.amber,
        'AI недоступен — показаны локальные итоги и шаблонный план.',
      ),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              height: 1.35,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActivityImpactRow extends StatelessWidget {
  final WeeklyActivityImpact impact;

  const _ActivityImpactRow({required this.impact});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppPalette.mint.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.directions_run_rounded,
              size: 19,
              color: AppPalette.mint,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  impact.activity.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${impact.param.round()} раз в неделю'
                  '${impact.mentions > 0 ? ' · упоминаний в дневнике: ${impact.mentions}' : ''}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          GlassPill(label: '+${impact.weeklyGain} HP', color: AppPalette.mint),
        ],
      ),
    );
  }
}

class _PlanItemCard extends StatelessWidget {
  final WeeklyPlanItem item;
  final Set<String> busyDays;
  final ValueChanged<int> onToggleDay;

  const _PlanItemCard({
    required this.item,
    required this.busyDays,
    required this.onToggleDay,
  });

  static const _weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = item.doneCount;
    final reached = done >= item.targetDays;
    final color = reached ? AppPalette.mint : AppPalette.primary;
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      tint: reached ? AppPalette.mint : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(_iconFor(item.iconKey), size: 20, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Выполнено $done из 7 · цель ${item.targetDays} дн.'
                      '${reached ? ' · цель выполнена' : ''}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 7; i++)
                Column(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: busyDays.contains('${item.id}:$i')
                          ? null
                          : () => onToggleDay(i),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: item.doneOn(i)
                                ? AppPalette.mint
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.07,
                                  ),
                            border: Border.all(
                              color: item.doneOn(i)
                                  ? Colors.transparent
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.12,
                                    ),
                            ),
                          ),
                          child: item.doneOn(i)
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onPrimary,
                                )
                              : busyDays.contains('${item.id}:$i')
                              ? Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                    Text(
                      _weekdays[i],
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.45,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(String key) {
    switch (key) {
      case 'sleep':
        return Icons.bedtime_rounded;
      case 'walk':
        return Icons.directions_walk_rounded;
      case 'water':
        return Icons.water_drop_rounded;
      case 'activity':
        return Icons.directions_run_rounded;
      default:
        return Icons.check_circle_outline_rounded;
    }
  }
}
