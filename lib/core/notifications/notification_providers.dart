import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_sync_service.dart';
import 'package:project_hp/features/medications/data/medication_repository.dart';
import 'package:project_hp/features/reminders/data/local_notification_scheduler.dart';
import 'package:project_hp/features/reminders/data/reminder_repository.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';

final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  return LocalNotificationScheduler();
});

final notificationSyncServiceProvider = Provider<NotificationSyncService>((
  ref,
) {
  final clock = ref.watch(clockProvider);
  return NotificationSyncService(
    reminders: ReminderRepository(ref.watch(appDatabaseProvider), clock: clock),
    medications: MedicationRepository(
      ref.watch(appDatabaseProvider),
      clock: clock,
    ),
    settings: ref.watch(settingsRepositoryProvider),
    scheduler: ref.watch(reminderSchedulerProvider),
    clock: clock,
  );
});
