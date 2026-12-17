import 'package:project_hp/features/reminders/domain/entities/reminder.dart';

/// Контракт планировщика локальных уведомлений.
abstract class ReminderScheduler {
  Future<bool> requestPermission();

  Future<void> scheduleReminder(Reminder reminder);

  Future<void> cancelReminder(int reminderId);

  /// Ежедневное напоминание о приёме лекарства (один слот расписания).
  Future<void> scheduleMedicationReminder({
    required int medicationId,
    required int slotIndex,
    required String title,
    required String body,
    required int minutes,
  }) async {}

  Future<void> cancelMedicationReminder(int medicationId) async {}
}
