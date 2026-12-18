import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/services/ai_context_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_prompt_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_response_validator.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/ai/domain/use_cases/send_ai_message.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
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
    cancellation?.throwIfCancelled();
    onDelta?.call('');
    onDelta?.call(response);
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
  late CatalogRepository catalogRepository;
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

  HealthState health() => const HealthState(
        user: user,
        currentHp: 80,
        maxHp: 100,
      );

  Future<AiContext> buildContext(String text) {
    return contextBuilder.build(
      text: text,
      health: health(),
      diary: [
        DiaryEntry(
          id: 'd1',
          date: DateTime(2026, 12, 17, 9),
          mood: 4,
          energy: 3,
          sleepHours: 7.5,
          note: 'Плохо спал, болит голова',
        ),
      ],
    );
  }

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('my_hp_ai_eval_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
    catalogRepository = CatalogRepository(CatalogDatabase.instance);
    retriever = CatalogRetriever(catalogRepository);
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
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('eval: промпт', () {
    test('версия и JSON-схема заданы явно', () {
      expect(AiPromptBuilder.version, isNotEmpty);
      final required = AiPromptBuilder.outputJsonSchema['required'] as List;
      expect(
        required,
        containsAll([
          'reply',
          'summary',
          'suggestions',
          'possible_diseases',
          'unmatched',
        ]),
      );
    });

    test('системный промпт содержит контекст и только релевантный каталог',
        () async {
      final context = await buildContext('Мигрень');
      final prompt = prompts.buildSystemPrompt(context);
      expect(prompt, contains('HP: 80/100'));
      expect(prompt, contains('мужчина, 30 лет'));
      expect(prompt, contains('Плохо спал, болит голова'));
      expect(prompt, contains('Каталог болезней'));
      expect(prompt, contains('"id":"G43"'));
      // Не выгружаем все 15 тысяч болезней в каждый запрос.
      expect(prompt.length, lessThan(60000));
      expect(context.candidates.diseases.length, lessThanOrEqualTo(28));
    });

    test('пустой профиль описывается в промпте отдельно', () async {
      final context = await contextBuilder.build(
        text: 'Болит голова',
        health: const HealthState(currentHp: 100, maxHp: 100),
        diary: const [],
      );
      final prompt = prompts.buildSystemPrompt(context);
      expect(prompt, contains('профиль не заполнен'));
    });
  });

  group('eval: валидатор JSON-ответа', () {
    test('оставляет только записи каталога, клампит параметры и чистит гипотезы',
        () async {
      final context = await buildContext('Болит голова, пробежал 3 раза');
      final content = jsonEncode({
        'reply': 'Добавь симптомы и активность.',
        'summary': 'Головная боль и бег',
        'suggestions': [
          {
            'type': 'trauma',
            'id': '52',
            'param': 3,
            'confidence': 0.8,
            'reason': 'Похоже на симптом',
          },
          {
            'type': 'activity',
            'id': '7',
            'param': 99,
            'confidence': 2,
            'reason': 'Пробежка',
          },
          {
            'type': 'activity',
            'id': '999999',
            'param': 3,
            'confidence': 0.5,
            'reason': 'Нет в каталоге',
          },
          {
            'type': 'disease',
            'id': 'J10',
            'param': 1,
            'confidence': 0.5,
            'reason': 'Не предлагалась в кандидатах',
          },
          {
            'type': 'trauma',
            'id': '52',
            'param': 1,
            'confidence': 0.4,
            'reason': 'Дубликат',
          },
        ],
        'possible_diseases': [
          {
            'code': 'R51',
            'name': 'Головная боль',
            'param': 1,
            'confidence': 0.7,
            'reason': 'Симптом, не болезнь',
          },
          {
            'code': 'S00',
            'name': 'Поверхностная травма головы',
            'param': 1,
            'confidence': 0.6,
            'reason': 'Травма',
          },
          {
            'code': 'G43',
            'name': 'Мигрень',
            'param': 1,
            'confidence': 0.6,
            'reason': 'Частая причина',
          },
          {
            'code': 'G43',
            'name': 'Мигрень',
            'param': 1,
            'confidence': 0.5,
            'reason': 'Дубликат',
          },
          {
            'code': 'I21',
            'name': 'Острый инфаркт миокарда',
            'param': 1,
            'confidence': 0.4,
            'reason': 'Тяжёлая болезнь при лёгком симптоме',
          },
          {
            'code': 'C50',
            'name': 'Злокачественное новообразование молочной железы',
            'param': 1,
            'confidence': 0.4,
            'reason': 'Слишком большой урон',
          },
        ],
        'unmatched': ['  что-то непонятное  ', '', 42],
      });

      final result = await validator.validate(
        content: content,
        context: context,
        model: 'fake-model',
        promptVersion: AiPromptBuilder.version,
        latencyMs: 12,
      );

      expect(result.reply, 'Добавь симптомы и активность.');
      expect(result.summary, 'Головная боль и бег');
      expect(result.promptVersion, AiPromptBuilder.version);
      expect(result.unmatched, ['что-то непонятное']);

      expect(result.suggestions, hasLength(2));
      final trauma = result.suggestions
          .firstWhere((s) => s.type == AiSuggestionType.trauma);
      expect(trauma.name, 'Головная боль');
      expect(trauma.param, 1.0); // фиксированная шкала
      expect(trauma.hpEffect, -3);

      final activity = result.suggestions
          .firstWhere((s) => s.type == AiSuggestionType.activity);
      expect(activity.name, 'Бег');
      expect(activity.param, 7.0);
      expect(activity.confidence, 1.0);
      expect(activity.hpEffect, 10);

      expect(result.possibleDiseases, hasLength(1));
      expect(result.possibleDiseases.single.id, 'G43');
      expect(result.possibleDiseases.single.isPossible, isTrue);
      expect(result.possibleDiseases.single.hpEffect, isNegative);
    });

    test('болезнь из suggestions принимается по кандидатам и шкале системы',
        () async {
      final context = await buildContext('Врач сказал диагноз: мигрень');
      final content = jsonEncode({
        'reply': 'Добавь диагноз.',
        'summary': 'Мигрень',
        'suggestions': [
          {
            'type': 'disease',
            'id': 'G43',
            'param': 5,
            'confidence': 0.9,
            'reason': 'Подтверждённый диагноз',
          },
        ],
        'possible_diseases': [
          {
            'code': 'G43',
            'name': 'Мигрень',
            'param': 1,
            'confidence': 0.5,
            'reason': 'Не дублировать',
          },
        ],
        'unmatched': [],
      });
      final result = await validator.validate(content: content, context: context);
      expect(result.suggestions, hasLength(1));
      final disease = result.suggestions.single;
      expect(disease.id, 'G43');
      expect(disease.param, 3.0); // нервная система: шкала 1–3
      expect(disease.hpEffect, -25);
      expect(result.possibleDiseases, isEmpty);
    });

    test('ограничение урона возможных болезней зависит от тяжести текста',
        () async {
      expect(AiResponseValidator.possibleHpLimit('Болит голова'), 10);
      expect(
        AiResponseValidator.possibleHpLimit('Болит голова уже несколько дней'),
        20,
      );
      expect(
        AiResponseValidator.possibleHpLimit(
          'Сильная боль в груди, не могу дышать',
        ),
        70,
      );

      final mild = await buildContext('Болит голова');
      final mildResult = await validator.validate(
        content: jsonEncode({
          'reply': 'Ок',
          'summary': '',
          'suggestions': [],
          'possible_diseases': [
            {
              'code': 'I21',
              'name': 'Острый инфаркт миокарда',
              'param': 1,
              'confidence': 0.5,
              'reason': 'Не должен пройти фильтр',
            },
          ],
          'unmatched': [],
        }),
        context: mild,
      );
      expect(mildResult.possibleDiseases, isEmpty);

      final redFlag = await buildContext('Сильная боль в груди, не могу дышать');
      final redResult = await validator.validate(
        content: jsonEncode({
          'reply': 'Ок',
          'summary': '',
          'suggestions': [],
          'possible_diseases': [
            {
              'code': 'I21',
              'name': 'Острый инфаркт миокарда',
              'param': 1,
              'confidence': 0.5,
              'reason': 'Красный флаг',
            },
          ],
          'unmatched': [],
        }),
        context: redFlag,
      );
      expect(redResult.possibleDiseases.map((d) => d.id), ['I21']);
    });

    test('странные типы в JSON не роняют валидатор', () async {
      final context = await buildContext('Болит голова, пробежал 3 раза');
      final content = jsonEncode({
        'reply': 123,
        'summary': null,
        'suggestions': [
          42,
          {
            'type': 7,
            'id': '52',
            'param': 1,
            'confidence': 0.5,
            'reason': 'неверный тип',
          },
          {
            'type': 'trauma',
            'id': 52,
            'param': '3',
            'confidence': '0.9',
            'reason': 99,
          },
          {
            'type': 'activity',
            'id': null,
            'param': 1,
            'confidence': 0.5,
            'reason': null,
          },
        ],
        'possible_diseases': [
          {
            'code': 123,
            'name': null,
            'param': 'abc',
            'confidence': 'abc',
            'reason': true,
          },
        ],
        'unmatched': [42, '  понятное  ', null],
      });
      final result = await validator.validate(content: content, context: context);
      expect(result.reply, '123');
      expect(result.summary, '');
      expect(result.suggestions, hasLength(1));
      expect(result.suggestions.single.name, 'Головная боль');
      expect(result.suggestions.single.param, 1.0);
      expect(result.suggestions.single.confidence, 0.9);
      expect(result.suggestions.single.reason, '99');
      expect(result.possibleDiseases, isEmpty);
      expect(result.unmatched, ['понятное']);
    });

    test('JSON в markdown-обёртке разбирается', () async {
      final context = await buildContext('Врач сказал диагноз: мигрень');
      final json = jsonEncode({
        'reply': 'Готово',
        'summary': 'Мигрень',
        'suggestions': [
          {
            'type': 'disease',
            'id': 'G43',
            'param': 1,
            'confidence': 0.8,
            'reason': 'Диагноз',
          },
        ],
        'possible_diseases': [],
        'unmatched': [],
      });
      final result = await validator.validate(
        content: '```json\n$json\n```',
        context: context,
      );
      expect(result.reply, 'Готово');
      expect(result.suggestions.single.id, 'G43');
    });

    test('битый JSON даёт понятную ошибку', () async {
      final context = await buildContext('Болит голова');
      await expectLater(
        validator.validate(content: 'не json', context: context),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('eval: use case и офлайн-фолбэк', () {
    test('execute проходит промпт через клиент и валидатор', () async {
      final context = await buildContext('Болит голова, пробежал 3 раза');
      final client = _FakeAiClient(
        jsonEncode({
          'reply': 'Добавь головную боль и бег.',
          'summary': 'Боль и пробежка',
          'suggestions': [
            {
              'type': 'trauma',
              'id': '52',
              'param': 1,
              'confidence': 0.8,
              'reason': 'Боль в голове',
            },
          ],
          'possible_diseases': [],
          'unmatched': [],
        }),
      );
      final deltas = <String>[];
      final result = useCase.execute(
        context: context,
        client: client,
        cancellation: AiCancellationToken(),
        onDelta: deltas.add,
      );
      final resolved = await result;
      expect(resolved.reply, 'Добавь головную боль и бег.');
      expect(resolved.model, 'fake-model');
      expect(resolved.promptVersion, AiPromptBuilder.version);
      expect(resolved.suggestions.single.name, 'Головная боль');
      expect(deltas, isNotEmpty);
      expect(client.lastRequest!.messages.first.role, 'system');
      expect(client.lastRequest!.messages.first.content,
          contains('Каталог болезней'));
      expect(client.lastRequest!.messages.last.content,
          'Болит голова, пробежал 3 раза');
    });

    test('локальные совпадения: симптомы, активности, диагноз', () async {
      final headache = useCase.localFallback(
        context: await buildContext('Сегодня болит голова'),
      );
      expect(headache.isLocal, isTrue);
      expect(
        headache.suggestions.any(
          (s) =>
              s.type == AiSuggestionType.trauma &&
              s.name == 'Головная боль',
        ),
        isTrue,
      );
      expect(
        headache.suggestions.any((s) => s.type == AiSuggestionType.disease),
        isFalse,
      );

      final running = useCase.localFallback(
        context: await buildContext('Пробежал 5 км 3 раза за неделю'),
      );
      final run = running.suggestions
          .where((s) => s.name == 'Бег')
          .toList();
      expect(run, isNotEmpty);
      expect(run.first.param, 3.0);

      final diagnosis = useCase.localFallback(
        context: await buildContext('Врач сказал диагноз: мигрень'),
      );
      expect(
        diagnosis.suggestions.any(
          (s) =>
              s.type == AiSuggestionType.disease &&
              s.name.toLowerCase().contains('мигрень'),
        ),
        isTrue,
      );

      final noDiagnosis = useCase.localFallback(
        context: await buildContext('Кажется, у меня грипп'),
      );
      expect(
        noDiagnosis.suggestions.any((s) => s.type == AiSuggestionType.disease),
        isFalse,
      );

      final empty = useCase.localFallback(
        context: await buildContext('zzzzqqqq'),
      );
      expect(empty.suggestions, isEmpty);
      expect(empty.reply, contains('Пока не нашёл'));
    });

    test('метаданные сообщения сериализуются для истории чата', () {
      const result = AiResult(
        reply: 'Ок',
        summary: 'Суть',
        suggestions: [
          AiSuggestion(
            type: AiSuggestionType.trauma,
            id: '52',
            name: 'Головная боль',
            param: 1,
            confidence: 0.8,
            reason: 'Совпадение',
            hpEffect: -3,
          ),
        ],
        possibleDiseases: [
          AiSuggestion(
            type: AiSuggestionType.disease,
            id: 'G43',
            name: 'Мигрень',
            param: 1,
            confidence: 0.5,
            reason: 'Гипотеза',
            isPossible: true,
            hpEffect: -8,
          ),
        ],
        unmatched: ['x'],
        isLocal: true,
        model: 'fake-model',
        promptVersion: 'v',
        latencyMs: 5,
      );
      final restored = AiResult.fromMetaJson(
        result.reply,
        jsonDecode(jsonEncode(result.metaToJson())) as Map<String, dynamic>,
      );
      expect(restored.reply, result.reply);
      expect(restored.suggestions.single.hpEffect, -3);
      expect(restored.possibleDiseases.single.isPossible, isTrue);
      expect(restored.isLocal, isTrue);
      expect(restored.promptVersion, 'v');
    });
  });
}
