import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/diagnosis_scan/domain/entities/diagnosis_analysis.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_prompt_builder.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/diagnosis_text_processor.dart';
import 'package:project_hp/features/diagnosis_scan/domain/services/icd_code_parser.dart';
import 'package:project_hp/features/diagnosis_scan/domain/use_cases/analyze_diagnosis_text.dart';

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
  late AnalyzeDiagnosisText analyzer;
  final prompts = DiagnosisPromptBuilder();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    tempDir = await Directory.systemTemp.createTemp('my_hp_diagnosis_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
    catalogRepository = CatalogRepository(CatalogDatabase.instance);
    retriever = CatalogRetriever(catalogRepository);
    analyzer = AnalyzeDiagnosisText(catalog: retriever, prompts: prompts);
  });

  tearDownAll(() async {
    await CatalogDatabase.instance.close();
    CatalogDatabase.overridePath = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('коды МКБ-10', () {
    test('нормализует OCR-ошибки, суффикс пола и не берёт мусор', () {
      expect(IcdCodeParser.normalizeCode('G43.0'), 'G43.0');
      expect(IcdCodeParser.normalizeCode('g43,0'), 'G43.0');
      expect(IcdCodeParser.normalizeCode('G43.O'), 'G43.0');
      expect(IcdCodeParser.normalizeCode('С43.О'), 'C43.0');
      expect(IcdCodeParser.normalizeCode('G4З.0'), 'G43.0');
      expect(IcdCodeParser.normalizeCode('N05_f'), 'N05_f');
      expect(IcdCodeParser.normalizeCode('МКБ-10'), isNull);
      expect(IcdCodeParser.normalizeCode('кабинет 12'), isNull);
      expect(IcdCodeParser.normalizeCode('2026'), isNull);
    });

    test('извлекает коды с контекстом строки и отрицаниями', () {
      final hits = IcdCodeParser.extract(
        'Клиника «Здоровье»\n'
        'Диагноз: G43.0\n'
        'Код по МКБ-10: G43.O\n'
        'Анализ крови от 12.03.2026\n'
        'Исключить:\n'
        'J06.9\n'
        'Диагноз под вопросом: R51',
      );
      expect(hits.map((h) => h.code).toList(), ['G43.0', 'G43.0', 'J06.9', 'R51']);
      expect(hits[0].questionable, isFalse);
      expect(hits[1].questionable, isFalse);
      expect(hits[2].questionable, isTrue);
      expect(hits[3].questionable, isTrue);
      expect(hits[0].line, contains('G43.0'));
    });

    test('отделяет болезни от симптомов, травм и факторов', () {
      expect(IcdCodeParser.isDiseaseClassCode('G43.0'), isTrue);
      expect(IcdCodeParser.isDiseaseClassCode('U07.1'), isTrue);
      expect(IcdCodeParser.isDiseaseClassCode('R51'), isFalse);
      expect(IcdCodeParser.isDiseaseClassCode('S02.0'), isFalse);
      expect(IcdCodeParser.isDiseaseClassCode('V20'), isFalse);
      expect(IcdCodeParser.isDiseaseClassCode('Z00'), isFalse);
    });
  });

  group('обработка текста документа', () {
    test('вырезает персональные данные и оставляет только диагнозы', () {
      const text = 'Пациент: Иванов Иван Иванович\n'
          'Дата рождения: 01.01.1990\n'
          'Адрес: г. Тест, ул. Тайная, 1\n'
          'Телефон: +7 (999) 123-45-67\n'
          'Иванов И.И. 89991234567\n'
          'Диагноз: Мигрень без ауры (G43.0)\n'
          'Рекомендации: сон и вода\n'
          'МКБ-10: G43.0';
      final excerpt = DiagnosisTextProcessor.buildExcerpt(text);
      expect(excerpt, contains('Диагноз: Мигрень без ауры (G43.0)'));
      expect(excerpt, contains('МКБ-10: G43.0'));
      expect(excerpt, isNot(contains('Иванов')));
      expect(excerpt, isNot(contains('01.01.1990')));
      expect(excerpt, isNot(contains('Тайная')));
      expect(excerpt, isNot(contains('999')));
      expect(excerpt, isNot(contains('Рекомендации')));
    });

    test('маскирует телефоны, e-mail и длинные номера', () {
      expect(DiagnosisTextProcessor.redactLine('Телефон: +7 999 123-45-67'), '');
      expect(
        DiagnosisTextProcessor.redactLine('Звонить 89991234567'),
        'Звонить [телефон]',
      );
      expect(
        DiagnosisTextProcessor.redactLine('Тел. +7 (999) 123-45-67'),
        'Тел. [телефон]',
      );
      expect(
        DiagnosisTextProcessor.redactLine('Почта doctor@example.com'),
        'Почта [email]',
      );
      expect(
        DiagnosisTextProcessor.redactLine('Заказ 1234567'),
        'Заказ [номер]',
      );
    });

    test('ограничивает длину фрагмента для AI', () {
      final long = List.filled(200, 'Диагноз: Мигрень без ауры (G43.0)').join('\n');
      final excerpt = DiagnosisTextProcessor.buildExcerpt(long, maxChars: 120);
      expect(excerpt.length, lessThanOrEqualTo(120));
      expect(excerpt, contains('Диагноз'));
    });

    test('выделяет названия после меток и останавливается на рекомендациях', () {
      const text = 'Жалобы: головная боль\n'
          'Диагноз: Мигрень без ауры (G43.0)\n'
          'Сопутствующий: Острая инфекция верхних дыхательных путей неуточненная\n'
          'Рекомендации: отдых\n'
          '\n'
          'Мигрень';
      final segments = DiagnosisTextProcessor.extractSegments(text);
      final texts = segments.map((s) => s.text).toList();
      expect(texts, contains('Мигрень без ауры'));
      expect(
        texts,
        contains('Острая инфекция верхних дыхательных путей неуточненная'),
      );
      expect(texts.any((t) => t.contains('отдых')), isFalse);
      expect(texts.any((t) => t.contains('головная боль')), isFalse);
    });

    test('короткая заметка без заголовка разбирается целиком', () {
      final segments = DiagnosisTextProcessor.extractSegments('Мигрень');
      expect(segments, hasLength(1));
      expect(segments.single.text, 'Мигрень');
      expect(segments.single.questionable, isFalse);
    });

    test('название под вопросом помечается questionable', () {
      final segments = DiagnosisTextProcessor.extractSegments(
        'Диагноз под вопросом: Мигрень без ауры (G43.0)',
      );
      expect(segments, hasLength(1));
      expect(segments.single.questionable, isTrue);
    });

    test('пустая строка после заголовка не теряет диагноз', () async {
      final segments = DiagnosisTextProcessor.extractSegments(
        'Диагноз:\n\nМигрень без ауры',
      );
      expect(segments, hasLength(1));
      expect(segments.single.text, 'Мигрень без ауры');
    });
  });

  group('разбор диагноза и AI', () {
    test('локальный код и название не дублируются', () async {
      final client = _FakeAiClient(configured: false);
      final result = await analyzer.execute(
        text: 'Диагноз: Мигрень без ауры (G43.0)',
        gender: 'male',
        client: client,
      );
      expect(client.calls, 0);
      expect(result.usedAi, isFalse);
      expect(result.aiStatus, DiagnosisAiStatus.notConfigured);
      expect(result.matches, hasLength(1));
      expect(result.matches.single.id, 'G43.0');
      expect(result.matches.single.code, 'G43.0');
      expect(result.matches.single.questionable, isFalse);
      expect(result.matches.single.evidence, contains('G43.0'));
      expect(result.matches.single.fromLocal, isTrue);
      expect(result.isEmpty, isFalse);
    });

    test('локальный поиск по названию без кода', () async {
      final client = _FakeAiClient(configured: false);
      final result = await analyzer.execute(
        text: 'Диагноз: Острая инфекция верхних дыхательных путей неуточненная',
        gender: 'male',
        client: client,
      );
      expect(result.matches, hasLength(1));
      expect(result.matches.single.id, 'J06.9');
      expect(result.matches.single.reason, contains('Название'));

      final migraine = await analyzer.execute(
        text: 'Диагноз: Мигрень без ауры',
        gender: 'male',
        client: client,
      );
      expect(migraine.matches, hasLength(1));
      expect(migraine.matches.single.id, 'G43.0');

      final invented = await analyzer.execute(
        text: 'Диагноз: Выдуманная болезнь',
        gender: 'male',
        client: client,
      );
      expect(invented.matches, isEmpty);
    });

    test('«исключить» и «под вопросом» не дают подтверждённый диагноз', () async {
      final client = _FakeAiClient(configured: false);
      final excluded = await analyzer.execute(
        text: 'Исключить:\nG43.0',
        gender: 'male',
        client: client,
      );
      expect(excluded.matches, hasLength(1));
      expect(excluded.matches.single.questionable, isTrue);
      expect(excluded.matches.single.reason, contains('под вопросом'));
      expect(excluded.confirmed, isEmpty);
      expect(excluded.questionable, hasLength(1));

      final questionable = await analyzer.execute(
        text: 'Диагноз под вопросом: J06.9',
        gender: 'male',
        client: client,
      );
      expect(questionable.matches.single.id, 'J06.9');
      expect(questionable.matches.single.questionable, isTrue);
    });

    test('OCR-ошибка в коде не подменяет диагноз из названия', () async {
      final client = _FakeAiClient(configured: false);
      // Tesseract может прочитать G как кириллическую С: получается C43.0 —
      // меланома губы вместо мигрени. Название в строке важнее.
      final result = await analyzer.execute(
        text: 'Диагноз: Мигрень без ауры (С43.0)',
        gender: 'male',
        client: client,
      );
      expect(result.matches, hasLength(1));
      expect(result.matches.single.id, 'G43.0');
      expect(result.matches.single.name, contains('Мигрень'));

      // Уточняющий код важнее общего названия: «Холера» → A00, но A00.0
      // остаётся A00.0.
      final cholera = await analyzer.execute(
        text: 'Диагноз: Холера (A00.0)',
        gender: 'male',
        client: client,
      );
      expect(cholera.matches, hasLength(1));
      expect(cholera.matches.single.id, 'A00.0');
    });

    test('перенос названия на следующую строку не создаёт ложный диагноз',
        () async {
      final client = _FakeAiClient(configured: false);
      final result = await analyzer.execute(
        text: 'Сопутствующий: Острая инфекция верхних\n'
            'дыхательных путей неуточненная (4.06.9)',
        gender: 'male',
        client: client,
      );
      expect(result.matches, hasLength(1));
      expect(result.matches.single.id, 'J06.9');
      expect(result.matches.single.evidence, contains('дыхательных путей'));
    });

    test('класс симптомов R не попадает в болезни', () async {
      final client = _FakeAiClient(configured: false);
      final result = await analyzer.execute(
        text: 'Диагноз: R51 Головная боль',
        gender: 'male',
        client: client,
      );
      expect(result.matches, isEmpty);
      expect(result.unmatched, isEmpty);

      final symptomName = await analyzer.execute(
        text: 'Диагноз: Головная боль',
        gender: 'male',
        client: client,
      );
      expect(symptomName.matches, isEmpty);
    });

    test('AI не превращает симптом в болезнь по похожему названию', () async {
      final client = _FakeAiClient(
        configured: true,
        response: jsonEncode({
          'diagnoses': [
            {
              'code': '',
              'name': 'Головная боль',
              'confidence': 0.8,
              'evidence': 'Головная боль',
              'questionable': false,
              'reason': 'Жалоба',
            },
          ],
          'unmatched': [],
        }),
      );
      final result = await analyzer.execute(
        text: 'Жалобы: головная боль',
        gender: 'male',
        client: client,
      );
      expect(result.matches, isEmpty);
      expect(result.unmatched, contains('Головная боль'));
    });

    test('учитывает пол при поиске в каталоге', () async {
      final client = _FakeAiClient(configured: false);
      final female = await analyzer.execute(
        text: 'Диагноз: O00.9',
        gender: 'female',
        client: client,
      );
      expect(female.matches, hasLength(1));
      expect(female.matches.single.id, 'O00.9_f');

      final male = await analyzer.execute(
        text: 'Диагноз: O00.9',
        gender: 'male',
        client: client,
      );
      expect(male.matches, isEmpty);
      expect(male.unmatched, contains('O00.9'));
    });

    test('AI-ответ проверяется по каталогу, личные данные не отправляются',
        () async {
      final client = _FakeAiClient(
        configured: true,
        response: jsonEncode({
          'diagnoses': [
            {
              'code': 'G43.0',
              'name': 'Мигрень без ауры',
              'confidence': 0.92,
              'evidence': 'Диагноз: Мигрень без ауры (G43.0)',
              'questionable': false,
              'reason': 'Основной диагноз',
            },
            {
              'code': 'G43',
              'name': 'Мигрень',
              'confidence': 0.8,
              'evidence': 'Мигрень',
              'questionable': false,
              'reason': 'Общий код',
            },
            {
              'code': 'J06.9',
              'name': 'ОРИ',
              'confidence': 0.7,
              'evidence': 'ОРИ',
              'questionable': false,
              'reason': 'Сопутствующий диагноз',
            },
            {
              'code': 'R51',
              'name': 'Головная боль',
              'confidence': 0.9,
              'evidence': 'Головная боль',
              'questionable': false,
              'reason': 'Симптом',
            },
            {
              'code': 'A99.9',
              'name': 'Выдуманная болезнь',
              'confidence': 0.5,
              'evidence': 'нет',
              'questionable': false,
              'reason': 'Нет в каталоге',
            },
          ],
          'unmatched': ['что-то непонятное'],
        }),
      );
      final result = await analyzer.execute(
        text: 'Пациент: Петров Пётр Петрович\n'
            'Дата рождения: 02.02.1980\n'
            'Диагноз: Мигрень без ауры (G43.0)\n'
            'Рекомендации: отдых',
        gender: 'male',
        client: client,
      );
      expect(client.calls, 1);
      expect(result.usedAi, isTrue);
      expect(result.aiStatus, DiagnosisAiStatus.used);
      expect(result.matches.map((m) => m.id).toList(), ['G43.0', 'J06.9']);
      final migraine = result.matches.first;
      expect(migraine.fromLocal, isTrue);
      expect(migraine.fromAi, isTrue);
      expect(migraine.confidence, closeTo(0.95, 0.0001));
      expect(migraine.reason, 'Основной диагноз');
      expect(result.unmatched, contains('что-то непонятное'));
      expect(result.unmatched.any((u) => u.contains('R51')), isFalse);
      expect(
        result.unmatched.any((u) => u.contains('Выдуманная болезнь')),
        isTrue,
      );

      final request = client.lastRequest!;
      expect(request.jsonMode, isTrue);
      expect(request.messages, hasLength(2));
      final system = request.messages[0].content;
      final user = request.messages[1].content;
      expect(system, contains(DiagnosisPromptBuilder.version));
      expect(system, contains('не ставишь диагноз'));
      expect(user, contains('Диагноз: Мигрень без ауры (G43.0)'));
      expect(user, contains('Пол пользователя: мужской'));
      expect(user, isNot(contains('Петров')));
      expect(user, isNot(contains('02.02.1980')));
      expect(user, isNot(contains('Рекомендации')));
    });

    test('AI недоступен или вернул мусор — остаётся локальный результат',
        () async {
      final failing = _FakeAiClient(
        configured: true,
        error: const AiException(AiErrorType.network, 'нет сети'),
      );
      final fallback = await analyzer.execute(
        text: 'Диагноз: G43.0',
        gender: 'male',
        client: failing,
      );
      expect(failing.calls, 1);
      expect(fallback.usedAi, isFalse);
      expect(fallback.aiStatus, DiagnosisAiStatus.fallback);
      expect(fallback.matches.single.id, 'G43.0');

      final badJson = _FakeAiClient(configured: true, response: 'не JSON');
      final parsedFallback = await analyzer.execute(
        text: 'Диагноз: J06.9',
        gender: 'male',
        client: badJson,
      );
      expect(parsedFallback.aiStatus, DiagnosisAiStatus.fallback);
      expect(parsedFallback.matches.single.id, 'J06.9');
    });

    test('AI не может подтвердить болезнь, которой нет в каталоге для пола',
        () async {
      final client = _FakeAiClient(
        configured: true,
        response: jsonEncode({
          'diagnoses': [
            {
              'code': 'O00.9',
              'name': 'Внематочная беременность',
              'confidence': 0.9,
              'evidence': 'O00.9',
              'questionable': false,
              'reason': 'Указан в тексте',
            },
          ],
          'unmatched': [],
        }),
      );
      final result = await analyzer.execute(
        text: 'Диагноз: O00.9',
        gender: 'male',
        client: client,
      );
      expect(result.matches, isEmpty);
      expect(result.unmatched.any((u) => u.contains('O00.9')), isTrue);
    });

    test('пустой текст не отправляется в AI', () async {
      final client = _FakeAiClient(configured: true, response: '{}');
      final result = await analyzer.execute(
        text: '   ',
        gender: 'male',
        client: client,
      );
      expect(client.calls, 0);
      expect(result.isEmpty, isTrue);
      expect(result.matches, isEmpty);
    });

    test('AI-гипотеза «под вопросом» сохраняет пометку при слиянии', () async {
      final client = _FakeAiClient(
        configured: true,
        response: jsonEncode({
          'diagnoses': [
            {
              'code': 'G43.0',
              'name': 'Мигрень без ауры',
              'confidence': 0.8,
              'evidence': 'Мигрень?',
              'questionable': true,
              'reason': 'Под вопросом',
            },
          ],
          'unmatched': [],
        }),
      );
      final result = await analyzer.execute(
        text: 'Диагноз: G43.0',
        gender: 'male',
        client: client,
      );
      expect(result.matches.single.id, 'G43.0');
      expect(result.matches.single.questionable, isTrue);
    });
  });

  group('eval: промпт', () {
    test('версия и JSON-схема заданы явно', () {
      expect(DiagnosisPromptBuilder.version, isNotEmpty);
      final schema = DiagnosisPromptBuilder.outputJsonSchema;
      expect(schema['required'], containsAll(['diagnoses', 'unmatched']));
      final prompt = prompts.buildSystemPrompt();
      expect(prompt, contains('только валидный JSON'));
      expect(prompt, contains('questionable'));
      expect(prompt, contains('Не придумывай'));
    });
  });
}
