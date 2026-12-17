import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/trends/domain/entities/trend_report.dart';

enum WeeklySummaryAiStatus { used, notConfigured, fallback }

class WeeklyPlanItem {
  final int? id;
  final DateTime weekStart;
  final String title;
  final String iconKey;
  final int targetDays;
  final int doneMask;
  final DateTime? createdAt;

  const WeeklyPlanItem({
    this.id,
    required this.weekStart,
    required this.title,
    this.iconKey = 'check',
    this.targetDays = 3,
    this.doneMask = 0,
    this.createdAt,
  });

  bool doneOn(int weekdayIndex) => (doneMask & (1 << weekdayIndex)) != 0;

  int get doneCount => List.generate(7, doneOn).where((e) => e).length;

  WeeklyPlanItem copyWith({
    int? id,
    DateTime? weekStart,
    String? title,
    String? iconKey,
    int? targetDays,
    int? doneMask,
    DateTime? createdAt,
  }) {
    return WeeklyPlanItem(
      id: id ?? this.id,
      weekStart: weekStart ?? this.weekStart,
      title: title ?? this.title,
      iconKey: iconKey ?? this.iconKey,
      targetDays: targetDays ?? this.targetDays,
      doneMask: doneMask ?? this.doneMask,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class WeeklyActivityImpact {
  final Activity activity;
  final double param;
  final int weeklyGain;
  final int mentions;

  const WeeklyActivityImpact({
    required this.activity,
    required this.param,
    required this.weeklyGain,
    required this.mentions,
  });
}

class WeeklyPlanSuggestion {
  final String title;
  final String iconKey;
  final int targetDays;

  const WeeklyPlanSuggestion({
    required this.title,
    required this.iconKey,
    required this.targetDays,
  });
}

class WeeklySummaryInput {
  final DateTime from;
  final DateTime to;
  final DateTime generatedAt;
  final TrendReport report;
  final List<WeeklyActivityImpact> activities;
  final int? hpChange;
  final int diaryCount;
  final int hpRecordsCount;

  const WeeklySummaryInput({
    required this.from,
    required this.to,
    required this.generatedAt,
    required this.report,
    required this.activities,
    required this.hpChange,
    required this.diaryCount,
    required this.hpRecordsCount,
  });

  bool get hasAnyData => diaryCount > 0 || hpRecordsCount > 0;
}

class WeeklySummaryResult {
  final String title;
  final String text;
  final List<String> highlights;
  final List<WeeklyPlanSuggestion> plan;
  final bool usedAi;
  final WeeklySummaryAiStatus aiStatus;
  final DateTime generatedAt;

  const WeeklySummaryResult({
    required this.title,
    required this.text,
    required this.highlights,
    required this.plan,
    required this.usedAi,
    required this.aiStatus,
    required this.generatedAt,
  });
}

DateTime weekStartOf(DateTime date) {
  final day = DateTime(date.year, date.month, date.day);
  return DateTime(day.year, day.month, day.day - (day.weekday - 1));
}

DateTime nextWeekStartOf(DateTime date) {
  final monday = weekStartOf(date);
  return DateTime(monday.year, monday.month, monday.day + 7);
}

String formatPlanDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day.$month.${date.year}';
}

List<WeeklyPlanSuggestion> defaultWeeklyPlan({String? activityName}) {
  final plan = <WeeklyPlanSuggestion>[
    const WeeklyPlanSuggestion(
      title: 'Спать 7–8 часов',
      iconKey: 'sleep',
      targetDays: 7,
    ),
    const WeeklyPlanSuggestion(
      title: 'Гулять 20–30 минут',
      iconKey: 'walk',
      targetDays: 4,
    ),
    const WeeklyPlanSuggestion(
      title: 'Пить воду в течение дня',
      iconKey: 'water',
      targetDays: 7,
    ),
  ];
  if (activityName != null && activityName.trim().isNotEmpty) {
    plan.add(
      WeeklyPlanSuggestion(
        title: 'Активность: ${activityName.trim()}',
        iconKey: 'activity',
        targetDays: 3,
      ),
    );
  }
  return plan;
}
