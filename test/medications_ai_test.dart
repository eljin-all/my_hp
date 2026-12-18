import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/services/ai_context_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_prompt_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_response_validator.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/ai/domain/use_cases/send_ai_message.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

class _FakeAiClient implements AiClient {
  _FakeAiClient(this.response);
  final String response;
  AiChatRequest? lastRequest;

  @override
  String get backendId => 'fake';

  @override
  String get modelLabel => 'fake-model';

  @override
  Future<bool> isConfigured() async => true;

  @override
  Future<String> complete(
    AiChatRequest request, {
    AiCancellationToken? cancellation,
    void Function(String cumulativeText)? onDelta,
  }) async {
    lastRequest = request;
    return response;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late CatalogRetriever retriever;
  late AiContextBuilder contextBuilder;
  late AiPromptBuilder prompts;
  late AiResponseValidator validator;
  late SendAiMessage useCase;

  const user = UserModel(
    name: 'Тест',
    age: 30,
    height: 175,
    weight: 70,
    gender: 'male',
  );
  const health = HealthState(user: user, currentHp: 80, maxHp: 100);

  final now = DateTime(2026, 12, 18, 12);
  final active = MedicationCourse(
    id: 1,
    name: 'Омепразол',
    dosage: '20 мг',
    startDate: DateTime(2026, 12, 15),
    endDate: DateTime(2026, 12, 25),
    times: const [8 * 60, 20 * 60],
  );
  final planned = MedicationCourse(
    id: 2,
    name: 'Витамин D',
    dosage: '1000 МЕ',
    startDate: DateTime(2026, 12, 25),
    times: const [9 * 60],
  );

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('my_hp_meds_ai_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
    retriever = CatalogRetriever(CatalogRepository(CatalogDatabase.instance));
    contextBuilder = AiContextBuilder(retriever);
    prompts = AiPromptBuilder();
    validator = AiResponseValidator(retriever);
    useCase = SendAiMessage(
      contextBuilder: contextBuilder,
      validator: validator,
      prompts: prompts,
    );
  });

  tearDownAll(() async {
    await CatalogDatabase.instance.close();
    CatalogDatabase.overridePath = null;
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('в контекст AI попадают только активные курсы лекарств', () async {
    final context = await contextBuilder.build(
      text: 'Принял Омепразол',
      health: health,
      diary: const [],
      medicationCourses: [active, planned],
      now: now,
    );
    expect(context.medicationCourses, hasLength(1));
    expect(context.medicationCourses.single.id, 1);
    expect(context.medicationCourses.single.timeLabels, ['08:00', '20:00']);

    final prompt = prompts.buildSystemPrompt(context);
    expect(prompt, contains('"course_id":1'));
    expect(prompt, contains('medication_marks'));
    expect(prompt, contains('не назначаешь и не меняешь лекарства'));
    expect(prompt, isNot(contains('Витамин D')));
  });

  test('валидатор принимает только существующие курсы и корректное время',
      () async {
    final context = await contextBuilder.build(
      text: 'Принял Омепразол утром',
      health: health,
      diary: const [],
      medicationCourses: [active, planned],
      now: now,
    );
    final content = jsonEncode({
      'reply': 'Отметил приём.',
      'summary': 'Приём лекарства',
      'suggestions': [],
      'possible_diseases': [],
      'unmatched': [],
      'medication_marks': [
        {'course_id': 1, 'time': '08:00', 'reason': 'Принял утром'},
        {'course_id': 1, 'time': '08:00', 'reason': 'Дубликат'},
        {'course_id': 1, 'time': '09:00', 'reason': 'Нет в расписании'},
        {'course_id': 2, 'time': '09:00', 'reason': 'Курс ещё не начат'},
        {'course_id': 999, 'time': '08:00', 'reason': 'Выдуманный курс'},
      ],
    });
    final result = await validator.validate(
      content: content,
      context: context,
      model: 'fake-model',
      promptVersion: AiPromptBuilder.version,
    );
    expect(result.medicationMarks, hasLength(1));
    final mark = result.medicationMarks.single;
    expect(mark.courseId, 1);
    expect(mark.courseName, 'Омепразол');
    expect(mark.dosage, '20 мг');
    expect(mark.minutes, 8 * 60);
    expect(mark.timeLabel, '08:00');
    expect(mark.reason, 'Принял утром');

    final restored = AiResult.fromMetaJson(
      result.reply,
      result.metaToJson(),
    );
    expect(restored.medicationMarks, hasLength(1));
    expect(restored.medicationMarks.single.courseId, 1);
    expect(restored.medicationMarks.single.minutes, 8 * 60);
  });

  test('офлайн-фолбэк предлагает отметить приём по названию курса', () async {
    final context = await contextBuilder.build(
      text: 'Выпил Омепразол',
      health: health,
      diary: const [],
      medicationCourses: [active],
      now: now,
    );
    final result = useCase.localFallback(context: context);
    expect(result.isLocal, isTrue);
    expect(result.medicationMarks, hasLength(1));
    expect(result.medicationMarks.single.courseId, 1);
    // Время не указано и приёмов два — пусть пользователь уточнит в экране.
    expect(result.medicationMarks.single.minutes, isNull);
    expect(result.reply, contains('лекарства'));
  });

  test('AI-ответ с medication_marks проходит через клиент и валидатор',
      () async {
    final client = _FakeAiClient(
      jsonEncode({
        'reply': 'Можно отметить приём Омепразола.',
        'summary': 'Приём лекарства',
        'suggestions': [],
        'possible_diseases': [],
        'unmatched': [],
        'medication_marks': [
          {'course_id': 1, 'time': '08:00', 'reason': 'Пользователь принял'},
        ],
      }),
    );
    final context = await contextBuilder.build(
      text: 'Принял Омепразол утром',
      health: health,
      diary: const [],
      medicationCourses: [active],
      now: now,
    );
    final result = await useCase.execute(
      context: context,
      client: client,
      cancellation: AiCancellationToken(),
    );
    expect(result.medicationMarks, hasLength(1));
    expect(result.medicationMarks.single.courseId, 1);
    expect(client.lastRequest!.messages.last.content, 'Принял Омепразол утром');
    expect(
      client.lastRequest!.messages.first.content,
      contains('"course_id":1'),
    );
  });
}
