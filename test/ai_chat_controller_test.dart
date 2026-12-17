import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/features/ai/data/ai_chat_repository.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/ai/presentation/ai_chat_controller.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';

class _ControllableAiClient implements AiClient {
  final List<AiChatRequest> requests = [];
  Completer<String>? pending;
  Object? errorToThrow;
  bool waitForCompletion = false;
  bool cancelCalled = false;
  String response =
      '{"reply":"ok","summary":"","suggestions":[],"possible_diseases":[],"unmatched":[]}';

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
  }) {
    requests.add(request);
    final error = errorToThrow;
    if (error != null) {
      return Future<String>.error(error);
    }
    if (waitForCompletion) {
      pending = Completer<String>();
      return pending!.future;
    }
    onDelta?.call(response);
    return Future.value(response);
  }

  @override
  Future<void> cancel() async {
    cancelCalled = true;
    final current = pending;
    if (current != null && !current.isCompleted) {
      current.completeError(const AiException.cancelled());
    }
  }

  @override
  Future<void> dispose() async {}
}

const _testUser = UserModel(
  name: 'Тест',
  age: 30,
  height: 175,
  weight: 70,
  gender: 'male',
);

Future<void> _waitUntil(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Условие не выполнилось за 3 секунды');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    AppDatabase.overridePath = inMemoryDatabasePath;
    tempDir = await Directory.systemTemp.createTemp('my_hp_ai_ctrl_test_');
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

  Future<ProviderContainer> makeContainer(_ControllableAiClient client) async {
    final container = ProviderContainer(
      overrides: [
        aiClientProvider.overrideWithValue(client),
        healthStateProvider.overrideWith(
          (ref) async => const HealthState(
            user: _testUser,
            currentHp: 80,
            maxHp: 100,
          ),
        ),
      ],
    );
    await container.read(healthStateProvider.future);
    return container;
  }

  test('повторный send во время активного запроса игнорируется', () async {
    final client = _ControllableAiClient()..waitForCompletion = true;
    final container = await makeContainer(client);
    addTearDown(container.dispose);
    final sub = container.listen(aiChatControllerProvider, (_, __) {});
    addTearDown(sub.close);

    final notifier = container.read(aiChatControllerProvider.notifier);
    await container.read(aiChatControllerProvider.future);

    final first = notifier.send('one');
    await _waitUntil(() => client.pending != null);
    expect(client.requests, hasLength(1));

    await notifier.send('two').timeout(const Duration(seconds: 1));
    expect(client.requests, hasLength(1));
    expect(
      container.read(aiChatControllerProvider).valueOrNull!.loading,
      isTrue,
    );

    client.pending!.complete(client.response);
    await first;

    final state = container.read(aiChatControllerProvider).valueOrNull!;
    expect(state.loading, isFalse);
    expect(state.error, isNull);
    expect(state.messages, hasLength(2));
    expect(state.messages.first.role, AiMessageRole.user);
    expect(state.messages.first.text, 'one');
    expect(state.messages.last.role, AiMessageRole.assistant);
    expect(state.messages.last.text, 'ok');
  });

  test('отмена запроса сохраняет статус cancelled и не роняет контроллер',
      () async {
    final client = _ControllableAiClient()..waitForCompletion = true;
    final container = await makeContainer(client);
    addTearDown(container.dispose);
    final sub = container.listen(aiChatControllerProvider, (_, __) {});
    addTearDown(sub.close);

    final notifier = container.read(aiChatControllerProvider.notifier);
    await container.read(aiChatControllerProvider.future);

    final future = notifier.send('остановить');
    await _waitUntil(() => client.pending != null);
    await notifier.cancel();
    await future;

    expect(client.cancelCalled, isTrue);
    final state = container.read(aiChatControllerProvider).valueOrNull!;
    expect(state.loading, isFalse);
    expect(state.cancelled, isTrue);
    expect(state.error, isNull);
    expect(state.suggestions, isEmpty);
    expect(state.messages, hasLength(2));
    expect(state.messages.last.status, AiMessageStatus.cancelled);
    expect(state.messages.last.text, 'Генерация остановлена.');

    final repo = AiChatRepository(AppDatabase.instance);
    final conversation = await repo.latestConversation();
    expect(conversation, isNotNull);
    final messages = await repo.messagesFor(conversation!.id);
    expect(messages.last.status, AiMessageStatus.cancelled);
  });

  test('офлайн-фолбэк сохраняет советы в SQLite и восстанавливает историю',
      () async {
    final client = _ControllableAiClient()
      ..errorToThrow = const AiException(AiErrorType.network, 'нет сети');
    final container = await makeContainer(client);
    addTearDown(container.dispose);
    final sub = container.listen(aiChatControllerProvider, (_, __) {});
    addTearDown(sub.close);

    final notifier = container.read(aiChatControllerProvider.notifier);
    await container.read(aiChatControllerProvider.future);

    await notifier.send('Болит голова');
    final state = container.read(aiChatControllerProvider).valueOrNull!;
    expect(state.loading, isFalse);
    expect(state.usedLocalFallback, isTrue);
    expect(state.error, 'нет сети');
    expect(
      state.suggestions.any(
        (s) => s.name == 'Головная боль' && (s.hpEffect ?? 0) < 0,
      ),
      isTrue,
    );
    expect(state.messages, hasLength(2));

    final repo = AiChatRepository(AppDatabase.instance);
    final conversation = await repo.latestConversation();
    expect(conversation, isNotNull);
    final stored = await repo.messagesFor(conversation!.id);
    expect(stored, hasLength(2));
    expect(stored.last.metaJson, contains('Головная боль'));
    expect(stored.last.text, contains('справочнику'));

    // Новый контейнер (как после перезапуска приложения) читает историю.
    final container2 = await makeContainer(_ControllableAiClient());
    addTearDown(container2.dispose);
    final sub2 = container2.listen(aiChatControllerProvider, (_, __) {});
    addTearDown(sub2.close);
    final restored = await container2.read(aiChatControllerProvider.future);
    expect(restored.messages, hasLength(2));
    expect(restored.usedLocalFallback, isTrue);
    expect(
      restored.suggestions.any((s) => s.name == 'Головная боль'),
      isTrue,
    );
  });

  test('retryLast после ошибки повторяет запрос и убирает error', () async {
    final client = _ControllableAiClient()
      ..errorToThrow = const AiException(AiErrorType.network, 'нет сети');
    final container = await makeContainer(client);
    addTearDown(container.dispose);
    final sub = container.listen(aiChatControllerProvider, (_, __) {});
    addTearDown(sub.close);

    final notifier = container.read(aiChatControllerProvider.notifier);
    await container.read(aiChatControllerProvider.future);

    await notifier.send('Болит голова');
    expect(
      container.read(aiChatControllerProvider).valueOrNull!.usedLocalFallback,
      isTrue,
    );

    client.errorToThrow = null;
    client.response =
        '{"reply":"Добавь симптом","summary":"Боль","suggestions":[{"type":"trauma","id":"52","param":1,"confidence":0.7,"reason":"совпадение"}],"possible_diseases":[],"unmatched":[]}';
    await notifier.retryLast();

    final state = container.read(aiChatControllerProvider).valueOrNull!;
    expect(state.loading, isFalse);
    expect(state.error, isNull);
    expect(state.usedLocalFallback, isFalse);
    expect(state.suggestions.single.name, 'Головная боль');
    expect(state.messages, hasLength(4));

    notifier.markApplied('52');
    expect(
      container.read(aiChatControllerProvider).valueOrNull!.applied,
      contains('52'),
    );
  });
}
