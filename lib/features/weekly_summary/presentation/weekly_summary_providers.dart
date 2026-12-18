import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/weekly_summary/data/weekly_plan_repository.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_prompt_builder.dart';
import 'package:project_hp/features/weekly_summary/domain/use_cases/generate_weekly_summary.dart';

final weeklyPlanRepositoryProvider = Provider<WeeklyPlanRepository>((ref) {
  return WeeklyPlanRepository(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

final weeklySummaryPromptBuilderProvider = Provider<WeeklySummaryPromptBuilder>(
  (ref) {
    return WeeklySummaryPromptBuilder();
  },
);

final generateWeeklySummaryProvider = Provider<GenerateWeeklySummary>((ref) {
  return GenerateWeeklySummary(
    prompts: ref.watch(weeklySummaryPromptBuilderProvider),
  );
});

final weeklyPlanProvider =
    AsyncNotifierProvider.family<
      WeeklyPlanNotifier,
      List<WeeklyPlanItem>,
      DateTime
    >(WeeklyPlanNotifier.new);

class WeeklyPlanNotifier
    extends FamilyAsyncNotifier<List<WeeklyPlanItem>, DateTime> {
  DateTime? _boundWeek;

  DateTime get _weekStart =>
      _boundWeek ?? weekStartOf(ref.read(clockProvider).now());

  @override
  Future<List<WeeklyPlanItem>> build(DateTime week) async {
    final repo = ref.read(weeklyPlanRepositoryProvider);
    final normalized = weekStartOf(week);
    _boundWeek = normalized;
    var items = await repo.getItemsForWeek(normalized);
    if (items.isEmpty) {
      await repo.replacePlan(normalized, _defaultItems(normalized));
      items = await repo.getItemsForWeek(normalized);
    }
    return items;
  }

  Future<void> saveSuggestions(List<WeeklyPlanSuggestion> suggestions) async {
    final repo = ref.read(weeklyPlanRepositoryProvider);
    final week = _weekStart;
    await repo.replacePlan(week, [
      for (final suggestion in suggestions)
        WeeklyPlanItem(
          weekStart: week,
          title: suggestion.title,
          iconKey: suggestion.iconKey,
          targetDays: suggestion.targetDays,
        ),
    ]);
    state = AsyncValue.data(await repo.getItemsForWeek(week));
  }

  Future<void> toggleDay(int itemId, int weekdayIndex) async {
    await ref
        .read(weeklyPlanRepositoryProvider)
        .toggleDay(itemId, weekdayIndex);
    state = AsyncValue.data(
      await ref.read(weeklyPlanRepositoryProvider).getItemsForWeek(_weekStart),
    );
  }

  static List<WeeklyPlanItem> _defaultItems(DateTime week) {
    return [
      for (final suggestion in defaultWeeklyPlan())
        WeeklyPlanItem(
          weekStart: week,
          title: suggestion.title,
          iconKey: suggestion.iconKey,
          targetDays: suggestion.targetDays,
        ),
    ];
  }
}
