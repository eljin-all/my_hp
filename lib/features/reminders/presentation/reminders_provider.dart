import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_sync_service.dart';
import 'package:project_hp/features/reminders/data/reminder_repository.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) {
  return ReminderRepository(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

class RemindersState {
  final List<Reminder> reminders;
  final bool quietHours;

  const RemindersState({this.reminders = const [], this.quietHours = true});

  int get enabledCount =>
      reminders.where((r) => r.enabled && r.id != null).length;

  RemindersState copyWith({List<Reminder>? reminders, bool? quietHours}) {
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
  static const String quietHoursSettingKey =
      NotificationSyncService.quietHoursSettingKey;

  @override
  Future<RemindersState> build() async {
    final repo = ref.read(reminderRepositoryProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final reminders = await repo.getReminders();
    final quietRaw = await settings.getString(quietHoursSettingKey);
    return RemindersState(reminders: reminders, quietHours: quietRaw != '0');
  }

  Future<RemindersState> _current() async {
    final existing = state.valueOrNull;
    if (existing != null) return existing;
    return future;
  }

  /// Только сохраняет напоминание в БД. Права и планирование уведомлений —
  /// в NotificationSyncService.
  Future<Reminder> save(Reminder reminder) async {
    final current = await _current();
    final saved = await ref
        .read(reminderRepositoryProvider)
        .saveReminder(reminder);
    await _reload(current.quietHours);
    return saved;
  }

  Future<Reminder?> toggle(Reminder reminder, bool enabled) async {
    if (reminder.id == null) return null;
    final current = await _current();
    final saved = await ref
        .read(reminderRepositoryProvider)
        .saveReminder(reminder.copyWith(enabled: enabled));
    await _reload(current.quietHours);
    return saved;
  }

  Future<void> delete(Reminder reminder) async {
    final current = await _current();
    final id = reminder.id;
    if (id == null) return;
    await ref.read(reminderRepositoryProvider).deleteReminder(id);
    await _reload(current.quietHours);
  }

  Future<void> setQuietHours(bool enabled) async {
    final current = await _current();
    await ref
        .read(settingsRepositoryProvider)
        .setString(quietHoursSettingKey, enabled ? '1' : '0');
    state = AsyncValue.data(
      current.copyWith(reminders: current.reminders, quietHours: enabled),
    );
  }

  Future<void> _reload(bool quietHours) async {
    final reminders = await ref.read(reminderRepositoryProvider).getReminders();
    state = AsyncValue.data(
      RemindersState(reminders: reminders, quietHours: quietHours),
    );
  }
}
