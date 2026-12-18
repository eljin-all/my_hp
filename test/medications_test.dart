import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/backup/backup_cipher.dart';
import 'package:project_hp/core/backup/backup_service.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/notifications/notification_providers.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/medications/data/medication_repository.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/medications/domain/entities/medication_intake.dart';
import 'package:project_hp/features/medications/domain/services/medication_schedule.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';
import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';

class _FakeScheduler implements ReminderScheduler {
  bool permissionGranted = true;
  final List<Map<String, Object?>> scheduledMeds = [];
  final List<int> cancelledMeds = [];
  final List<Reminder> scheduledReminders = [];

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> scheduleReminder(Reminder reminder) async {
    scheduledReminders.add(reminder);
  }

  @override
  Future<void> cancelReminder(int reminderId) async {}

  @override
  Future<void> scheduleMedicationReminder({
    required int medicationId,
    required int slotIndex,
    required String title,
    required String body,
    required int minutes,
  }) async {
    scheduledMeds.add({
      'id': medicationId,
      'slot': slotIndex,
      'title': title,
      'body': body,
      'minutes': minutes,
    });
  }

  @override
  Future<void> cancelMedicationReminder(int medicationId) async {
    cancelledMeds.add(medicationId);
  }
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

  test('MedicationCourse: статусы, период, длительность и сортировка времени',
      () {
    final course = MedicationCourse(
      name: 'Омепразол',
      dosage: '20 мг',
      startDate: DateTime(2026, 12, 10),
      endDate: DateTime(2026, 12, 16),
      times: const [20 * 60, 8 * 60],
    );
    expect(course.periodLabel, 'с 10.12.2026 по 16.12.2026');
    expect(course.durationDays, 7);
    expect(course.timesLabel, '08:00, 20:00');
    expect(course.isActiveOn(DateTime(2026, 12, 10)), isTrue);
    expect(course.isActiveOn(DateTime(2026, 12, 16, 23, 59)), isTrue);
    expect(course.isPlannedOn(DateTime(2026, 12, 9)), isTrue);
    expect(course.isFinishedOn(DateTime(2026, 12, 17)), isTrue);
    expect(course.statusLabel(DateTime(2026, 12, 12)), 'Активен');
    expect(course.statusLabel(DateTime(2026, 12, 5)), 'Запланирован');
    expect(course.statusLabel(DateTime(2026, 12, 20)), 'Завершён');
    expect(course.remind, isTrue);

    final endless = course.copyWith(clearEndDate: true);
    expect(endless.endDate, isNull);
    expect(endless.periodLabel, 'с 10.12.2026 · бессрочно');
    expect(
      course
          .copyWith(
            startDate: DateTime(2026, 12, 10),
            endDate: DateTime(2026, 12, 10),
          )
          .periodLabel,
      'на 10.12.2026',
    );
  });

  test('план на день, приверженность и история приёмов', () {
    final now = DateTime(2026, 12, 18, 11, 30);
    final morning = MedicationCourse(
      id: 1,
      name: 'Утро',
      startDate: DateTime(2026, 12, 18),
      endDate: DateTime(2026, 12, 20),
      times: const [8 * 60, 20 * 60],
    );
    final planned = MedicationCourse(
      id: 2,
      name: 'Позже',
      startDate: DateTime(2026, 12, 25),
      times: const [9 * 60],
    );
    final intakes = [
      MedicationIntake(
        medicationId: 1,
        date: DateTime(2026, 12, 18),
        minutes: 8 * 60,
        takenAt: DateTime(2026, 12, 18, 8, 5),
      ),
    ];
    final plan = MedicationSchedule.buildTodayPlan(
      courses: [planned, morning],
      intakes: intakes,
      now: now,
    );
    expect(plan.activeCourses.map((c) => c.id).toList(), [1]);
    expect(plan.slots, hasLength(2));
    expect(plan.slots.first.taken, isTrue);
    expect(plan.slots.first.stateLabel, 'Принято');
    expect(plan.slots.last.stateLabel, 'Запланировано');
    expect(plan.takenCount, 1);
    expect(plan.total, 2);

    final adherence = MedicationSchedule.adherenceFor(
      course: morning,
      intakes: intakes,
      now: now,
    );
    // 18 декабря: утренний приём наступил и отмечен, вечерний ещё нет.
    expect(adherence.dueCount, 1);
    expect(adherence.takenCount, 1);
    expect(adherence.percent, 100);

    final evening = MedicationSchedule.adherenceFor(
      course: morning,
      intakes: intakes,
      now: DateTime(2026, 12, 18, 21),
    );
    expect(evening.dueCount, 2);
    expect(evening.takenCount, 1);
    expect(evening.missedCount, 1);
    expect(evening.percent, 50);

    // Заранее отмеченный сегодняшний приём тоже учитывается.
    final early = MedicationSchedule.adherenceFor(
      course: morning,
      intakes: [
        ...intakes,
        MedicationIntake(
          medicationId: 1,
          date: DateTime(2026, 12, 18),
          minutes: 20 * 60,
          takenAt: DateTime(2026, 12, 18, 9),
        ),
      ],
      now: now,
    );
    expect(early.dueCount, 2);
    expect(early.takenCount, 2);

    final history = MedicationSchedule.recentIntakes(
      [
        ...intakes,
        MedicationIntake(
          medicationId: 1,
          date: DateTime(2026, 12, 17),
          minutes: 8 * 60,
          takenAt: DateTime(2026, 12, 17, 8),
        ),
      ],
    );
    expect(history.first.date, DateTime(2026, 12, 18));
    expect(history.last.date, DateTime(2026, 12, 17));
  });

  test('MedicationRepository: CRUD, напоминания, отметки и удаление', () async {
    final repo = MedicationRepository(AppDatabase.instance);
    final created = await repo.saveCourse(
      MedicationCourse(
        name: '  Омепразол  ',
        dosage: ' 20 мг ',
        notes: ' после еды ',
        startDate: DateTime(2026, 12, 18, 15, 30),
        endDate: DateTime(2026, 12, 25),
        times: const [20 * 60, 8 * 60, 8 * 60, 2000],
        remind: false,
      ),
    );
    expect(created.id, isNotNull);
    expect(created.name, 'Омепразол');
    expect(created.remind, isFalse);
    expect(created.startDate, DateTime(2026, 12, 18));
    expect(created.times, [8 * 60, 20 * 60, 1439]);

    final list = await repo.getCourses();
    expect(list.single.remind, isFalse);

    await repo.setIntakeTaken(
      medicationId: created.id!,
      date: DateTime(2026, 12, 18, 12),
      minutes: 8 * 60,
      taken: true,
    );
    await repo.setIntakeTaken(
      medicationId: created.id!,
      date: DateTime(2026, 12, 18),
      minutes: 8 * 60,
      taken: true,
    );
    expect(await repo.getIntakes(), hasLength(1));

    await repo.setIntakeTaken(
      medicationId: created.id!,
      date: DateTime(2026, 12, 18),
      minutes: 8 * 60,
      taken: false,
    );
    expect(await repo.getIntakes(), isEmpty);

    await repo.setIntakeTaken(
      medicationId: created.id!,
      date: DateTime(2026, 12, 18),
      minutes: 9 * 60,
      taken: true,
    );
    await repo.deleteCourse(created.id!);
    expect(await repo.getCourses(), isEmpty);
    expect(await repo.getIntakes(), isEmpty);

    await expectLater(
      repo.saveCourse(
        MedicationCourse(
          name: '   ',
          startDate: DateTime(2026, 12, 18),
          times: const [9 * 60],
        ),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.saveCourse(
        MedicationCourse(
          name: 'Курс',
          startDate: DateTime(2026, 12, 18),
          endDate: DateTime(2026, 12, 17),
          times: const [9 * 60],
        ),
      ),
      throwsArgumentError,
    );

    final upserted = await repo.saveCourse(
      MedicationCourse(
        id: 999,
        name: 'Восстановленный',
        startDate: DateTime(2026, 12, 18),
        times: const [10 * 60],
      ),
    );
    expect(upserted.id, 999);
    expect((await repo.getCourses()).single.id, 999);
  });

  test('провайдер чистый, а NotificationSyncService планирует по одному курсу',
      () async {
    final clock = FixedClock(DateTime(2026, 12, 18, 12));
    final fake = _FakeScheduler();
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock),
        reminderSchedulerProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(medicationsProvider, (_, __) {});
    addTearDown(sub.close);
    await container.read(medicationsProvider.future);
    final notifier = container.read(medicationsProvider.notifier);
    final service = container.read(notificationSyncServiceProvider);

    // build() не трогает планировщик уведомлений.
    expect(fake.scheduledMeds, isEmpty);
    expect(fake.cancelledMeds, isEmpty);
    expect(await service.requestPermission(), isTrue);

    final saved = await notifier.save(
      MedicationCourse(
        name: 'Тест',
        dosage: '1 таб',
        startDate: clock.now(),
        times: const [8 * 60, 23 * 60 + 30],
        remind: true,
      ),
    );
    expect(saved.id, isNotNull);
    expect(fake.scheduledMeds, isEmpty);
    final quietHours =
        container.read(medicationsProvider).valueOrNull!.quietHours;
    expect(quietHours, isTrue);
    await service.syncMedicationCourse(saved, quietHours: quietHours);
    // Тихие часы 23:30 пропущены, 08:00 запланировано.
    expect(fake.scheduledMeds, hasLength(1));
    expect(fake.scheduledMeds.single['id'], saved.id);
    expect(fake.scheduledMeds.single['minutes'], 8 * 60);
    expect(fake.scheduledMeds.single['body'], contains('Тест'));
    expect(fake.scheduledMeds.single['slot'], 0);

    await notifier.toggleIntake(
      medicationId: saved.id!,
      date: clock.now(),
      minutes: 8 * 60,
      taken: true,
    );
    var state = container.read(medicationsProvider).valueOrNull!;
    expect(state.intakes, hasLength(1));
    expect(state.recentIntakes, hasLength(1));

    // Будущий курс не планируется до начала, а уведомления уже сохранённого
    // курса при этом не пересоздаются.
    fake.scheduledMeds.clear();
    fake.cancelledMeds.clear();
    final future = await notifier.save(
      MedicationCourse(
        name: 'Будущий',
        startDate: clock.now().add(const Duration(days: 30)),
        times: const [10 * 60],
        remind: true,
      ),
    );
    await service.syncMedicationCourse(future, quietHours: quietHours);
    expect(
      fake.scheduledMeds.any(
        (item) => (item['body'] as String).contains('Будущий'),
      ),
      isFalse,
    );
    expect(fake.cancelledMeds, contains(future.id));
    expect(fake.cancelledMeds, isNot(contains(saved.id)));

    // Без разрешения на уведомления UI сохраняет курс с выключенными
    // напоминаниями; сервис только отменяет старые уведомления.
    fake.permissionGranted = false;
    expect(await service.requestPermission(), isFalse);
    final denied = await notifier.save(
      MedicationCourse(
        name: 'Без прав',
        startDate: clock.now(),
        times: const [11 * 60],
        remind: false,
      ),
    );
    await service.syncMedicationCourse(denied, quietHours: quietHours);
    expect(
      container
          .read(medicationsProvider)
          .valueOrNull!
          .courseById(denied.id!)!
          .remind,
      isFalse,
    );
    expect(
      fake.scheduledMeds.any((item) => item['id'] == denied.id),
      isFalse,
    );

    fake.cancelledMeds.clear();
    await notifier.delete(saved.id!);
    await service.cancelMedication(saved.id!);
    state = container.read(medicationsProvider).valueOrNull!;
    expect(state.courseById(saved.id!), isNull);
    expect(state.intakes, isEmpty);
    expect(fake.cancelledMeds, contains(saved.id));

    // Сводка для профиля не требует загрузки всех данных.
    final summary = await container.read(medicationSummaryProvider.future);
    expect(summary.totalCourses, 2);
    expect(summary.activeCourses, 1); // «Без прав» активен, «Будущий» — нет
  });

  test('история приёмов читается из SQLite с лимитом и сортировкой', () async {
    final clock = FixedClock(DateTime(2026, 12, 18, 12));
    final repo = MedicationRepository(AppDatabase.instance, clock: clock);
    final course = await repo.saveCourse(
      MedicationCourse(
        name: 'Курс',
        startDate: DateTime(2026, 12, 10),
        times: const [8 * 60],
      ),
    );
    for (final day in [10, 12, 11, 18]) {
      await repo.setIntakeTaken(
        medicationId: course.id!,
        date: DateTime(2026, 12, day),
        minutes: 8 * 60,
        taken: true,
      );
    }
    final recent = await repo.getRecentIntakes(limit: 2);
    expect(recent.map((e) => e.date.day).toList(), [18, 12]);
    final summary = await repo.getSummary(clock.now());
    expect(summary.totalCourses, 1);
    expect(summary.activeCourses, 1);
  });

  test('бэкап включает лекарства и отметки, старый бэкап открывается',
      () async {
    final db = AppDatabase.instance;
    final repo = MedicationRepository(db);
    final course = await repo.saveCourse(
      MedicationCourse(
        name: 'Магний',
        dosage: '400 мг',
        startDate: DateTime(2026, 12, 18),
        endDate: DateTime(2026, 12, 24),
        times: const [8 * 60, 20 * 60],
        remind: false,
      ),
    );
    await repo.setIntakeTaken(
      medicationId: course.id!,
      date: DateTime(2026, 12, 18),
      minutes: 8 * 60,
      taken: true,
    );
    final service = BackupService(db);
    final bytes = await service.exportBytes('strong-pass');
    await repo.deleteCourse(course.id!);
    expect(await repo.getCourses(), isEmpty);

    await service.importBytes(bytes, 'strong-pass');
    final restoredCourses = await repo.getCourses();
    expect(restoredCourses, hasLength(1));
    expect(restoredCourses.single.name, 'Магний');
    expect(restoredCourses.single.remind, isFalse);
    final restoredIntakes = await repo.getIntakes();
    expect(restoredIntakes, hasLength(1));

    final oldSnapshot = {
      'format': BackupService.snapshotFormat,
      'version': BackupService.snapshotVersion,
      'created_at': DateTime(2026, 12, 18).toIso8601String(),
      'data': {
        'settings': {'legacy_migrated': '1'},
      },
    };
    final oldEnvelope =
        await BackupCipher().encryptJson(oldSnapshot, 'secret1');
    await service.importBytes(
      Uint8List.fromList(utf8.encode(oldEnvelope)),
      'secret1',
    );
    expect(await repo.getCourses(), isEmpty);
    expect(await repo.getIntakes(), isEmpty);
  });

  test('обновление схемы БД v2 -> v3 создаёт таблицы лекарств', () async {
    final tempDir = await Directory.systemTemp.createTemp('my_hp_meds_db_');
    final path = p.join(tempDir.path, 'my_hp.db');
    final old = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE settings (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
          await db.insert('settings', {
            'key': 'legacy_migrated',
            'value': '1',
          });
        },
      ),
    );
    await old.close();

    await AppDatabase.instance.close();
    final previousPath = AppDatabase.overridePath;
    AppDatabase.overridePath = path;
    try {
      final repo = MedicationRepository(AppDatabase.instance);
      final saved = await repo.saveCourse(
        MedicationCourse(
          name: 'Тест',
          startDate: DateTime(2026, 12, 18),
          times: const [9 * 60],
        ),
      );
      expect(saved.id, isNotNull);
      await repo.setIntakeTaken(
        medicationId: saved.id!,
        date: DateTime(2026, 12, 18),
        minutes: 9 * 60,
        taken: true,
      );
      expect(await repo.getIntakes(), hasLength(1));
    } finally {
      await AppDatabase.instance.close();
      AppDatabase.overridePath = previousPath;
      await tempDir.delete(recursive: true);
    }
  });
}
