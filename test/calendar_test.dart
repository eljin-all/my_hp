import 'package:flutter_test/flutter_test.dart';

import 'package:project_hp/features/calendar/domain/services/health_calendar.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';

void main() {
  test('строит сетку месяца с понедельника и смещает месяцы', () {
    // 1 января 2026 — четверг, значит 3 пустые ячейки (Пн–Ср).
    final january = HealthCalendar.buildMonth(
      year: 2026,
      month: 1,
      diary: const [],
      hpHistory: const [],
    );
    expect(january.leadingEmpty, 3);
    expect(january.daysInMonth, 31);
    expect(january.trailingEmpty, 1);
    expect(january.days.first.date, DateTime(2026, 1, 1));
    expect(january.days.last.date, DateTime(2026, 1, 31));
    expect(january.days.every((d) => !d.hasData), isTrue);
    expect(january.findDay(DateTime(2026, 2, 1)), isNull);

    final february = HealthCalendar.buildMonth(
      year: 2026,
      month: 2,
      diary: const [],
      hpHistory: const [],
    );
    expect(february.leadingEmpty, 6); // 1 февраля 2026 — воскресенье
    expect(february.daysInMonth, 28);
    expect(february.trailingEmpty, 1);

    final leap = HealthCalendar.buildMonth(
      year: 2024,
      month: 2,
      diary: const [],
      hpHistory: const [],
    );
    expect(leap.daysInMonth, 29);

    expect(
      HealthCalendar.shiftMonth(DateTime(2026, 1, 1), -1),
      DateTime(2025, 12, 1),
    );
    expect(
      HealthCalendar.shiftMonth(DateTime(2026, 12, 1), 1),
      DateTime(2027, 1, 1),
    );

    final now = DateTime(2026, 1, 15, 18, 30);
    expect(
      HealthCalendar.canAddEntryForDate(DateTime(2026, 1, 15), now),
      isTrue,
    );
    expect(
      HealthCalendar.canAddEntryForDate(DateTime(2026, 1, 14, 9), now),
      isTrue,
    );
    expect(
      HealthCalendar.canAddEntryForDate(DateTime(2026, 1, 16), now),
      isFalse,
    );
    expect(
      HealthCalendar.canAddEntryForDate(DateTime(2026, 1, 16, 0, 1), now),
      isFalse,
    );
  });

  test('группирует записи и HP по дням и игнорирует другие месяцы', () {
    final diary = [
      DiaryEntry(
        id: 'd1',
        date: DateTime(2026, 1, 5, 9),
        mood: 2,
        energy: 2,
        sleepHours: 6,
        note: 'утро',
      ),
      DiaryEntry(
        id: 'd2',
        date: DateTime(2026, 1, 5, 18),
        mood: 4,
        energy: 4,
        sleepHours: 8,
        note: 'вечер',
      ),
      DiaryEntry(
        id: 'other',
        date: DateTime(2025, 12, 31, 10),
        mood: 5,
        energy: 5,
        sleepHours: 8,
        note: 'декабрь',
      ),
    ];
    final hp = [
      HpRecord(hp: 80, time: DateTime(2026, 1, 5, 10)),
      HpRecord(hp: 60, time: DateTime(2026, 1, 5, 20)),
      HpRecord(hp: 40, time: DateTime(2026, 1, 5, 21)),
      HpRecord(hp: 90, time: DateTime(2026, 2, 1, 10)),
    ];

    final month = HealthCalendar.buildMonth(
      year: 2026,
      month: 1,
      diary: diary,
      hpHistory: hp,
    );
    final day5 = month.findDay(DateTime(2026, 1, 5))!;
    expect(day5.hasData, isTrue);
    expect(day5.entries.map((e) => e.id).toList(), ['d2', 'd1']);
    expect(day5.latestEntry!.note, 'вечер');
    expect(day5.averageMood, 3);
    expect(day5.averageEnergy, 3);
    expect(day5.hpRecords.map((r) => r.hp).toList(), [80, 60, 40]);
    expect(day5.lastHp, 40);
    expect(day5.minHp, 40);

    expect(month.days.fold<int>(0, (acc, d) => acc + d.entries.length), 2);
    expect(month.days.fold<int>(0, (acc, d) => acc + d.hpRecords.length), 3);

    final day6 = month.findDay(DateTime(2026, 1, 6))!;
    expect(day6.hasData, isFalse);
    expect(day6.latestEntry, isNull);
    expect(day6.lastHp, isNull);
  });

  test('CalendarDaySummary корректно работает без HP-замеров', () {
    final summary = CalendarDaySummary(
      date: DateTime(2026, 1, 5),
      entries: [
        DiaryEntry(
          id: 'x',
          date: DateTime(2026, 1, 5, 12),
          mood: 4,
          energy: 3,
          sleepHours: 7,
          note: '',
        ),
      ],
      hpRecords: const [],
    );
    expect(summary.hasData, isTrue);
    expect(summary.lastHp, isNull);
    expect(summary.minHp, isNull);
    expect(summary.averageMood, 4);
    expect(summary.averageEnergy, 3);
  });
}
