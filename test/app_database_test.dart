import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/backup/backup_cipher.dart';
import 'package:project_hp/core/backup/backup_service.dart';
import 'package:project_hp/core/data/settings_repository.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/ai/data/ai_chat_repository.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/catalog/data/selection_repository.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_activities_provider.dart';
import 'package:project_hp/features/catalog/presentation/selected_traumas_provider.dart';
import 'package:project_hp/features/diary/data/diary_repository.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/emergency/data/emergency_repository.dart';
import 'package:project_hp/features/hp/data/hp_repository.dart';
import 'package:project_hp/features/profile/data/profile_repository.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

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

  test('переносит старые данные из SharedPreferences в SQLite', () async {
    final diaryDate = DateTime(2026, 12, 10, 9, 30);
    final hpTime = DateTime(2026, 12, 10, 10, 0);
    SharedPreferences.setMockInitialValues({
      'user_profile': jsonEncode({
        'name': 'Алексей',
        'age': 34,
        'height': 178.0,
        'weight': 74.5,
        'gender': 'male',
      }),
      'user_avatar': 'base64-avatar',
      'theme_mode': 'dark',
      'user_diseases': ['J10', 'G43'],
      'disease_params': jsonEncode({'J10': 3.0, 'G43': 2.0}),
      'user_traumas': ['52'],
      'trauma_params': jsonEncode({'52': 1.0}),
      'user_activities': ['1', '5'],
      'activity_params': jsonEncode({'1': 4.0, '5': 6.0}),
      'diary_entries': jsonEncode([
        DiaryEntry(
          id: 'd1',
          date: diaryDate,
          mood: 4,
          energy: 3,
          sleepHours: 7.5,
          note: 'Старая запись',
        ).toJson(),
      ]),
      'hp_history': jsonEncode([
        {'hp': 90, 'time': hpTime.toIso8601String()},
        {'hp': 80, 'time': hpTime.add(const Duration(hours: 1)).toIso8601String()},
      ]),
      'call_ambulance': true,
      'ambulance_phone': '103',
      'critical_threshold': 25,
    });

    final db = AppDatabase.instance;
    final profile = ProfileRepository(db);
    final selections = SelectionRepository(db);
    final diary = DiaryRepository(db);
    final hp = HpRepository(db, SettingsRepository(db));
    final emergency = EmergencyRepository(SettingsRepository(db));
    final settings = SettingsRepository(db);

    final user = await profile.getUser();
    expect(user, isNotNull);
    expect(user!.name, 'Алексей');
    expect(user.age, 34);
    expect(user.height, 178.0);
    expect(user.weight, 74.5);
    expect(user.gender, 'male');
    expect(await profile.getAvatar(), 'base64-avatar');

    expect(await selections.getDiseases(), ['J10', 'G43']);
    expect(await selections.getDiseaseParams(), {'J10': 3.0, 'G43': 2.0});
    expect(await selections.getTraumas(), [52]);
    expect(await selections.getTraumaParams(), {52: 1.0});
    expect(await selections.getActivities(), [1, 5]);
    expect(await selections.getActivityParams(), {1: 4.0, 5: 6.0});

    final entries = await diary.load();
    expect(entries, hasLength(1));
    expect(entries.first.id, 'd1');
    expect(entries.first.note, 'Старая запись');
    expect(entries.first.mood, 4);
    expect(entries.first.sleepHours, 7.5);

    final history = await hp.getHistory();
    expect(history.map((e) => e.hp).toList(), [90, 80]);
    expect(history.first.time, hpTime);

    final emergencySettings = await emergency.getSettings();
    expect(emergencySettings.enabled, isTrue);
    expect(emergencySettings.phone, '103');
    expect(emergencySettings.threshold, 25);

    expect(await settings.getString('theme_mode'), 'dark');
    expect(await settings.getString('legacy_migrated'), '1');

    // Повторное открытие не должно дублировать данные миграции.
    await db.close();
    expect(await diary.load(), hasLength(1));
    expect(await selections.getDiseases(), ['J10', 'G43']);
  });

  test('миграция устойчива к повреждённому JSON и старым полям', () async {
    SharedPreferences.setMockInitialValues({
      'user_profile': '{сломанный json',
      'age': 45,
      'height': 182.0,
      'weight': 90.0,
      'gender': 'female',
      'diary_entries': 'не json',
      'hp_history': jsonEncode([
        {'hp': 'bad', 'time': 'x'},
        {'hp': 55, 'time': DateTime(2026, 1, 2).toIso8601String()},
      ]),
    });
    final db = AppDatabase.instance;
    final profile = await ProfileRepository(db).getUser();
    expect(profile, isNotNull);
    expect(profile!.name, 'Друг');
    expect(profile.age, 45);
    expect(profile.height, 182.0);
    expect(profile.weight, 90.0);
    expect(profile.gender, 'female');
    expect(await DiaryRepository(db).load(), isEmpty);
    final hp = await HpRepository(db, SettingsRepository(db)).getHistory();
    expect(hp.map((e) => e.hp).toList(), [55]);
  });

  test('репозитории сохраняют изменения и порядок выбранных записей', () async {
    final db = AppDatabase.instance;
    final profile = ProfileRepository(db);
    await profile.saveUser(
      const UserModel(name: 'Мария', age: 29, height: 168, weight: 60, gender: 'female'),
    );
    await profile.saveAvatar('avatar');
    await profile.saveUser(
      const UserModel(name: 'Мария К.', age: 30, height: 168, weight: 61, gender: 'female'),
    );
    final saved = await profile.getUser();
    expect(saved!.name, 'Мария К.');
    expect(await profile.getAvatar(), 'avatar');
    await profile.saveAvatar(null);
    expect(await profile.getAvatar(), isNull);

    final selections = SelectionRepository(db);
    await selections.saveDiseases(['G43', 'J10', 'G43']);
    expect(await selections.getDiseases(), ['G43', 'J10']);
    await selections.saveDiseaseParam('J10', 4.0);
    await selections.saveDiseases(['J10', 'G43']);
    expect(await selections.getDiseases(), ['J10', 'G43']);
    expect(await selections.getDiseaseParams(), {'G43': 1.0, 'J10': 4.0});
    await selections.removeDiseaseParam('G43');
    expect(await selections.getDiseases(), ['J10']);

    await selections.saveTraumas([52, 37]);
    await selections.saveTraumaParam(37, 5.0);
    expect(await selections.getTraumas(), [52, 37]);
    expect(await selections.getTraumaParams(), {52: 1.0, 37: 5.0});
    await selections.saveTraumaTracking(
      37,
      param: 5.0,
      startedAt: DateTime(2026, 12, 1),
      durationDays: 7,
    );
    await selections.saveTraumas([37]);
    final details = await selections.getTraumaDetails();
    expect(details[37]!.param, 5.0);
    expect(details[37]!.startedAt, DateTime(2026, 12, 1));
    expect(details[37]!.durationDays, 7);
    expect(details[37]!.trackingLabel, 'с 01.12.2026 · 7 дн.');
    await selections.removeTraumaParam(52);
    expect(await selections.getTraumas(), [37]);

    await selections.saveActivities([1, 5]);
    await selections.saveActivityParam(1, 7.0);
    expect(await selections.getActivities(), [1, 5]);
    expect(await selections.getActivityParams(), {1: 7.0, 5: 1.0});

    await selections.clearSelections();
    expect(await selections.getDiseases(), isEmpty);
    expect(await selections.getTraumas(), isEmpty);
    expect(await selections.getActivities(), isEmpty);
  });

  test('параллельный выбор записей через провайдеры не теряет данные',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final sub1 = container.listen(selectedDiseasesProvider, (_, __) {});
    final sub2 = container.listen(selectedTraumasProvider, (_, __) {});
    final sub3 = container.listen(selectedActivitiesProvider, (_, __) {});
    addTearDown(sub1.close);
    addTearDown(sub2.close);
    addTearDown(sub3.close);

    await Future.wait([
      container.read(selectedDiseasesProvider.notifier).select('J10', param: 2),
      container.read(selectedDiseasesProvider.notifier).select('G43'),
      container.read(selectedTraumasProvider.notifier).select(52),
      container.read(selectedTraumasProvider.notifier).select(37),
      container.read(selectedActivitiesProvider.notifier).select(1),
      container.read(selectedActivitiesProvider.notifier).select(7),
    ]);

    expect(
      container.read(selectedDiseasesProvider).valueOrNull?.toSet(),
      {'J10', 'G43'},
    );
    expect(
      container.read(selectedTraumasProvider).valueOrNull?.toSet(),
      {52, 37},
    );
    expect(
      container.read(selectedActivitiesProvider).valueOrNull?.toSet(),
      {1, 7},
    );

    final selections = SelectionRepository(AppDatabase.instance);
    expect(await selections.getDiseases(), unorderedEquals(['J10', 'G43']));
    expect(await selections.getDiseaseParam('J10'), 2.0);
    expect(await selections.getTraumas(), unorderedEquals([52, 37]));
    expect(await selections.getActivities(), unorderedEquals([1, 7]));

    await container.read(selectedDiseasesProvider.notifier).updateParam(
          'J10',
          5,
        );
    expect(
      container.read(selectedDiseasesProvider).valueOrNull,
      contains('J10'),
    );
    expect(await selections.getDiseaseParam('J10'), 5.0);

    final detailsSub =
        container.listen(selectedTraumaDetailsProvider, (_, __) {});
    addTearDown(detailsSub.close);
    await container.read(selectedTraumaDetailsProvider.future);
    await container.read(selectedTraumasProvider.notifier).updateTracking(
          52,
          param: 1,
          startedAt: DateTime(2026, 2, 2),
          durationDays: 3,
        );
    final details =
        await container.read(selectedTraumaDetailsProvider.future);
    expect(details[52]!.startedAt, DateTime(2026, 2, 2));
    expect(details[52]!.durationDays, 3);
  });

  test('дневник, история HP и экстренные настройки работают через репозитории', () async {
    final db = AppDatabase.instance;
    final diary = DiaryRepository(db);
    final settings = SettingsRepository(db);
    final hp = HpRepository(db, settings);
    final emergency = EmergencyRepository(settings);

    await diary.add(
      DiaryEntry(
        id: 'old',
        date: DateTime(2026, 1, 1),
        mood: 3,
        energy: 3,
        sleepHours: 8,
        note: 'первая',
      ),
    );
    await diary.add(
      DiaryEntry(
        id: 'new',
        date: DateTime(2026, 1, 2),
        mood: 5,
        energy: 4,
        sleepHours: 7,
        note: 'вторая',
      ),
    );
    expect((await diary.load()).map((e) => e.id).toList(), ['new', 'old']);
    await diary.delete('old');
    expect((await diary.load()).map((e) => e.id).toList(), ['new']);

    await hp.addRecord(90);
    await hp.addRecord(90);
    expect((await hp.getHistory()).map((e) => e.hp).toList(), [90]);
    await hp.addRecord(80);
    expect((await hp.getHistory()).map((e) => e.hp).toList(), [90, 80]);

    await hp.saveReviveBonus(10);
    expect(await hp.getReviveBonus(), 10);
    await hp.saveReviveBonus(10, duration: const Duration(seconds: -1));
    expect(await hp.getReviveBonus(), 0);

    await emergency.saveSettings(enabled: true, phone: '112', threshold: 20);
    final emergencySettings = await emergency.getSettings();
    expect(emergencySettings.enabled, isTrue);
    expect(emergencySettings.phone, '112');
    expect(emergencySettings.threshold, 20);

    await hp.clearHistory();
    expect(await hp.getHistory(), isEmpty);
  });

  test('обновление схемы БД v1 -> v2 добавляет поля симптомов и напоминания',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('my_hp_db_upgrade_');
    final path = p.join(tempDir.path, 'my_hp.db');
    final old = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE settings (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE selected_traumas (
              trauma_id INTEGER PRIMARY KEY,
              param REAL NOT NULL,
              sort_order INTEGER NOT NULL
            )
          ''');
          await db.insert('selected_traumas', {
            'trauma_id': 52,
            'param': 1.0,
            'sort_order': 0,
          });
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
      final db = await AppDatabase.instance.database;
      final columns = await db.rawQuery('PRAGMA table_info(selected_traumas)');
      final names = columns.map((c) => c['name']).toList();
      expect(names, containsAll(['started_at', 'duration_days']));
      final rows = await db.query('selected_traumas');
      expect(rows.single['trauma_id'], 52);
      expect(rows.single['started_at'], isNull);
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'reminders'",
      );
      expect(tables, hasLength(1));
    } finally {
      await AppDatabase.instance.close();
      AppDatabase.overridePath = previousPath;
      await tempDir.delete(recursive: true);
    }
  });

  test('бэкап пустой базы и защита от повреждённых данных', () async {
    final db = AppDatabase.instance;
    final profile = ProfileRepository(db);
    final diary = DiaryRepository(db);
    final service = BackupService(db);

    await expectLater(
      service.exportBytes(''),
      throwsA(isA<BackupException>()),
    );
    await expectLater(
      service.importBytes(utf8.encode('not a backup'), '123456'),
      throwsA(isA<BackupException>()),
    );

    // Валидный конверт, но чужой формат снимка не должен менять данные.
    await profile.saveUser(
      const UserModel(name: 'Кира', age: 25, height: 165, weight: 55, gender: 'female'),
    );
    final wrongFormat = await BackupCipher().encryptJson(
      {'format': 'other', 'version': 1, 'data': <String, dynamic>{}},
      'secret1',
    );
    await expectLater(
      service.importBytes(utf8.encode(wrongFormat), 'secret1'),
      throwsA(isA<BackupException>()),
    );
    expect((await profile.getUser())!.name, 'Кира');

    // Снимок с будущей версией схемы данных не применяется.
    final futureSchema = await BackupCipher().encryptJson(
      {
        'format': BackupService.snapshotFormat,
        'version': BackupService.snapshotVersion,
        'schema_version': BackupService.snapshotSchemaVersion + 1,
        'data': <String, dynamic>{},
      },
      'secret1',
    );
    await expectLater(
      service.importBytes(utf8.encode(futureSchema), 'secret1'),
      throwsA(isA<BackupException>()),
    );
    expect((await profile.getUser())!.name, 'Кира');

    // Пустой снимок (без профиля) корректно восстанавливается.
    await profile.saveUser(
      const UserModel(name: 'Temp', age: 30, height: 170, weight: 65, gender: 'male'),
    );
    await diary.add(
      DiaryEntry(
        id: 'temp',
        date: DateTime(2026, 2, 2),
        mood: 3,
        energy: 3,
        sleepHours: 8,
        note: 'temp',
      ),
    );
    // Экспортируем снимок без профиля/дневника.
    final raw = await db.database;
    await raw.delete('profile');
    await raw.delete('diary_entries');
    final emptyBackup = await service.exportBytes('secret2');

    await profile.saveUser(
      const UserModel(name: 'После', age: 31, height: 171, weight: 66, gender: 'male'),
    );
    await diary.add(
      DiaryEntry(
        id: 'after',
        date: DateTime(2026, 2, 3),
        mood: 4,
        energy: 4,
        sleepHours: 7,
        note: 'after',
      ),
    );
    await service.importBytes(emptyBackup, 'secret2');
    expect(await profile.getUser(), isNull);
    expect(await diary.load(), isEmpty);
  });

  test('зашифрованный бэкап: экспорт, импорт, неверный пароль', () async {
    final db = AppDatabase.instance;
    final profile = ProfileRepository(db);
    final selections = SelectionRepository(db);
    final diary = DiaryRepository(db);
    final settings = SettingsRepository(db);
    final hp = HpRepository(db, settings);
    final emergency = EmergencyRepository(settings);
    final ai = AiChatRepository(db);

    await profile.saveUser(
      const UserModel(name: 'Иван', age: 41, height: 180, weight: 82, gender: 'male'),
    );
    await profile.saveAvatar('avatar-bytes');
    await selections.saveDiseases(['G43']);
    await selections.saveDiseaseParam('G43', 2.0);
    await selections.saveTraumaTracking(
      52,
      param: 1.0,
      startedAt: DateTime(2026, 12, 1),
      durationDays: 5,
    );
    await diary.add(
      DiaryEntry(
        id: 'backup-diary',
        date: DateTime(2026, 12, 11, 8),
        mood: 4,
        energy: 5,
        sleepHours: 8.5,
        note: 'секретная заметка',
      ),
    );
    await hp.addRecord(77);
    await emergency.saveSettings(enabled: true, phone: '103', threshold: 22);
    await settings.setString('theme_mode', 'dark');

    final conversation = await ai.createConversation();
    final userMessage = AiMessage(
      id: 'msg-u',
      conversationId: conversation.id,
      role: AiMessageRole.user,
      text: 'Болит голова',
      status: AiMessageStatus.sent,
      createdAt: DateTime(2026, 12, 11, 9),
    );
    final assistantMessage = AiMessage(
      id: 'msg-a',
      conversationId: conversation.id,
      role: AiMessageRole.assistant,
      text: 'Добавить головную боль?',
      status: AiMessageStatus.sent,
      createdAt: DateTime(2026, 12, 11, 9, 1),
      metaJson: jsonEncode({
        'summary': 'test',
        'suggestions': [
          {
            'type': 'trauma',
            'id': '52',
            'name': 'Головная боль',
            'param': 1.0,
            'confidence': 0.8,
            'reason': 'совпадение',
            'hpEffect': -3,
          },
        ],
        'possibleDiseases': [],
        'unmatched': [],
        'isLocal': false,
      }),
    );
    await ai.addMessage(userMessage);
    await ai.addMessage(assistantMessage);

    final service = BackupService(db);
    await expectLater(
      service.exportBytes('123'),
      throwsA(isA<BackupException>()),
    );
    final bytes = await service.exportBytes('strong-pass');
    final rawText = utf8.decode(bytes);
    expect(rawText, isNot(contains('секретная заметка')));
    expect(rawText, isNot(contains('Иван')));
    expect(rawText, contains('my_hp_e2e_backup'));

    await expectLater(
      service.importBytes(bytes, 'wrong-pass'),
      throwsA(isA<BackupException>()),
    );

    await profile.saveUser(
      const UserModel(name: 'Другой', age: 20, height: 160, weight: 50, gender: 'female'),
    );
    await profile.saveAvatar(null);
    await selections.clearSelections();
    await diary.clear();
    await hp.clearHistory();
    await hp.clearReviveBonus();
    await emergency.saveSettings(enabled: false, phone: '', threshold: 30);
    await settings.setString('theme_mode', 'light');
    await ai.clearAll();

    await service.importBytes(bytes, 'strong-pass');

    final restored = await profile.getUser();
    expect(restored!.name, 'Иван');
    expect(restored.age, 41);
    expect(await profile.getAvatar(), 'avatar-bytes');
    expect(await selections.getDiseases(), ['G43']);
    expect(await selections.getDiseaseParams(), {'G43': 2.0});
    expect(await selections.getTraumas(), [52]);
    final restoredDetails = await selections.getTraumaDetails();
    expect(restoredDetails[52]!.startedAt, DateTime(2026, 12, 1));
    expect(restoredDetails[52]!.durationDays, 5);
    final entries = await diary.load();
    expect(entries, hasLength(1));
    expect(entries.first.note, 'секретная заметка');
    expect((await hp.getHistory()).map((e) => e.hp).toList(), [77]);
    final restoredEmergency = await emergency.getSettings();
    expect(restoredEmergency.enabled, isTrue);
    expect(restoredEmergency.phone, '103');
    expect(restoredEmergency.threshold, 22);
    expect(await settings.getString('theme_mode'), 'dark');
    expect(await settings.getString('legacy_migrated'), '1');

    final restoredConversation = await ai.latestConversation();
    expect(restoredConversation, isNotNull);
    final restoredMessages = await ai.messagesFor(restoredConversation!.id);
    expect(restoredMessages, hasLength(2));
    expect(restoredMessages.first.text, 'Болит голова');
    expect(restoredMessages.last.text, 'Добавить головную боль?');
    expect(restoredMessages.last.metaJson, contains('Головная боль'));
  });
}
