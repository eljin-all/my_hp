import 'package:project_hp/core/data/settings_repository.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/medications/data/medication_repository.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/reminders/data/reminder_repository.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';

/// Единая точка синхронизации локальных уведомлений с данными в SQLite.
/// Провайдеры данных остаются чистыми и не планируют уведомления в build().
class NotificationSyncService {
  NotificationSyncService({
    required ReminderRepository reminders,
    required MedicationRepository medications,
    required SettingsRepository settings,
    required ReminderScheduler scheduler,
    required Clock clock,
  }) : _reminders = reminders,
       _medications = medications,
       _settings = settings,
       _scheduler = scheduler,
       _clock = clock;

  static const String quietHoursSettingKey = 'reminders_quiet_hours';

  final ReminderRepository _reminders;
  final MedicationRepository _medications;
  final SettingsRepository _settings;
  final ReminderScheduler _scheduler;
  final Clock _clock;

  static bool isQuietTime(int minutes) =>
      minutes >= 23 * 60 || minutes < 7 * 60;

  Future<bool> requestPermission() async {
    try {
      return await _scheduler.requestPermission();
    } catch (_) {
      return false;
    }
  }

  Future<bool> readQuietHours() async {
    final quietRaw = await _settings.getString(quietHoursSettingKey);
    return quietRaw != '0';
  }

  /// Полная синхронизация при запуске приложения и после восстановления бэкапа.
  Future<void> syncAll() async {
    final quietHours = await readQuietHours();
    final reminders = await _reminders.getReminders();
    for (final reminder in reminders) {
      await _applyReminder(reminder, quietHours);
    }
    final courses = await _medications.getCourses();
    for (final course in courses) {
      await _applyMedication(course, quietHours);
    }
  }

  Future<void> syncReminder(Reminder reminder, {bool? quietHours}) async {
    final effective = quietHours ?? await readQuietHours();
    await _applyReminder(reminder, effective);
  }

  Future<void> syncReminders(
    Iterable<Reminder> reminders, {
    bool? quietHours,
  }) async {
    final effective = quietHours ?? await readQuietHours();
    for (final reminder in reminders) {
      await _applyReminder(reminder, effective);
    }
  }

  Future<void> cancelReminder(int reminderId) async {
    try {
      await _scheduler.cancelReminder(reminderId);
    } catch (_) {}
  }

  /// Обновляет уведомления только для одного курса.
  Future<void> syncMedicationCourse(
    MedicationCourse course, {
    bool? quietHours,
  }) async {
    final effective = quietHours ?? await readQuietHours();
    await _applyMedication(course, effective);
  }

  Future<void> cancelMedication(int medicationId) async {
    try {
      await _scheduler.cancelMedicationReminder(medicationId);
    } catch (_) {}
  }

  Future<void> _applyReminder(Reminder reminder, bool quietHours) async {
    final id = reminder.id;
    if (id == null) return;
    final blockedByQuietHours = quietHours && reminder.isDuringQuietHours;
    try {
      if (reminder.enabled && !blockedByQuietHours) {
        await _scheduler.scheduleReminder(reminder);
      } else {
        await _scheduler.cancelReminder(id);
      }
    } catch (_) {
      // Планировщик недоступен — данные напоминания всё равно сохранены.
    }
  }

  Future<void> _applyMedication(
    MedicationCourse course,
    bool quietHours,
  ) async {
    final id = course.id;
    if (id == null) return;
    try {
      await _scheduler.cancelMedicationReminder(id);
    } catch (_) {}
    if (!course.remind || !course.isActiveOn(_clock.now())) return;
    final times = course.sortedTimes;
    for (var i = 0; i < times.length; i++) {
      final minutes = times[i];
      if (quietHours && isQuietTime(minutes)) continue;
      final dosage = course.dosage.trim();
      final body =
          'Принять: ${course.name}${dosage.isEmpty ? '' : ' · $dosage'}';
      try {
        await _scheduler.scheduleMedicationReminder(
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
