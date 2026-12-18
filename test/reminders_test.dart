import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/backup/backup_service.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/features/reminders/data/reminder_repository.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';
import 'package:project_hp/features/reminders/presentation/reminders_provider.dart';

class _FakeReminderScheduler implements ReminderScheduler {
  bool permissionGranted = true;
  final List<Reminder> scheduled = [];
  final List<int> cancelled = [];

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> scheduleReminder(Reminder reminder) async {
    scheduled.add(reminder);
  }

  @override
  Future<void> cancelReminder(int reminderId) async {
    cancelled.add(reminderId);
  }

  @override
  Future<void> scheduleMedicationReminder({
    required int medicationId,
    required int slotIndex,
    required String title,
    required String body,
    required int minutes,
  }) async {}

  @override
  Future<void> cancelMedicationReminder(int medicationId) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    AppDatabase.overridePath = inMemoryDatabasePath;
  });

  setUp(() async {
    await AppDatabase.instance.close();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  test('Reminder: время, дни недели и тихие часы', () {
    const reminder = Reminder(
      title: 'Сон',
      minutes: 22 * 60 + 30,
      weekdaysMask: Reminder.workdaysMask,
    );
    expect(reminder.timeLabel, '22:30');
    expect(reminder.weekdaysLabel, 'Будни');
    expect(reminder.selectedWeekdays, [0, 1, 2, 3, 4]);
    expect(reminder.isDuringQuietHours, isFalse);

    const night = Reminder(
      title: 'Ночь',
      minutes: 23 * 60 + 15,
      weekdaysMask: Reminder.allDaysMask,
    );
    expect(night.isDuringQuietHours, isTrue);
    const early = Reminder(
      title: 'Рано',
      minutes: 6 * 60 + 59,
      weekdaysMask: Reminder.allDaysMask,
    );
    expect(early.isDuringQuietHours, isTrue);
    const morning = Reminder(
      title: 'Утро',
      minutes: 7 * 60,
      weekdaysMask: Reminder.allDaysMask,
    );
    expect(morning.isDuringQuietHours, isFalse);

    expect(
      const Reminder(
        title: 'Выходные',
        minutes: 600,
        weekdaysMask: Reminder.weekendMask,
      ).weekdaysLabel,
      'Выходные',
    );
    expect(
      const Reminder(
        title: 'Каждый',
        minutes: 600,
      ).weekdaysLabel,
      'Каждый день',
    );
  });

  test('nextReminderOccurrence выбирает ближайший нужный день и время', () {
    final monday = DateTime(2026, 1, 5, 10, 0); // понедельник
    expect(
      nextReminderOccurrence(now: monday, weekdayIndex: 0, minutes: 11 * 60),
      DateTime(2026, 1, 5, 11, 0),
    );
    expect(
      nextReminderOccurrence(now: monday, weekdayIndex: 0, minutes: 9 * 60),
      DateTime(2026, 1, 12, 9, 0),
    );
    expect(
      nextReminderOccurrence(
        now: monday,
        weekdayIndex: 2,
        minutes: 8 * 60 + 30,
      ),
      DateTime(2026, 1, 7, 8, 30),
    );
    expect(
      nextReminderOccurrence(now: monday, weekdayIndex: 6, minutes: 23 * 60),
      DateTime(2026, 1, 11, 23, 0),
    );
  });

  test('ReminderRepository сохраняет, обновляет и удаляет напоминания',
      () async {
    final repo = ReminderRepository(AppDatabase.instance);
    final created = await repo.saveReminder(
      const Reminder(
        title: '  Записать день  ',
        minutes: 20 * 60,
        weekdaysMask: Reminder.workdaysMask,
      ),
    );
    expect(created.id, isNotNull);
    expect(created.title, 'Записать день');

    final list = await repo.getReminders();
    expect(list, hasLength(1));
    expect(list.first.timeLabel, '20:00');
    expect(list.first.weekdaysMask, Reminder.workdaysMask);

    final updated = await repo.saveReminder(
      created.copyWith(title: 'Итоги дня', minutes: 21 * 60 + 15),
    );
    final afterUpdate = await repo.getReminders();
    expect(afterUpdate, hasLength(1));
    expect(afterUpdate.first.title, 'Итоги дня');
    expect(afterUpdate.first.timeLabel, '21:15');
    expect(updated.minutes, 21 * 60 + 15);

    await repo.deleteReminder(created.id!);
    expect(await repo.getReminders(), isEmpty);

    // Сохранение с несуществующим id не теряет напоминание.
    final upserted = await repo.saveReminder(
      const Reminder(
        id: 999,
        title: 'Восстановленное',
        minutes: 7 * 60 + 5,
      ),
    );
    expect(upserted.id, 999);
    final restored = await repo.getReminders();
    expect(restored.single.id, 999);
    expect(restored.single.title, 'Восстановленное');
    expect(restored.single.timeLabel, '07:05');
  });

  test('провайдер напоминаний чистый, а сервис применяет права и тихие часы',
      () async {
    final fake = _FakeReminderScheduler();
    final container = ProviderContainer(
      overrides: [reminderSchedulerProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(remindersProvider, (_, __) {});
    addTearDown(sub.close);
    await container.read(remindersProvider.future);

    final notifier = container.read(remindersProvider.notifier);
    final service = container.read(notificationSyncServiceProvider);
    // build() только загружает данные и ничего не планирует.
    expect(fake.scheduled, isEmpty);
    expect(fake.cancelled, isEmpty);
    expect(await service.requestPermission(), isTrue);

    final dayReminder = await notifier.save(
      const Reminder(title: 'Записать день', minutes: 20 * 60),
    );
    expect(fake.scheduled, isEmpty);
    await service.syncReminder(dayReminder);
    expect(fake.scheduled, hasLength(1));
    expect(fake.scheduled.single.title, 'Записать день');

    fake.permissionGranted = false;
    expect(await service.requestPermission(), isFalse);
    final denied = await notifier.save(
      const Reminder(
        title: 'Без прав',
        minutes: 12 * 60,
        enabled: false,
      ),
    );
    await service.syncReminder(denied);
    final stateAfterDenied =
        container.read(remindersProvider).valueOrNull!;
    final savedDenied =
        stateAfterDenied.reminders.firstWhere((r) => r.title == 'Без прав');
    expect(savedDenied.enabled, isFalse);
    expect(fake.cancelled, contains(denied.id));

    fake.permissionGranted = true;
    fake.scheduled.clear();
    fake.cancelled.clear();
    final quietReminder = await notifier.save(
      const Reminder(title: 'Ночью', minutes: 23 * 60 + 30),
    );
    await service.syncReminder(quietReminder);
    expect(fake.scheduled, isEmpty);
    expect(fake.cancelled, contains(quietReminder.id));

    await notifier.setQuietHours(false);
    expect(
      container.read(remindersProvider).valueOrNull!.quietHours,
      isFalse,
    );
    expect(fake.scheduled, isEmpty);
    await service.syncReminders(
      container.read(remindersProvider).valueOrNull!.reminders,
    );
    expect(
      fake.scheduled.any((r) => r.title == 'Ночью'),
      isTrue,
    );

    final night = container
        .read(remindersProvider)
        .valueOrNull!
        .reminders
        .firstWhere((r) => r.title == 'Ночью');
    final toggled = await notifier.toggle(night, false);
    expect(toggled, isNotNull);
    await service.syncReminder(toggled!);
    fake.cancelled.clear();
    await notifier.delete(night);
    await service.cancelReminder(night.id!);
    expect(
      container
          .read(remindersProvider)
          .valueOrNull!
          .reminders
          .any((r) => r.title == 'Ночью'),
      isFalse,
    );
    expect(fake.cancelled, contains(night.id));
    expect(container.read(remindersProvider).valueOrNull!.quietHours, isFalse);
  });

  test('напоминания сохраняются в зашифрованном бэкапе', () async {
    final repo = ReminderRepository(AppDatabase.instance);
    await repo.saveReminder(
      const Reminder(
        title: 'Витамины',
        minutes: 9 * 60,
        weekdaysMask: Reminder.weekendMask,
        enabled: false,
      ),
    );
    final service = BackupService(AppDatabase.instance);
    final bytes = await service.exportBytes('secret1');
    final db = await AppDatabase.instance.database;
    await db.delete('reminders');
    expect(await repo.getReminders(), isEmpty);

    await service.importBytes(bytes, 'secret1');
    final restored = await repo.getReminders();
    expect(restored, hasLength(1));
    expect(restored.single.title, 'Витамины');
    expect(restored.single.timeLabel, '09:00');
    expect(restored.single.weekdaysMask, Reminder.weekendMask);
    expect(restored.single.enabled, isFalse);
  });
}
