import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/hp/domain/services/hp_service.dart';
import 'package:project_hp/features/trends/domain/services/trend_analytics.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';

class WeeklySummaryBuilder {
  static WeeklySummaryInput build({
    required List<DiaryEntry> diary,
    required List<HpRecord> hpHistory,
    required List<Activity> selectedActivities,
    required Map<int, double> activityParams,
    required DateTime now,
  }) {
    final moment = now;
    final calendarWeekStart = weekStartOf(moment);
    final calendarWeekEnd = DateTime(
      calendarWeekStart.year,
      calendarWeekStart.month,
      calendarWeekStart.day + 6,
    );
    final report = TrendAnalytics.build(
      diary: diary,
      hpHistory: hpHistory,
      from: calendarWeekStart,
      to: calendarWeekEnd,
    );
    final endExclusive = DateTime(
      report.to.year,
      report.to.month,
      report.to.day + 1,
    );
    final periodDiary = diary
        .where(
          (entry) =>
              !entry.date.isBefore(report.from) &&
              entry.date.isBefore(endExclusive),
        )
        .toList();
    final periodHp =
        hpHistory
            .where(
              (record) =>
                  !record.time.isBefore(report.from) &&
                  record.time.isBefore(endExclusive),
            )
            .toList()
          ..sort((a, b) => a.time.compareTo(b.time));

    int? hpChange;
    if (periodHp.length >= 2) {
      hpChange = periodHp.last.hp - periodHp.first.hp;
    }

    final impacts = <WeeklyActivityImpact>[];
    for (final activity in selectedActivities) {
      final param = activityParams[activity.id] ?? 1.0;
      final safeParam = param.clamp(
        HpService.activityScale(activity).min.toDouble(),
        HpService.activityScale(activity).max.toDouble(),
      );
      final gain = HpService.calculateActivityEffect(
        activity,
        safeParam,
      ).round();
      final name = activity.name.toLowerCase().replaceAll('ё', 'е').trim();
      var mentions = 0;
      if (name.isNotEmpty) {
        for (final entry in periodDiary) {
          final note = entry.note.toLowerCase().replaceAll('ё', 'е');
          if (note.contains(name)) mentions++;
        }
      }
      impacts.add(
        WeeklyActivityImpact(
          activity: activity,
          param: safeParam.toDouble(),
          weeklyGain: gain,
          mentions: mentions,
        ),
      );
    }
    impacts.sort((a, b) {
      final byMentions = b.mentions.compareTo(a.mentions);
      if (byMentions != 0) return byMentions;
      return b.weeklyGain.compareTo(a.weeklyGain);
    });

    return WeeklySummaryInput(
      from: report.from,
      to: report.to,
      generatedAt: moment,
      report: report,
      activities: impacts.take(3).toList(),
      hpChange: hpChange,
      diaryCount: report.diaryEntriesCount,
      hpRecordsCount: report.hpRecordsCount,
    );
  }
}
