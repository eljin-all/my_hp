import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/ai/data/ai_chat_repository.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/services/ai_clarifying_heuristics.dart';
import 'package:project_hp/features/ai/domain/services/ai_context_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_dialogue_history.dart';
import 'package:project_hp/features/ai/domain/services/ai_prompt_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_response_validator.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/ai/domain/use_cases/send_ai_message.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

class _FakeAiClient implements AiClient {
  final List<AiChatRequest> requests = [];
  String response =
      '{"reply":"ok","summary":"","suggestions":[],"possible_diseases":[],"unmatched":[]}';
  Object? error;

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
    requests.add(request);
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

AiMessage _message(AiMessageRole role, String text, {AiMessageStatus? status}) {
  return AiMessage(
    id: '${role.name}-${text.hashCode}',
    conversationId: 'conv',
    role: role,
    text: text,
    status: status ?? AiMessageStatus.sent,
    createdAt: DateTime(2026, 12, 18),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late CatalogRetriever retriever;
  late AiContextBuilder contextBuilder;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    AppDatabase.overridePath = inMemoryDatabasePath;
    tempDir = await Directory.systemTemp.createTemp('my_hp_dialogue_test_');
    CatalogDatabase.overridePath = p.join(tempDir.path, 'catalog.db');
    retriever = CatalogRetriever(CatalogRepository(CatalogDatabase.instance));
    contextBuilder = AiContextBuilder(retriever);
  });

  tearDownAll(() async {
    await CatalogDatabase.instance.close();
    CatalogDatabase.overridePath = null;
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await AppDatabase.instance.close();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  test('AiDialogueHistory: фильтры, порядок, обрезка и лимиты', () {
    final history = AiDialogueHistory.fromMessages([
      _message(AiMessageRole.user, 'первый вопрос'),
      _message(AiMessageRole.assistant, 'первый ответ'),
      _message(AiMessageRole.assistant, 'ошибка', status: AiMessageStatus.error),
      _message(AiMessageRole.assistant, 'отмена', status: AiMessageStatus.cancelled),
      _message(AiMessageRole.user, '   '),
      _message(AiMessageRole.user, 'второй вопрос'),
      _message(AiMessageRole.assistant, 'ответ 2'),
    ]);
    expect(history.map((m) => m.role).toList(), [
      'user',
      'assistant',
      'user',
      'assistant',
    ]);
    expect(history.first.content, 'первый вопрос');
    expect(history.last.content, 'ответ 2');

    final many = <AiMessage>[];
    for (var i = 0; i < 12; i++) {
      many.add(_message(
        i.isEven ? AiMessageRole.user : AiMessageRole.assistant,
        'm$i',
      ));
    }
    final limited = AiDialogueHistory.fromMessages(many);
    expect(limited, hasLength(AiDialogueHistory.maxMessages));
    expect(limited.first.role, 'user');
    expect(limited.first.content, 'm4');
    expect(limited.last.content, 'm11');

    final clipped = AiDialogueHistory.fromMessages([
      _message(AiMessageRole.user, 'а' * 2000),
    ]);
    expect(clipped.single.content.length, lessThanOrEqualTo(1202));
    expect(clipped.single.content.endsWith('…'), isTrue);

    final startsWithAssistant = AiDialogueHistory.fromMessages([
      _message(AiMessageRole.assistant, 'старый ответ'),
      _message(AiMessageRole.user, 'вопрос'),
    ]);
    expect(startsWithAssistant, hasLength(1));
    expect(startsWithAssistant.first.role, 'user');
  });

  test('режимы ответа и уточняющий вопрос в промпте и валидаторе', () async {
    const user = UserModel(name: 'Тест', age: 30, height: 175, weight: 70, gender: 'male');
    const health = HealthState(user: user, currentHp: 80, maxHp: 100);
    final context = await contextBuilder.build(
      text: 'Болит голова',
      health: health,
      diary: const [],
    );
    final prompts = AiPromptBuilder();
    final briefPrompt = prompts.buildSystemPrompt(context);
    final detailedPrompt =
        prompts.buildSystemPrompt(context, mode: AiResponseMode.detailed);
    final recordsPrompt =
        prompts.buildSystemPrompt(context, mode: AiResponseMode.recordsOnly);
    expect(briefPrompt, contains('Режим ответа: кратко'));
    expect(detailedPrompt, contains('Режим ответа: подробно'));
    expect(recordsPrompt, contains('Режим ответа: только записи'));
    expect(briefPrompt, contains('предыдущие сообщения'));
    expect(briefPrompt, contains('clarifying_question'));

    final validator = AiResponseValidator(retriever);
    final result = await validator.validate(
      content: jsonEncode({
        'reply': 'Понял.',
        'summary': '',
        'suggestions': [],
        'possible_diseases': [],
        'unmatched': [],
        'clarifying_question': '  Сколько длится боль?  ',
      }),
      context: context,
      promptVersion: AiPromptBuilder.version,
    );
    expect(result.clarifyingQuestion, 'Сколько длится боль?');
    expect(result.displayReply, 'Понял. Сколько длится боль?');
    final restored = AiResult.fromMetaJson(result.reply, result.metaToJson());
    expect(restored.clarifyingQuestion, 'Сколько длится боль?');
  });

  test('локальные уточняющие эвристики', () {
    expect(
      AiClarifyingHeuristics.questionFor(text: 'Температура 39'),
      isNull,
    );
    expect(
      AiClarifyingHeuristics.questionFor(text: 'Поднялась температура'),
      'Какая температура и как давно она держится?',
    );
    expect(
      AiClarifyingHeuristics.questionFor(text: 'Сильно болит голова'),
      'Сколько уже длится боль и где она локализуется?',
    );
    expect(
      AiClarifyingHeuristics.questionFor(text: 'Болит голова уже 3 дня'),
      isNull,
    );
    expect(
      AiClarifyingHeuristics.questionFor(text: 'Кашель и насморк'),
      'Как давно появились эти симптомы и есть ли температура?',
    );
    expect(
      AiClarifyingHeuristics.questionFor(
        text: 'Болит голова',
        previousAssistantTexts: const [
          'Сколько уже длится боль и где она локализуется?',
        ],
      ),
      isNull,
    );
    expect(
      AiClarifyingHeuristics.questionFor(text: 'Боль в груди, не могу дышать'),
      isNull,
    );
    expect(AiClarifyingHeuristics.questionFor(text: 'Пробежал 5 км'), isNull);
  });

  test('офлайн-фолбэк: режимы и уточняющий вопрос по справочнику', () async {
    const user = UserModel(name: 'Тест', age: 30, height: 175, weight: 70, gender: 'male');
    const health = HealthState(user: user, currentHp: 80, maxHp: 100);
    final useCase = SendAiMessage(
      contextBuilder: contextBuilder,
      validator: AiResponseValidator(retriever),
      prompts: AiPromptBuilder(),
    );
    final context = await contextBuilder.build(
      text: 'Болит голова',
      health: health,
      diary: const [],
    );
    final brief = useCase.localFallback(context: context);
    expect(brief.isLocal, isTrue);
    expect(brief.clarifyingQuestion, 'Сколько уже длится боль и где она локализуется?');
    expect(brief.displayReply, contains('Сколько уже длится боль'));
    expect(brief.suggestions, isNotEmpty);

    final detailed = useCase.localFallback(
      context: context,
      mode: AiResponseMode.detailed,
    );
    expect(detailed.reply.length, greaterThan(brief.reply.length));

    final recordsOnly = useCase.localFallback(
      context: context,
      mode: AiResponseMode.recordsOnly,
    );
    expect(recordsOnly.reply, isEmpty);
    expect(recordsOnly.suggestions, isNotEmpty);
    expect(recordsOnly.displayReply, contains('Сколько уже длится боль'));

    final repeated = useCase.localFallback(
      context: context,
      previousAssistantTexts: [brief.displayReply],
    );
    expect(repeated.clarifyingQuestion, isEmpty);
  });

  test('контроллер: история, режим, новый диалог и уточняющий вопрос',
      () async {
    final client = _FakeAiClient();
    final container = ProviderContainer(
      overrides: [
        aiClientProvider.overrideWithValue(client),
        healthStateProvider.overrideWith(
          (ref) async => const HealthState(
            user: UserModel(name: 'Тест', age: 30, height: 175, weight: 70, gender: 'male'),
            currentHp: 80,
            maxHp: 100,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(healthStateProvider.future);
    final sub = container.listen(aiChatControllerProvider, (_, __) {});
    addTearDown(sub.close);
    final notifier = container.read(aiChatControllerProvider.notifier);
    await container.read(aiChatControllerProvider.future);

    await notifier.send('Пробежал 5 км');
    notifier.setMode(AiResponseMode.detailed);
    client.response = jsonEncode({
      'reply': 'Понял.',
      'summary': '',
      'suggestions': [],
      'possible_diseases': [],
      'unmatched': [],
      'clarifying_question': 'Сколько длится боль?',
    });
    await notifier.send('Болит голова');

    expect(client.requests, hasLength(2));
    final second = client.requests[1];
    expect(second.messages, hasLength(4));
    expect(second.messages[0].role, 'system');
    expect(second.messages[0].content, contains('Режим ответа: подробно'));
    expect(second.messages[1].role, 'user');
    expect(second.messages[1].content, 'Пробежал 5 км');
    expect(second.messages[2].role, 'assistant');
    expect(second.messages[2].content, 'ok');
    expect(second.messages.last.content, 'Болит голова');

    final state = container.read(aiChatControllerProvider).valueOrNull!;
    expect(state.mode, AiResponseMode.detailed);
    expect(state.messages, hasLength(4));
    expect(state.messages.last.text, 'Понял. Сколько длится боль?');
    final repo = AiChatRepository(AppDatabase.instance);
    final conversation = await repo.latestConversation();
    final stored = await repo.messagesFor(conversation!.id);
    expect(stored.last.text, 'Понял. Сколько длится боль?');

    final oldConversationId = state.conversationId;
    await notifier.startNewConversation();
    final fresh = container.read(aiChatControllerProvider).valueOrNull!;
    expect(fresh.messages, isEmpty);
    expect(fresh.mode, AiResponseMode.detailed);
    expect(fresh.conversationId, isNot(oldConversationId));

    client.response =
        '{"reply":"ok","summary":"","suggestions":[],"possible_diseases":[],"unmatched":[]}';
    await notifier.send('Привет');
    final third = client.requests[2];
    expect(third.messages, hasLength(2));
    expect(third.messages.last.content, 'Привет');
  });
}
