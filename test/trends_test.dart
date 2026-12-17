import 'package:flutter_test/flutter_test.dart';

import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/trends/domain/services/trend_analytics.dart';

DiaryEntry _diary(
  String id,
  DateTime date, {
  required int mood,
  required int energy,
  required double sleep,
}) {
  return DiaryEntry(
    id: id,
    date: date,
    mood: mood,
    energy: energy,
    sleepHours: sleep,
    note: '',
  );
}

HpRecord _hp(DateTime time, int hp) => HpRecord(hp: hp, time: time);

void main() {
  test('строит средние, дельту, серии и наблюдения за 7 дней', () {
    final now = DateTime(2026, 1, 10, 12);
    final diary = [
      // Текущий период: 4–10 января.
      _diary('7', DateTime(2026, 1, 7, 9), mood: 2, energy: 2, sleep: 5),
      _diary('8', DateTime(2026, 1, 8, 9), mood: 3, energy: 2, sleep: 6),
      _diary('9', DateTime(2026, 1, 9, 9), mood: 5, energy: 5, sleep: 8),
      _diary('10', DateTime(2026, 1, 10, 9), mood: 4, energy: 4, sleep: 7.5),
      // Предыдущий период: 28 декабря — 3 января.
      _diary('prev1', DateTime(2025, 12, 30, 9), mood: 3, energy: 3, sleep: 6),
      _diary('prev2', DateTime(2026, 1, 2, 9), mood: 4, energy: 4, sleep: 8),
      // Вне обоих периодов.
      _diary('old', DateTime(2025, 12, 1, 9), mood: 1, energy: 1, sleep: 4),
    ];
    final hp = [
      _hp(DateTime(2026, 1, 7, 10), 50),
      _hp(DateTime(2026, 1, 8, 10), 40),
      _hp(DateTime(2026, 1, 9, 9), 80),
      _hp(DateTime(2026, 1, 9, 20), 90),
      _hp(DateTime(2026, 1, 10, 10), 85),
      _hp(DateTime(2025, 12, 30, 10), 70),
      _hp(DateTime(2026, 1, 2, 10), 100),
      _hp(DateTime(2025, 11, 1, 10), 10),
    ];

    final report = TrendAnalytics.build(
      diary: diary,
      hpHistory: hp,
      days: 7,
      now: now,
    );

    expect(report.days, 7);
    expect(report.from, DateTime(2026, 1, 4));
    expect(report.to, DateTime(2026, 1, 10));
    expect(report.diaryEntriesCount, 4);
    expect(report.hpRecordsCount, 5);
    expect(report.hasAnyData, isTrue);

    expect(report.mood.values, [null, null, null, 2, 3, 5, 4]);
    expect(report.energy.values, [null, null, null, 2, 2, 5, 4]);
    expect(report.sleep.values, [null, null, null, 5, 6, 8, 7.5]);
    expect(report.hp.values, [null, null, null, 50, 40, 90, 85]);

    expect(report.mood.average, closeTo(3.5, 0.0001));
    expect(report.mood.previousAverage, closeTo(3.5, 0.0001));
    expect(report.mood.delta, closeTo(0, 0.0001));
    expect(report.energy.average, closeTo(3.25, 0.0001));
    expect(report.energy.previousAverage, closeTo(3.5, 0.0001));
    expect(report.energy.delta, closeTo(-0.25, 0.0001));
    expect(report.sleep.average, closeTo(6.625, 0.0001));
    expect(report.sleep.previousAverage, closeTo(7.0, 0.0001));
    expect(report.hp.average, closeTo(66.25, 0.0001));
    expect(report.hp.previousAverage, closeTo(85.0, 0.0001));
    expect(report.hp.delta, closeTo(-18.75, 0.0001));

    final titles = report.insights.map((i) => i.title).toList();
    expect(titles, contains('Сон и энергия'));
    expect(titles, contains('Сон и HP'));
    expect(titles, contains('Энергия и настроение'));
    final sleepEnergy =
        report.insights.firstWhere((i) => i.title == 'Сон и энергия');
    expect(sleepEnergy.text, contains('выше'));
    final sleepHp = report.insights.firstWhere((i) => i.title == 'Сон и HP');
    expect(sleepHp.text, contains('выше на 43'));
  });

  test('усредняет несколько записей за один день и берёт последний HP', () {
    final now = DateTime(2026, 3, 2, 12);
    final report = TrendAnalytics.build(
      diary: [
        _diary('a', DateTime(2026, 3, 2, 9), mood: 2, energy: 2, sleep: 6),
        _diary('b', DateTime(2026, 3, 2, 20), mood: 4, energy: 4, sleep: 8),
      ],
      hpHistory: [
        _hp(DateTime(2026, 3, 2, 9), 50),
        _hp(DateTime(2026, 3, 2, 21), 90),
      ],
      days: 7,
      now: now,
    );
    expect(report.mood.values.last, 3);
    expect(report.energy.values.last, 3);
    expect(report.sleep.values.last, 7);
    expect(report.hp.values.last, 90);
    expect(report.diaryEntriesCount, 2);
    expect(report.hpRecordsCount, 2);
    expect(report.mood.previousAverage, isNull);
    expect(report.mood.delta, isNull);
  });

  test('пустой отчёт не падает и не выдумывает закономерности', () {
    final report = TrendAnalytics.build(
      diary: const [],
      hpHistory: const [],
      days: 30,
      now: DateTime(2026, 1, 10),
    );
    expect(report.days, 30);
    expect(report.from, DateTime(2025, 12, 12));
    expect(report.hasAnyData, isFalse);
    expect(report.diaryEntriesCount, 0);
    expect(report.hpRecordsCount, 0);
    expect(report.mood.average, isNull);
    expect(report.hp.average, isNull);
    expect(report.insights, isEmpty);
    expect(report.mood.values, everyElement(isNull));
    expect(report.mood.values, hasLength(30));
  });
}
