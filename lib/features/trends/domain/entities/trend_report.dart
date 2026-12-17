class TrendSeries {
  final List<double?> values;
  final double? average;
  final double? previousAverage;

  const TrendSeries({
    required this.values,
    this.average,
    this.previousAverage,
  });

  double? get delta {
    final current = average;
    final previous = previousAverage;
    if (current == null || previous == null) return null;
    return current - previous;
  }

  bool get hasData => values.any((value) => value != null);
}

enum TrendInsightType { info, positive, attention }

class TrendInsight {
  final String title;
  final String text;
  final TrendInsightType type;

  const TrendInsight({
    required this.title,
    required this.text,
    this.type = TrendInsightType.info,
  });
}

class TrendReport {
  final int days;
  final DateTime from;
  final DateTime to;
  final TrendSeries mood;
  final TrendSeries energy;
  final TrendSeries sleep;
  final TrendSeries hp;
  final int diaryEntriesCount;
  final int hpRecordsCount;
  final List<TrendInsight> insights;

  const TrendReport({
    required this.days,
    required this.from,
    required this.to,
    required this.mood,
    required this.energy,
    required this.sleep,
    required this.hp,
    required this.diaryEntriesCount,
    required this.hpRecordsCount,
    required this.insights,
  });

  bool get hasAnyData =>
      diaryEntriesCount > 0 || hpRecordsCount > 0;
}
