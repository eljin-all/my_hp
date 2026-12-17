import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/medications/data/medication_repository.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';

final medicationRepositoryProvider = Provider<MedicationRepository>((ref) {
  return MedicationRepository(ref.watch(appDatabaseProvider));
});

class MedicationSaveOutcome {
  final MedicationCourse course;
  final bool permissionGranted;

  const MedicationSaveOutcome({
    required this.course,
    required this.permissionGranted,
  });
}

class MedicationsState {
  final List<MedicationCourse> courses;
  final List<MedicationIntake> intakes;
  final bool quietHours;

  const MedicationsState({
    this.courses = const [],
    this.intakes = const [],
    this.quietHours = true,
  });

  TodayMedicationPlan todayPlan(DateTime now) {
    return MedicationSchedule.buildTodayPlan(
      courses: courses,
      intakes: intakes,
      now: now,
    );
  }

  int activeCount(DateTime now) =>
      courses.where((course) => course.isActiveOn(now)).length;

  MedicationCourse? courseById(int id) {
    for (final course in courses) {
      if (course.id == id) return course;
    }
    return null;
  }
}

final medicationsProvider =
    AsyncNotifierProvider<MedicationsNotifier, MedicationsState>(
  MedicationsNotifier.new,
);

class MedicationsNotifier extends AsyncNotifier<MedicationsState> {
  static bool isQuietTime(int minutes) => minutes >= 23 * 60 || minutes < 7 * 60;

  @override
  Future<MedicationsState> build() async {
    final repo = ref.read(medicationRepositoryProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final courses = await repo.getCourses();
    final intakes = await repo.getIntakes();
    final quietRaw = await settings.getString(
      RemindersNotifier.quietHoursSettingKey,
    );
    final quietHours = quietRaw != '0';
    await _syncReminders(courses, quietHours);
    return MedicationsState(
      courses: courses,
      intakes: intakes,
      quietHours: quietHours,
    );
  }

  Future<MedicationSaveOutcome> save(MedicationCourse course) async {
    var toSave = course;
    var permissionGranted = true;
    if (toSave.remind) {
      permissionGranted =
          await ref.read(reminderSchedulerProvider).requestPermission();
      if (!permissionGranted) {
        toSave = toSave.copyWith(remind: false);
      }
    }
    final saved =
        await ref.read(medicationRepositoryProvider).saveCourse(toSave);
    await _reload(syncReminders: true);
    return MedicationSaveOutcome(
      course: saved,
      permissionGranted: permissionGranted,
    );
  }

  Future<void> delete(int id) async {
    await ref.read(medicationRepositoryProvider).deleteCourse(id);
    try {
      await ref.read(reminderSchedulerProvider).cancelMedicationReminder(id);
    } catch (_) {}
    await _reload(syncReminders: false);
  }

  Future<void> toggleIntake({
    required int medicationId,
    required DateTime date,
    required int minutes,
    required bool taken,
  }) async {
    await ref.read(medicationRepositoryProvider).setIntakeTaken(
          medicationId: medicationId,
          date: date,
          minutes: minutes,
          taken: taken,
        );
    await _reload(syncReminders: false);
  }

  Future<void> _reload({required bool syncReminders}) async {
    final repo = ref.read(medicationRepositoryProvider);
    final courses = await repo.getCourses();
    final intakes = await repo.getIntakes();
    final quietHours = state.valueOrNull?.quietHours ?? true;
    if (syncReminders) {
      await _syncReminders(courses, quietHours);
    }
    state = AsyncValue.data(
      MedicationsState(
        courses: courses,
        intakes: intakes,
        quietHours: quietHours,
      ),
    );
  }

  Future<void> _syncReminders(
    List<MedicationCourse> courses,
    bool quietHours,
  ) async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final now = DateTime.now();
    for (final course in courses) {
      final id = course.id;
      if (id == null) continue;
      try {
        await scheduler.cancelMedicationReminder(id);
      } catch (_) {}
      if (!course.remind || !course.isActiveOn(now)) continue;
      final times = course.sortedTimes;
      for (var i = 0; i < times.length; i++) {
        final minutes = times[i];
        if (quietHours && isQuietTime(minutes)) continue;
        final dosage = course.dosage.trim();
        final body =
            'Принять: ${course.name}${dosage.isEmpty ? '' : ' · $dosage'}';
        try {
          await scheduler.scheduleMedicationReminder(
            medicationId: id,
            slotIndex: i,
            title: 'My HP · лекарства',
            body: body,
            minutes: minutes,
          );
        } catch (_) {
          // Планировщик недоступен — курс всё равно сохранён.
        }
      }
    }
  }
}
