import 'package:project_hp/features/reminders/domain/entities/reminder.dart';

/// Контракт планировщика локальных уведомлений.
abstract class ReminderScheduler {
  Future<bool> requestPermission();

  Future<void> scheduleReminder(Reminder reminder);

  Future<void> cancelReminder(int reminderId);
}
