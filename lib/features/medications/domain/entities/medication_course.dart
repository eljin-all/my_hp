import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';

class MedicationCourse {
  final int? id;
  final String name;
  final String dosage;
  final String notes;
  final DateTime startDate;
  final DateTime? endDate;

  /// Время приёма в минутах от полуночи.
  final List<int> times;
  final bool remind;
  final DateTime? createdAt;

  const MedicationCourse({
    this.id,
    required this.name,
    this.dosage = '',
    this.notes = '',
    required this.startDate,
    this.endDate,
    required this.times,
    this.remind = true,
    this.createdAt,
  });

  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  List<int> get sortedTimes => times.toSet().toList()..sort();

  String get startLabel => formatDate(startDate);
  String? get endLabel => endDate == null ? null : formatDate(endDate!);

  String get periodLabel {
    final start = startLabel;
    if (endDate == null) return 'с $start · бессрочно';
    final end = endLabel!;
    if (startDate.year == endDate!.year &&
        startDate.month == endDate!.month &&
        startDate.day == endDate!.day) {
      return 'на $start';
    }
    return 'с $start по $end';
  }

  int? get durationDays {
    final end = endDate;
    if (end == null) return null;
    final start = dateOnly(startDate);
    final finish = dateOnly(end);
    final diff = DateTime.utc(finish.year, finish.month, finish.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
    return diff + 1;
  }

  String get timesLabel =>
      sortedTimes.map(MedicationScheduleFormat.timeLabel).join(', ');

  bool isActiveOn(DateTime day) {
    final d = dateOnly(day);
    final start = dateOnly(startDate);
    if (d.isBefore(start)) return false;
    final end = endDate;
    return end == null || !d.isAfter(dateOnly(end));
  }

  bool isFinishedOn(DateTime day) {
    final end = endDate;
    return end != null && dateOnly(day).isAfter(dateOnly(end));
  }

  bool isPlannedOn(DateTime day) =>
      dateOnly(day).isBefore(dateOnly(startDate));

  String statusLabel(DateTime now) {
    if (isFinishedOn(now)) return 'Завершён';
    if (isPlannedOn(now)) return 'Запланирован';
    return 'Активен';
  }

  MedicationCourse copyWith({
    int? id,
    String? name,
    String? dosage,
    String? notes,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    List<int>? times,
    bool? remind,
    DateTime? createdAt,
  }) {
    return MedicationCourse(
      id: id ?? this.id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      notes: notes ?? this.notes,
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      times: times ?? this.times,
      remind: remind ?? this.remind,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  static String formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }
}

class MedicationScheduleFormat {
  static String timeLabel(int minutes) {
    final clamped = minutes.clamp(0, 1439);
    final hour = clamped ~/ 60;
    final minute = clamped % 60;
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }

  static String dateKey(DateTime date) => MedicationIntake.formatDateKey(date);

  static DateTime? parseDateKey(String? value) =>
      MedicationIntake.parseDateKey(value);
}
