import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/data/settings_repository.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/catalog/data/selection_repository.dart';
import 'package:project_hp/features/diary/data/diary_repository.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/data/hp_repository.dart';
import 'package:project_hp/features/profile/data/profile_repository.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/reports/data/report_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    AppDatabase.overridePath = inMemoryDatabasePath;
    tempDir = await Directory.systemTemp.createTemp('my_hp_report_test_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
  });

  tearDownAll(() async {
    await CatalogDatabase.instance.close();
    CatalogDatabase.overridePath = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  setUp(() async {
    await AppDatabase.instance.close();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  ReportService createService() {
    final db = AppDatabase.instance;
    return ReportService(
      profileRepository: ProfileRepository(db),
      selectionRepository: SelectionRepository(db),
      catalogRepository: CatalogRepository(CatalogDatabase.instance),
      diaryRepository: DiaryRepository(db),
      hpRepository: HpRepository(db, SettingsRepository(db)),
    );
  }

  test('CSV и PDF содержат данные за период и не включают чужие записи',
      () async {
    final db = AppDatabase.instance;
    await ProfileRepository(db).saveUser(
      const UserModel(
        name: 'Алексей',
        age: 34,
        height: 178,
        weight: 75,
        gender: 'male',
      ),
    );
    final selections = SelectionRepository(db);
    await selections.saveDiseaseParam('G43', 2);
    await selections.saveTraumaTracking(
      52,
      param: 1,
      startedAt: DateTime(2026, 1, 5),
      durationDays: 4,
    );
    await selections.saveActivityParam(1, 7);

    final diary = DiaryRepository(db);
    await diary.add(
      DiaryEntry(
        id: 'in',
        date: DateTime(2026, 1, 5, 9),
        mood: 4,
        energy: 3,
        sleepHours: 7.5,
        note: 'Заметка; с "кавычками"',
      ),
    );
    await diary.add(
      DiaryEntry(
        id: 'out',
        date: DateTime(2025, 12, 20, 9),
        mood: 2,
        energy: 2,
        sleepHours: 5,
        note: 'старая заметка',
      ),
    );
    await diary.add(
      DiaryEntry(
        id: 'late',
        date: DateTime(2026, 1, 31, 23, 59, 59, 999, 999),
        mood: 5,
        energy: 5,
        sleepHours: 9,
        note: 'поздняя запись в последний день',
      ),
    );
    final raw = await db.database;
    await raw.insert('hp_history', {
      'hp': 80,
      'time': DateTime(2026, 1, 5, 10).toIso8601String(),
    });
    await raw.insert('hp_history', {
      'hp': 70,
      'time': DateTime(2026, 1, 6, 10).toIso8601String(),
    });

    final service = createService();
    final from = DateTime(2026, 1, 1);
    final to = DateTime(2026, 1, 31);
    final data = await service.collect(from: from, to: to);
    expect(data.user?.name, 'Алексей');
    expect(data.diseases, hasLength(1));
    expect(data.diseases.single.disease.id, 'G43');
    expect(data.diseases.single.param, 2);
    expect(data.traumas, hasLength(1));
    expect(data.traumas.single.details.startedAt, DateTime(2026, 1, 5));
    expect(data.traumas.single.details.durationDays, 4);
    expect(data.activities, hasLength(1));
    expect(data.diary, hasLength(2));
    expect(
      data.diary.map((e) => e.id),
      containsAll(['in', 'late']),
    );
    expect(data.hpHistory, hasLength(2));
    expect(data.trends.days, 31);

    final csv = await service.buildCsv(from: from, to: to);
    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv, contains('Алексей'));
    expect(csv, contains('Мигрень'));
    expect(csv, contains('Головная боль'));
    expect(csv, contains('Головная боль;1;05.01.2026;4'));
    expect(csv, contains('"Заметка; с ""кавычками"""'));
    expect(csv, contains('поздняя запись в последний день'));
    expect(csv, isNot(contains('старая заметка')));
    expect(csv, contains('80'));
    expect(csv, contains(ReportService.disclaimer));
    expect(csv, contains('ИСТОРИЯ HP'));

    final pdf = await service.buildPdf(from: from, to: to);
    expect(pdf.length, greaterThan(2000));
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');

    final emptyCsv = await service.buildCsv(
      from: DateTime(2020, 1, 1),
      to: DateTime(2020, 1, 7),
    );
    expect(emptyCsv, contains('Нет записей за период'));
    expect(emptyCsv, contains('Нет замеров за период'));
    final emptyPdf = await service.buildPdf(
      from: DateTime(2020, 1, 1),
      to: DateTime(2020, 1, 7),
    );
    expect(String.fromCharCodes(emptyPdf.take(4)), '%PDF');
  });
}
