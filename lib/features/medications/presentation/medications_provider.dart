import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_sync_service.dart';
import 'package:project_hp/features/medications/data/medication_repository.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';
import 'package:project_hp/features/medications/domain/entities/medication_summary.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';

final medicationRepositoryProvider = Provider<MedicationRepository>((ref) {
  return MedicationRepository(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Лёгкая сводка для профиля: не загружает курсы и отметки целиком.
final medicationSummaryProvider = FutureProvider<MedicationSummary>((
  ref,
) async {
  final repo = ref.watch(medicationRepositoryProvider);
  final now = ref.watch(clockProvider).now();
  return repo.getSummary(now);
});

class MedicationsState {
  final List<MedicationCourse> courses;
  final List<MedicationIntake> intakes;
  final List<MedicationIntake> recentIntakes;
  final bool quietHours;

  const MedicationsState({
    this.courses = const [],
    this.intakes = const [],
    this.recentIntakes = const [],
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
  static bool isQuietTime(int minutes) =>
      NotificationSyncService.isQuietTime(minutes);

  @override
  Future<MedicationsState> build() async {
    final repo = ref.read(medicationRepositoryProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final courses = await repo.getCourses();
    final intakes = await repo.getIntakes();
    final recentIntakes = await repo.getRecentIntakes();
    final quietRaw = await settings.getString(
      RemindersNotifier.quietHoursSettingKey,
    );
    return MedicationsState(
      courses: courses,
      intakes: intakes,
      recentIntakes: recentIntakes,
      quietHours: quietRaw != '0',
    );
  }

  /// Сохраняет курс без побочных эффектов планировщика уведомлений.
  Future<MedicationCourse> save(MedicationCourse course) async {
    final saved = await ref
        .read(medicationRepositoryProvider)
        .saveCourse(course);
    await _reload();
    ref.invalidate(medicationSummaryProvider);
    return saved;
  }

  Future<void> delete(int id) async {
    await ref.read(medicationRepositoryProvider).deleteCourse(id);
    await _reload();
    ref.invalidate(medicationSummaryProvider);
  }

  Future<void> toggleIntake({
    required int medicationId,
    required DateTime date,
    required int minutes,
    required bool taken,
  }) async {
    await ref
        .read(medicationRepositoryProvider)
        .setIntakeTaken(
          medicationId: medicationId,
          date: date,
          minutes: minutes,
          taken: taken,
        );
    await _reload();
  }

  Future<void> _reload() async {
    final repo = ref.read(medicationRepositoryProvider);
    final courses = await repo.getCourses();
    final intakes = await repo.getIntakes();
    final recentIntakes = await repo.getRecentIntakes();
    final quietHours = state.valueOrNull?.quietHours ?? true;
    state = AsyncValue.data(
      MedicationsState(
        courses: courses,
        intakes: intakes,
        recentIntakes: recentIntakes,
        quietHours: quietHours,
      ),
    );
  }
}
