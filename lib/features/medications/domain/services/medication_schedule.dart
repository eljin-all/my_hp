import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String _key(int medicationId, DateTime day, int minutes) =>
    '$medicationId:${MedicationIntake.formatDateKey(day)}:$minutes';

class DoseSlot {
  final MedicationCourse course;
  final DateTime date;
  final int minutes;
  final bool taken;
  final bool isPast;

  const DoseSlot({
    required this.course,
    required this.date,
    required this.minutes,
    required this.taken,
    required this.isPast,
  });

  String get timeLabel => MedicationScheduleFormat.timeLabel(minutes);

  String get stateLabel {
    if (taken) return 'Принято';
    if (isPast) return 'Пропущено';
    return 'Запланировано';
  }
}

class TodayMedicationPlan {
  final DateTime day;
  final List<MedicationCourse> activeCourses;
  final List<DoseSlot> slots;

  const TodayMedicationPlan({
    required this.day,
    required this.activeCourses,
    required this.slots,
  });

  int get total => slots.length;
  int get takenCount => slots.where((slot) => slot.taken).length;
  int get missedCount =>
      slots.where((slot) => !slot.taken && slot.isPast).length;
  int get upcomingCount =>
      slots.where((slot) => !slot.taken && !slot.isPast).length;
  bool get allTaken => total > 0 && takenCount == total;
}

class CourseAdherence {
  final int dueCount;
  final int takenCount;

  const CourseAdherence({required this.dueCount, required this.takenCount});

  int get missedCount => dueCount > takenCount ? dueCount - takenCount : 0;
  double? get ratio => dueCount == 0 ? null : takenCount / dueCount;
  int? get percent => ratio == null ? null : (ratio! * 100).round();
}

class MedicationSchedule {
  static DateTime dateOnly(DateTime value) => _dateOnly(value);

  static String dateKey(DateTime date) => MedicationIntake.formatDateKey(date);

  static String timeLabel(int minutes) =>
      MedicationScheduleFormat.timeLabel(minutes);

  static TodayMedicationPlan buildTodayPlan({
    required List<MedicationCourse> courses,
    required List<MedicationIntake> intakes,
    required DateTime now,
  }) {
    final today = _dateOnly(now);
    final nowMinutes = now.hour * 60 + now.minute;
    final taken = {
      for (final intake in intakes)
        _key(intake.medicationId, intake.date, intake.minutes),
    };
    final active = courses.where((course) => course.isActiveOn(today)).toList()
      ..sort((a, b) {
        final aFirst = a.times.isEmpty ? 1440 : a.sortedTimes.first;
        final bFirst = b.times.isEmpty ? 1440 : b.sortedTimes.first;
        final byTime = aFirst.compareTo(bFirst);
        if (byTime != 0) return byTime;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
    final slots = <DoseSlot>[];
    for (final course in active) {
      final id = course.id;
      if (id == null) continue;
      for (final minutes in course.sortedTimes) {
        slots.add(
          DoseSlot(
            course: course,
            date: today,
            minutes: minutes,
            taken: taken.contains(_key(id, today, minutes)),
            isPast: minutes <= nowMinutes,
          ),
        );
      }
    }
    slots.sort((a, b) {
      final byTime = a.minutes.compareTo(b.minutes);
      if (byTime != 0) return byTime;
      return (a.course.id ?? 0).compareTo(b.course.id ?? 0);
    });
    return TodayMedicationPlan(day: today, activeCourses: active, slots: slots);
  }

  static CourseAdherence adherenceFor({
    required MedicationCourse course,
    required List<MedicationIntake> intakes,
    required DateTime now,
  }) {
    final id = course.id;
    if (id == null || course.times.isEmpty) {
      return const CourseAdherence(dueCount: 0, takenCount: 0);
    }
    final today = _dateOnly(now);
    final start = _dateOnly(course.startDate);
    final endRaw = course.endDate == null ? today : _dateOnly(course.endDate!);
    final lastDay = endRaw.isAfter(today) ? today : endRaw;
    if (lastDay.isBefore(start)) {
      return const CourseAdherence(dueCount: 0, takenCount: 0);
    }
    final intakeKeys = {
      for (final intake in intakes)
        if (intake.medicationId == id)
          '${MedicationIntake.formatDateKey(intake.date)}:${intake.minutes}',
    };
    final nowMinutes = now.hour * 60 + now.minute;
    var due = 0;
    var taken = 0;
    var day = start;
    while (!day.isAfter(lastDay)) {
      final isToday =
          day.year == today.year && day.month == today.month && day.day == today.day;
      final keyDate = MedicationIntake.formatDateKey(day);
      for (final minutes in course.sortedTimes) {
        final intakeKey = '$keyDate:$minutes';
        final isTaken = intakeKeys.contains(intakeKey);
        if (isToday && minutes > nowMinutes && !isTaken) continue;
        due++;
        if (isTaken) taken++;
      }
      day = DateTime(day.year, day.month, day.day + 1);
    }
    return CourseAdherence(dueCount: due, takenCount: taken);
  }

  /// Последние отметки о приёме, сначала новые.
  static List<MedicationIntake> recentIntakes(
    List<MedicationIntake> intakes, {
    int limit = 30,
  }) {
    final list = [...intakes]..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        final byMinutes = b.minutes.compareTo(a.minutes);
        if (byMinutes != 0) return byMinutes;
        return b.takenAt.compareTo(a.takenAt);
      });
    return list.take(limit).toList();
  }
}
