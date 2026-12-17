import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/features/reminders/data/local_notification_scheduler.dart';
import 'package:project_hp/features/reminders/data/reminder_repository.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) {
  return ReminderRepository(ref.watch(appDatabaseProvider));
});

final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  return LocalNotificationScheduler();
});

class RemindersState {
  final List<Reminder> reminders;
  final bool quietHours;

  const RemindersState({
    this.reminders = const [],
    this.quietHours = true,
  });

  int get enabledCount =>
      reminders.where((r) => r.enabled && r.id != null).length;

  RemindersState copyWith({
    List<Reminder>? reminders,
    bool? quietHours,
  }) {
    return RemindersState(
      reminders: reminders ?? this.reminders,
      quietHours: quietHours ?? this.quietHours,
    );
  }
}

final remindersProvider =
    AsyncNotifierProvider<RemindersNotifier, RemindersState>(
  RemindersNotifier.new,
);

class RemindersNotifier extends AsyncNotifier<RemindersState> {
  static const String quietHoursSettingKey = 'reminders_quiet_hours';

  @override
  Future<RemindersState> build() async {
    final repo = ref.read(reminderRepositoryProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final reminders = await repo.getReminders();
    final quietRaw = await settings.getString(quietHoursSettingKey);
    final quietHours = quietRaw != '0';
    for (final reminder in reminders) {
      await _applySchedule(reminder, quietHours);
    }
    return RemindersState(reminders: reminders, quietHours: quietHours);
  }

  Future<RemindersState> _current() async {
    final existing = state.valueOrNull;
    if (existing != null) return existing;
    return future;
  }

  Future<bool> save(Reminder reminder) async {
    final current = await _current();
    var toSave = reminder;
    var permissionGranted = true;
    if (toSave.enabled) {
      permissionGranted =
          await ref.read(reminderSchedulerProvider).requestPermission();
      if (!permissionGranted) {
        toSave = toSave.copyWith(enabled: false);
      }
    }
    final saved =
        await ref.read(reminderRepositoryProvider).saveReminder(toSave);
    await _applySchedule(saved, current.quietHours);
    await _reload(current.quietHours);
    return permissionGranted;
  }

  Future<bool> toggle(Reminder reminder, bool enabled) async {
    final current = await _current();
    if (enabled) {
      final granted =
          await ref.read(reminderSchedulerProvider).requestPermission();
      if (!granted) return false;
    }
    if (reminder.id == null) return false;
    final updated = reminder.copyWith(enabled: enabled);
    final saved =
        await ref.read(reminderRepositoryProvider).saveReminder(updated);
    await _applySchedule(saved, current.quietHours);
    await _reload(current.quietHours);
    return true;
  }

  Future<void> delete(Reminder reminder) async {
    final current = await _current();
    final id = reminder.id;
    if (id == null) return;
    await ref.read(reminderRepositoryProvider).deleteReminder(id);
    try {
      await ref.read(reminderSchedulerProvider).cancelReminder(id);
    } catch (_) {}
    await _reload(current.quietHours);
  }

  Future<void> setQuietHours(bool enabled) async {
    final current = await _current();
    await ref
        .read(settingsRepositoryProvider)
        .setString(quietHoursSettingKey, enabled ? '1' : '0');
    for (final reminder in current.reminders) {
      await _applySchedule(reminder, enabled);
    }
    state = AsyncValue.data(
      current.copyWith(reminders: current.reminders, quietHours: enabled),
    );
  }

  Future<void> _reload(bool quietHours) async {
    final reminders =
        await ref.read(reminderRepositoryProvider).getReminders();
    state = AsyncValue.data(
      RemindersState(reminders: reminders, quietHours: quietHours),
    );
  }

  Future<void> _applySchedule(Reminder reminder, bool quietHours) async {
    final id = reminder.id;
    if (id == null) return;
    final scheduler = ref.read(reminderSchedulerProvider);
    final blockedByQuietHours =
        quietHours && reminder.isDuringQuietHours;
    try {
      if (reminder.enabled && !blockedByQuietHours) {
        await scheduler.scheduleReminder(reminder);
      } else {
        await scheduler.cancelReminder(id);
      }
    } catch (_) {
      // Планировщик недоступен — данные напоминания всё равно сохранены.
    }
  }
}
