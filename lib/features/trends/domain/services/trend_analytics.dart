import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/trends/domain/entities/trend_report.dart';

class TrendAnalytics {
  static TrendReport build({
    required List<DiaryEntry> diary,
    required List<HpRecord> hpHistory,
    int days = 7,
    DateTime? now,
    DateTime? from,
    DateTime? to,
  }) {
    late final DateTime rangeFrom;
    late final DateTime rangeTo;
    if (from != null && to != null) {
      rangeFrom = _dayOnly(from);
      final rawTo = _dayOnly(to);
      rangeTo = rawTo.isBefore(rangeFrom) ? rangeFrom : rawTo;
    } else {
      final periodDays = days.clamp(1, 365).toInt();
      final anchor = _dayOnly(now ?? DateTime.now());
      rangeFrom = _addDays(anchor, -(periodDays - 1));
      rangeTo = anchor;
    }
    final period =
        DateTime.utc(rangeTo.year, rangeTo.month, rangeTo.day)
            .difference(
              DateTime.utc(rangeFrom.year, rangeFrom.month, rangeFrom.day),
            )
            .inDays +
        1;
    final prevTo = _addDays(rangeFrom, -1);
    final prevFrom = _addDays(prevTo, -(period - 1));

    final diaryByDay = <DateTime, List<DiaryEntry>>{};
    for (final entry in diary) {
      diaryByDay.putIfAbsent(_dayOnly(entry.date), () => []).add(entry);
    }

    final dailyMood = <DateTime, double>{};
    final dailyEnergy = <DateTime, double>{};
    final dailySleep = <DateTime, double>{};
    for (final item in diaryByDay.entries) {
      dailyMood[item.key] = _average(item.value.map((e) => e.mood.toDouble()))!;
      dailyEnergy[item.key] = _average(
        item.value.map((e) => e.energy.toDouble()),
      )!;
      dailySleep[item.key] = _average(item.value.map((e) => e.sleepHours))!;
    }

    final lastHpByDay = <DateTime, int>{};
    final sortedHp = List<HpRecord>.from(hpHistory)
      ..sort((a, b) => a.time.compareTo(b.time));
    for (final record in sortedHp) {
      lastHpByDay[_dayOnly(record.time)] = record.hp;
    }

    List<double?> seriesFor(Map<DateTime, num>? byDay) {
      return [
        for (var i = 0; i < period; i++)
          byDay?[_addDays(rangeFrom, i)]?.toDouble(),
      ];
    }

    double? averageInRange(
      Map<DateTime, double> byDay,
      DateTime start,
      DateTime end,
    ) {
      final values = <double>[];
      for (var day = start; !day.isAfter(end); day = _addDays(day, 1)) {
        final value = byDay[day];
        if (value != null) values.add(value);
      }
      return _average(values);
    }

    final hpDailyDouble = {
      for (final item in lastHpByDay.entries) item.key: item.value.toDouble(),
    };

    final endExclusive = _addDays(rangeTo, 1);
    final diaryCount = diary
        .where(
          (e) => !e.date.isBefore(rangeFrom) && e.date.isBefore(endExclusive),
        )
        .length;
    final hpCount = hpHistory
        .where(
          (r) => !r.time.isBefore(rangeFrom) && r.time.isBefore(endExclusive),
        )
        .length;

    final insights = _buildInsights(
      from: rangeFrom,
      to: rangeTo,
      dailyMood: dailyMood,
      dailyEnergy: dailyEnergy,
      dailySleep: dailySleep,
      hpByDay: lastHpByDay,
    );

    return TrendReport(
      days: period,
      from: rangeFrom,
      to: rangeTo,
      mood: TrendSeries(
        values: seriesFor(dailyMood),
        average: averageInRange(dailyMood, rangeFrom, rangeTo),
        previousAverage: averageInRange(dailyMood, prevFrom, prevTo),
      ),
      energy: TrendSeries(
        values: seriesFor(dailyEnergy),
        average: averageInRange(dailyEnergy, rangeFrom, rangeTo),
        previousAverage: averageInRange(dailyEnergy, prevFrom, prevTo),
      ),
      sleep: TrendSeries(
        values: seriesFor(dailySleep),
        average: averageInRange(dailySleep, rangeFrom, rangeTo),
        previousAverage: averageInRange(dailySleep, prevFrom, prevTo),
      ),
      hp: TrendSeries(
        values: seriesFor(hpDailyDouble),
        average: averageInRange(hpDailyDouble, rangeFrom, rangeTo),
        previousAverage: averageInRange(hpDailyDouble, prevFrom, prevTo),
      ),
      diaryEntriesCount: diaryCount,
      hpRecordsCount: hpCount,
      insights: insights,
    );
  }

  static List<TrendInsight> _buildInsights({
    required DateTime from,
    required DateTime to,
    required Map<DateTime, double> dailyMood,
    required Map<DateTime, double> dailyEnergy,
    required Map<DateTime, double> dailySleep,
    required Map<DateTime, int> hpByDay,
  }) {
    final insights = <TrendInsight>[];

    final goodSleepEnergy = <double>[];
    final poorSleepEnergy = <double>[];
    final goodSleepHp = <double>[];
    final poorSleepHp = <double>[];
    final highEnergyMood = <double>[];
    final lowEnergyMood = <double>[];

    for (var day = from; !day.isAfter(to); day = _addDays(day, 1)) {
      final sleep = dailySleep[day];
      final energy = dailyEnergy[day];
      final mood = dailyMood[day];
      final hp = hpByDay[day];
      if (sleep != null) {
        if (sleep >= 7.0) {
          if (energy != null) goodSleepEnergy.add(energy);
          if (hp != null) goodSleepHp.add(hp.toDouble());
        } else {
          if (energy != null) poorSleepEnergy.add(energy);
          if (hp != null) poorSleepHp.add(hp.toDouble());
        }
      }
      if (energy != null && mood != null) {
        if (energy >= 4) {
          highEnergyMood.add(mood);
        } else {
          lowEnergyMood.add(mood);
        }
      }
    }

    if (goodSleepEnergy.length >= 2 && poorSleepEnergy.length >= 2) {
      final diff = _average(goodSleepEnergy)! - _average(poorSleepEnergy)!;
      if (diff.abs() >= 0.3) {
        insights.add(
          TrendInsight(
            title: 'Сон и энергия',
            text: diff > 0
                ? 'При сне от 7 ч энергия в среднем выше на '
                      '${_format(diff)} из 5.'
                : 'При сне меньше 7 ч энергия в среднем выше на '
                      '${_format(-diff)} из 5.',
            type: diff > 0
                ? TrendInsightType.positive
                : TrendInsightType.attention,
          ),
        );
      }
    }

    if (goodSleepHp.length >= 2 && poorSleepHp.length >= 2) {
      final diff = _average(goodSleepHp)! - _average(poorSleepHp)!;
      if (diff.abs() >= 2.0) {
        insights.add(
          TrendInsight(
            title: 'Сон и HP',
            text: diff > 0
                ? 'В дни со сном от 7 ч HP в среднем выше на '
                      '${diff.round()} ед.'
                : 'В дни со сном меньше 7 ч HP в среднем выше на '
                      '${(-diff).round()} ед.',
            type: diff > 0
                ? TrendInsightType.positive
                : TrendInsightType.attention,
          ),
        );
      }
    }

    if (highEnergyMood.length >= 2 && lowEnergyMood.length >= 2) {
      final diff = _average(highEnergyMood)! - _average(lowEnergyMood)!;
      if (diff.abs() >= 0.3) {
        insights.add(
          TrendInsight(
            title: 'Энергия и настроение',
            text: diff > 0
                ? 'В дни с энергией 4+/5 настроение в среднем выше на '
                      '${_format(diff)} из 5.'
                : 'В дни с энергией ниже 4/5 настроение в среднем выше на '
                      '${_format(-diff)} из 5.',
            type: diff > 0
                ? TrendInsightType.positive
                : TrendInsightType.attention,
          ),
        );
      }
    }

    return insights;
  }

  static DateTime _dayOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime _addDays(DateTime day, int count) =>
      DateTime(day.year, day.month, day.day + count);

  static double? _average(Iterable<double> values) {
    var sum = 0.0;
    var count = 0;
    for (final value in values) {
      sum += value;
      count++;
    }
    if (count == 0) return null;
    return sum / count;
  }

  static String _format(double value) =>
      value.toStringAsFixed(1).replaceAll('.', ',');
}
