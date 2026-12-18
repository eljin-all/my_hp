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
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/weekly_summary/data/weekly_plan_repository.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_builder.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_composer.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_prompt_builder.dart';
import 'package:project_hp/features/weekly_summary/domain/use_cases/generate_weekly_summary.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_providers.dart';

class _FakeAiClient implements AiClient {
  _FakeAiClient({this.configured = true, this.response = '', this.error});

  bool configured;
  String response;
  Object? error;
  AiChatRequest? lastRequest;
  int calls = 0;

  @override
  String get backendId => 'fake';

  @override
  String get modelLabel => 'fake-model';

  @override
  Future<bool> isConfigured() async => configured;

  @override
  Future<String> complete(
    AiChatRequest request, {
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    calls++;
    lastRequest = request;
    cancellation?.throwIfCancelled();
    final failure = error;
    if (failure != null) throw failure;
    return response;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

DiaryEntry _diary(DateTime date, String note, {double sleep = 7.5}) =>
    DiaryEntry(
      id: 'd-${date.microsecondsSinceEpoch}',
      date: date,
      mood: 4,
      energy: 4,
      sleepHours: sleep,
      note: note,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 12, 18, 12);
  final diary = [
    _diary(DateTime(2026, 12, 15, 9), 'Бег утром, хорошее настроение'),
    _diary(DateTime(2026, 12, 17, 9), 'Прогулка'),
    _diary(DateTime(2026, 12, 18, 9), 'Спокойный день', sleep: 6),
    _diary(DateTime(2026, 12, 10, 9), 'Прошлая неделя'),
  ];
  final hp = [
    HpRecord(hp: 70, time: DateTime(2026, 12, 15, 10)),
    HpRecord(hp: 80, time: DateTime(2026, 12, 18, 10)),
    HpRecord(hp: 60, time: DateTime(2026, 12, 10, 10)),
  ];
  const activity = Activity(id: 1, name: 'Бег', hp: 12);

  WeeklySummaryInput buildInput({bool empty = false}) {
    return WeeklySummaryBuilder.build(
      diary: empty ? const [] : diary,
      hpHistory: empty ? const [] : hp,
      selectedActivities: empty ? const [] : const [activity],
      activityParams: const {1: 4.0},
      now: now,
    );
  }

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

  test('неделя и следующий понедельник считаются от понедельника', () {
    expect(weekStartOf(DateTime(2026, 12, 18)), DateTime(2026, 12, 14));
    expect(weekStartOf(DateTime(2026, 12, 14, 23)), DateTime(2026, 12, 14));
    expect(weekStartOf(DateTime(2026, 12, 13)), DateTime(2026, 12, 7));
    expect(nextWeekStartOf(DateTime(2026, 12, 18)), DateTime(2026, 12, 21));
    expect(nextWeekStartOf(DateTime(2026, 12, 31)), DateTime(2027, 1, 4));
  });

  test('WeeklySummaryBuilder: период, активности, вклад в HP и изменение HP',
      () {
    final input = buildInput();
    expect(input.hasAnyData, isTrue);
    // Календарная неделя пн–вс, а не скользящие 7 дней.
    expect(input.from, DateTime(2026, 12, 14));
    expect(input.to, DateTime(2026, 12, 20));
    expect(input.diaryCount, 3);
    expect(input.hpRecordsCount, 2);
    expect(input.hpChange, 10);
    expect(input.activities, hasLength(1));
    final impact = input.activities.single;
    expect(impact.activity.name, 'Бег');
    expect(impact.param, 4);
    expect(impact.weeklyGain, greaterThan(0));
    expect(impact.mentions, 1);

    final empty = buildInput(empty: true);
    expect(empty.hasAnyData, isFalse);
    expect(empty.activities, isEmpty);
    expect(empty.hpChange, isNull);
  });

  test('локальные итоги недели и шаблонный план', () {
    final result = WeeklySummaryComposer.local(buildInput());
    expect(result.usedAi, isFalse);
    expect(result.title, 'Итоги недели');
    expect(result.text, contains('записей дневника — 3'));
    expect(result.text, contains('Бег'));
    expect(result.text, contains('+'));
    expect(
      result.highlights.any((h) => h.contains('HP за неделю вырос на 10')),
      isTrue,
    );
    expect(result.plan, hasLength(4));
    expect(result.plan.any((p) => p.title == 'Спать 7–8 часов'), isTrue);
    expect(result.plan.any((p) => p.title == 'Активность: Бег'), isTrue);

    final empty = WeeklySummaryComposer.local(buildInput(empty: true));
    expect(empty.text, contains('мало данных'));
    expect(empty.plan, hasLength(3));
  });

  test('GenerateWeeklySummary: без AI и при ошибке — локальный фолбэк',
      () async {
    final useCase =
        GenerateWeeklySummary(prompts: WeeklySummaryPromptBuilder());
    final off = _FakeAiClient(configured: false);
    final local = await useCase.execute(input: buildInput(), client: off);
    expect(off.calls, 0);
    expect(local.aiStatus, WeeklySummaryAiStatus.notConfigured);
    expect(local.usedAi, isFalse);

    final failing = _FakeAiClient(
      configured: true,
      error: const AiException(AiErrorType.network, 'нет сети'),
    );
    final fallback = await useCase.execute(input: buildInput(), client: failing);
    expect(failing.calls, 1);
    expect(fallback.aiStatus, WeeklySummaryAiStatus.fallback);
    expect(fallback.plan, isNotEmpty);

    final bad = _FakeAiClient(configured: true, response: 'не JSON');
    final badResult = await useCase.execute(input: buildInput(), client: bad);
    expect(badResult.aiStatus, WeeklySummaryAiStatus.fallback);

    final emptyClient = _FakeAiClient(configured: true, response: '{}');
    final empty =
        await useCase.execute(input: buildInput(empty: true), client: emptyClient);
    expect(emptyClient.calls, 0);
    expect(empty.text, contains('мало данных'));
  });

  test('AI-ответ: промпт, валидация плана и ограничения', () async {
    final client = _FakeAiClient(
      configured: true,
      response: jsonEncode({
        'title': '  Неделя активности  ',
        'summary': 'Вы чаще гуляли и лучше спали.  Продолжайте в том же духе.',
        'highlights': [
          'Сон улучшился',
          'Сон улучшился',
          'HP вырос',
          '',
          'Ещё один пункт',
          'Лишний пункт',
        ],
        'plan': [
          {'title': 'Спать 7–8 часов', 'target_days': 7},
          {'title': 'спать 7–8 часов', 'target_days': 5},
          {'title': 'Гулять 20 минут', 'target_days': 99},
          {'title': '  ', 'target_days': 3},
          {'title': 'Пить воду', 'target_days': 0},
          {'title': 'Пункт 5', 'target_days': 3},
          {'title': 'Лишний', 'target_days': 3},
        ],
      }),
    );
    final useCase =
        GenerateWeeklySummary(prompts: WeeklySummaryPromptBuilder());
    final result = await useCase.execute(input: buildInput(), client: client);
    expect(result.usedAi, isTrue);
    expect(result.aiStatus, WeeklySummaryAiStatus.used);
    expect(result.title, 'Неделя активности');
    expect(result.text, startsWith('Вы чаще гуляли'));
    expect(result.highlights, hasLength(4));
    expect(result.highlights.where((h) => h == 'Сон улучшился').length, 1);
    expect(result.plan, hasLength(5));
    expect(result.plan.first.title, 'Спать 7–8 часов');
    expect(result.plan[1].title, 'Гулять 20 минут');
    expect(result.plan[1].targetDays, 7); // 99 заклампилось до 7
    expect(result.plan[2].title, 'Пить воду');
    expect(result.plan[2].targetDays, 1); // 0 заклампилось до 1
    expect(result.plan.last.title, 'Лишний');

    final request = client.lastRequest!;
    expect(request.jsonMode, isTrue);
    final system = request.messages[0].content;
    final user = request.messages[1].content;
    expect(system, contains(WeeklySummaryPromptBuilder.version));
    expect(system, contains('не назначай лечение'));
    expect(user, contains('Неделя: 14.12.2026 — 20.12.2026'));
    expect(user, contains('Бег: +'));
    expect(user, contains('изменение к прошлой неделе'));
  });

  test('eval: версия и JSON-схема промпта итогов недели', () {
    expect(WeeklySummaryPromptBuilder.version, isNotEmpty);
    final schema = WeeklySummaryPromptBuilder.outputJsonSchema;
    expect(
      schema['required'],
      containsAll(['title', 'summary', 'highlights', 'plan']),
    );
    final prompt = WeeklySummaryPromptBuilder().buildSystemPrompt();
    expect(prompt, contains('только валидный JSON'));
  });

  test('WeeklyPlanRepository и провайдер: план по умолчанию, отметки и замена',
      () async {
    final clock = FixedClock(DateTime(2026, 12, 18, 12));
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(clock)],
    );
    addTearDown(container.dispose);
    final week = nextWeekStartOf(clock.now());
    final provider = weeklyPlanProvider(week);
    final sub = container.listen(provider, (_, __) {});
    addTearDown(sub.close);
    var items = await container.read(provider.future);
    expect(items, hasLength(3));
    expect(items.every((item) => item.weekStart == week), isTrue);

    final notifier = container.read(provider.notifier);
    final first = items.first;
    await notifier.toggleDay(first.id!, 0);
    await notifier.toggleDay(first.id!, 6);
    items = container.read(provider).valueOrNull!;
    expect(items.first.doneOn(0), isTrue);
    expect(items.first.doneOn(6), isTrue);
    expect(items.first.doneCount, 2);

    // Даже если часы перешли на следующую неделю, уже открытый провайдер
    // продолжает писать в ту же неделю, для которой загружено состояние.
    clock.set(DateTime(2026, 12, 21, 0, 5));
    await notifier.toggleDay(first.id!, 2);
    items = container.read(provider).valueOrNull!;
    expect(items.first.doneOn(2), isTrue);
    expect(
      (await WeeklyPlanRepository(AppDatabase.instance).getItemsForWeek(week))
          .first
          .doneCount,
      3,
    );
    final nextProvider = weeklyPlanProvider(nextWeekStartOf(clock.now()));
    final nextSub = container.listen(nextProvider, (_, __) {});
    addTearDown(nextSub.close);
    final nextItems = await container.read(nextProvider.future);
    expect(nextItems.first.weekStart, DateTime(2026, 12, 28));

    await notifier.saveSuggestions(const [
      WeeklyPlanSuggestion(
        title: 'Спать 7–8 часов',
        iconKey: 'sleep',
        targetDays: 7,
      ),
      WeeklyPlanSuggestion(
        title: 'Гулять 20–30 минут',
        iconKey: 'walk',
        targetDays: 4,
      ),
      WeeklyPlanSuggestion(
        title: 'Новый пункт',
        iconKey: 'check',
        targetDays: 2,
      ),
    ]);
    items = container.read(provider).valueOrNull!;
    expect(items, hasLength(3));
    // Отметки сохранились для пункта с тем же названием.
    expect(items.first.title, 'Спать 7–8 часов');
    expect(items.first.doneCount, 3);
    expect(items.any((item) => item.title == 'Новый пункт'), isTrue);

    final repo = WeeklyPlanRepository(AppDatabase.instance);
    final otherWeek = DateTime(2027, 1, 4);
    await repo.replacePlan(otherWeek, [
      WeeklyPlanItem(
        weekStart: otherWeek,
        title: 'Отдельный план',
        targetDays: 5,
      ),
    ]);
    final other = await repo.getItemsForWeek(otherWeek);
    expect(other.single.title, 'Отдельный план');
    expect((await repo.getItemsForWeek(week)).length, 3);
  });

  test('бэкап включает план недели, старый бэкап открывается', () async {
    final db = AppDatabase.instance;
    final repo = WeeklyPlanRepository(db);
    final week = DateTime(2026, 12, 21);
    await repo.replacePlan(week, [
      WeeklyPlanItem(
        weekStart: week,
        title: 'Спать 7–8 часов',
        iconKey: 'sleep',
        targetDays: 7,
        doneMask: 0x15,
      ),
    ]);
    final service = BackupService(db);
    final bytes = await service.exportBytes('strong-pass');
    final snapshot = await BackupCipher().decryptJson(
      utf8.decode(bytes),
      'strong-pass',
    );
    expect(snapshot['version'], BackupService.snapshotVersion);
    expect(snapshot['schema_version'], BackupService.snapshotSchemaVersion);
    await repo.replacePlan(week, const []);
    expect(await repo.getItemsForWeek(week), isEmpty);

    await service.importBytes(bytes, 'strong-pass');
    final restored = await repo.getItemsForWeek(week);
    expect(restored.single.title, 'Спать 7–8 часов');
    expect(restored.single.doneMask, 0x15);

    final oldSnapshot = {
      'format': BackupService.snapshotFormat,
      'version': BackupService.snapshotVersion,
      'created_at': DateTime(2026, 12, 18).toIso8601String(),
      'data': {
        'settings': {'legacy_migrated': '1'},
      },
    };
    final envelope =
        await BackupCipher().encryptJson(oldSnapshot, 'secret1');
    await service.importBytes(
      Uint8List.fromList(utf8.encode(envelope)),
      'secret1',
    );
    expect(await repo.getItemsForWeek(week), isEmpty);
  });

  test('обновление схемы БД v3 -> v4 создаёт таблицу плана недели', () async {
    final tempDir = await Directory.systemTemp.createTemp('my_hp_week_db_');
    final path = p.join(tempDir.path, 'my_hp.db');
    final old = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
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
      final repo = WeeklyPlanRepository(AppDatabase.instance);
      final week = DateTime(2026, 12, 21);
      await repo.replacePlan(week, [
        WeeklyPlanItem(weekStart: week, title: 'Тест', targetDays: 3),
      ]);
      final items = await repo.getItemsForWeek(week);
      expect(items.single.title, 'Тест');
    } finally {
      await AppDatabase.instance.close();
      AppDatabase.overridePath = previousPath;
      await tempDir.delete(recursive: true);
    }
  });
}
