import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';

class CalendarDaySummary {
  final DateTime date;
  final List<DiaryEntry> entries;
  final List<HpRecord> hpRecords;

  const CalendarDaySummary({
    required this.date,
    required this.entries,
    required this.hpRecords,
  });

  bool get hasData => entries.isNotEmpty || hpRecords.isNotEmpty;

  double? get averageMood {
    if (entries.isEmpty) return null;
    final sum = entries.fold<int>(0, (acc, e) => acc + e.mood);
    return sum / entries.length;
  }

  double? get averageEnergy {
    if (entries.isEmpty) return null;
    final sum = entries.fold<int>(0, (acc, e) => acc + e.energy);
    return sum / entries.length;
  }

  DiaryEntry? get latestEntry => entries.isEmpty ? null : entries.first;

  int? get lastHp {
    if (hpRecords.isEmpty) return null;
    return hpRecords.last.hp;
  }

  int? get minHp {
    if (hpRecords.isEmpty) return null;
    return hpRecords
        .map((r) => r.hp)
        .reduce((a, b) => a < b ? a : b);
  }
}

class CalendarMonthData {
  final int year;
  final int month;
  final List<CalendarDaySummary> days;
  final int leadingEmpty;

  const CalendarMonthData({
    required this.year,
    required this.month,
    required this.days,
    required this.leadingEmpty,
  });

  int get daysInMonth => days.length;

  int get trailingEmpty {
    final total = leadingEmpty + days.length;
    final remainder = total % 7;
    return remainder == 0 ? 0 : 7 - remainder;
  }

  CalendarDaySummary? findDay(DateTime date) {
    if (date.year != year || date.month != month) return null;
    final index = date.day - 1;
    if (index < 0 || index >= days.length) return null;
    return days[index];
  }
}

class HealthCalendar {
  /// Строит месячную сетку (неделя начинается с понедельника).
  static CalendarMonthData buildMonth({
    required int year,
    required int month,
    required List<DiaryEntry> diary,
    required List<HpRecord> hpHistory,
  }) {
    final normalized = DateTime(year, month, 1);
    final y = normalized.year;
    final m = normalized.month;
    final daysCount = DateTime(y, m + 1, 0).day;
    final leading = DateTime(y, m, 1).weekday - 1; // Пн=1 -> 0

    final diaryByDay = <int, List<DiaryEntry>>{};
    for (final entry in diary) {
      if (entry.date.year != y || entry.date.month != m) continue;
      diaryByDay.putIfAbsent(entry.date.day, () => []).add(entry);
    }
    for (final list in diaryByDay.values) {
      list.sort((a, b) => b.date.compareTo(a.date));
    }

    final hpByDay = <int, List<HpRecord>>{};
    for (final record in hpHistory) {
      if (record.time.year != y || record.time.month != m) continue;
      hpByDay.putIfAbsent(record.time.day, () => []).add(record);
    }
    for (final list in hpByDay.values) {
      list.sort((a, b) => a.time.compareTo(b.time));
    }

    final days = <CalendarDaySummary>[
      for (var day = 1; day <= daysCount; day++)
        CalendarDaySummary(
          date: DateTime(y, m, day),
          entries: diaryByDay[day] ?? const [],
          hpRecords: hpByDay[day] ?? const [],
        ),
    ];

    return CalendarMonthData(
      year: y,
      month: m,
      days: days,
      leadingEmpty: leading,
    );
  }

  static DateTime shiftMonth(DateTime month, int delta) {
    return DateTime(month.year, month.month + delta, 1);
  }

  /// Запись можно добавить за сегодня и прошедшие дни, но не за будущие.
  static bool canAddEntryForDate(DateTime date, DateTime now) {
    final day = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    return !day.isAfter(today);
  }
}
