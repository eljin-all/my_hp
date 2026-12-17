class Reminder {
  static const int allDaysMask = 0x7F;
  static const int workdaysMask = 0x1F;
  static const int weekendMask = 0x60;

  static const List<String> weekdayShort = [
    'Пн',
    'Вт',
    'Ср',
    'Чт',
    'Пт',
    'Сб',
    'Вс',
  ];

  final int? id;
  final String title;

  /// Минуты от полуночи, 0..1439.
  final int minutes;

  /// Битовая маска дней: бит 0 — понедельник, ..., бит 6 — воскресенье.
  final int weekdaysMask;
  final bool enabled;
  final DateTime? createdAt;

  const Reminder({
    this.id,
    required this.title,
    required this.minutes,
    this.weekdaysMask = allDaysMask,
    this.enabled = true,
    this.createdAt,
  });

  int get hour => minutes ~/ 60;
  int get minute => minutes % 60;

  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  List<int> get selectedWeekdays => [
        for (var i = 0; i < 7; i++)
          if ((weekdaysMask & (1 << i)) != 0) i,
      ];

  String get weekdaysLabel {
    if (weekdaysMask == allDaysMask) return 'Каждый день';
    if (weekdaysMask == workdaysMask) return 'Будни';
    if (weekdaysMask == weekendMask) return 'Выходные';
    final days = selectedWeekdays;
    if (days.isEmpty) return 'Дни не выбраны';
    return days.map((i) => weekdayShort[i]).join(', ');
  }

  /// Тихие часы: 23:00–07:00.
  bool get isDuringQuietHours => minutes >= 23 * 60 || minutes < 7 * 60;

  bool hasWeekday(int index) => (weekdaysMask & (1 << index)) != 0;

  Reminder copyWith({
    int? id,
    String? title,
    int? minutes,
    int? weekdaysMask,
    bool? enabled,
    DateTime? createdAt,
  }) {
    return Reminder(
      id: id ?? this.id,
      title: title ?? this.title,
      minutes: minutes ?? this.minutes,
      weekdaysMask: weekdaysMask ?? this.weekdaysMask,
      enabled: enabled ?? this.enabled,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Ближайшая дата и время для напоминания в указанный день недели.
/// [weekdayIndex] 0 — понедельник, 6 — воскресенье.
DateTime nextReminderOccurrence({
  required DateTime now,
  required int weekdayIndex,
  required int minutes,
}) {
  final targetWeekday = weekdayIndex + 1; // DateTime: 1 = Пн ... 7 = Вс
  final hour = (minutes ~/ 60).clamp(0, 23);
  final minute = (minutes % 60).clamp(0, 59);
  var candidate = DateTime(now.year, now.month, now.day, hour, minute);
  while (candidate.weekday != targetWeekday || !candidate.isAfter(now)) {
    candidate = DateTime(
      candidate.year,
      candidate.month,
      candidate.day + 1,
      hour,
      minute,
    );
  }
  return candidate;
}
