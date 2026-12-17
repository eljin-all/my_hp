import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/ai/data/ai_chat_repository.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/ai/domain/entities/ai_message.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/presentation/ai_providers.dart';
import 'package:project_hp/features/diary/presentation/diary_provider.dart';
import 'package:project_hp/features/hp/presentation/health_state_provider.dart';
import 'package:project_hp/features/medications/presentation/medications_provider.dart';

const Object _unset = Object();

class AiChatState {
  final String? conversationId;
  final List<AiMessage> messages;
  final String? streamingText;
  final bool loading;
  final String? error;
  final bool usedLocalFallback;
  final List<AiSuggestion> suggestions;
  final List<AiSuggestion> possibleDiseases;
  final List<AiMedicationMark> medicationMarks;
  final Set<String> applied;
  final String? lastUserText;
  final bool cancelled;

  const AiChatState({
    this.conversationId,
    this.messages = const [],
    this.streamingText,
    this.loading = false,
    this.error,
    this.usedLocalFallback = false,
    this.suggestions = const [],
    this.possibleDiseases = const [],
    this.medicationMarks = const [],
    this.applied = const {},
    this.lastUserText,
    this.cancelled = false,
  });

  AiChatState copyWith({
    String? conversationId,
    List<AiMessage>? messages,
    Object? streamingText = _unset,
    bool? loading,
    Object? error = _unset,
    bool? usedLocalFallback,
    List<AiSuggestion>? suggestions,
    List<AiSuggestion>? possibleDiseases,
    List<AiMedicationMark>? medicationMarks,
    Set<String>? applied,
    Object? lastUserText = _unset,
    bool? cancelled,
  }) {
    return AiChatState(
      conversationId: conversationId ?? this.conversationId,
      messages: messages ?? this.messages,
      streamingText: identical(streamingText, _unset)
          ? this.streamingText
          : streamingText as String?,
      loading: loading ?? this.loading,
      error: identical(error, _unset) ? this.error : error as String?,
      usedLocalFallback: usedLocalFallback ?? this.usedLocalFallback,
      suggestions: suggestions ?? this.suggestions,
      possibleDiseases: possibleDiseases ?? this.possibleDiseases,
      medicationMarks: medicationMarks ?? this.medicationMarks,
      applied: applied ?? this.applied,
      lastUserText: identical(lastUserText, _unset)
          ? this.lastUserText
          : lastUserText as String?,
      cancelled: cancelled ?? this.cancelled,
    );
  }
}

final aiChatControllerProvider =
    AsyncNotifierProvider<AiChatController, AiChatState>(AiChatController.new);

class AiChatController extends AsyncNotifier<AiChatState> {
  AiCancellationToken? _activeToken;
  bool _sending = false;

  @override
  Future<AiChatState> build() async {
    final repo = ref.read(aiChatRepositoryProvider);
    final conversation = await repo.latestConversation();
    if (conversation == null) return const AiChatState();
    final messages = await repo.messagesFor(conversation.id);

    AiResult? lastResult;
    for (final message in messages.reversed) {
      if (message.role == AiMessageRole.user) break;
      if (message.role != AiMessageRole.assistant) continue;
      if (message.metaJson == null) break;
      try {
        final decoded = jsonDecode(message.metaJson!);
        if (decoded is Map) {
          lastResult = AiResult.fromMetaJson(
            message.text,
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {}
      break;
    }

    return AiChatState(
      conversationId: conversation.id,
      messages: messages,
      suggestions: lastResult?.suggestions ?? const [],
      possibleDiseases: lastResult?.possibleDiseases ?? const [],
      medicationMarks: lastResult?.medicationMarks ?? const [],
      usedLocalFallback: lastResult?.isLocal ?? false,
    );
  }

  Future<void> send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _sending) return;
    _sending = true;
    AiCancellationToken? token;
    String? conversationId;
    try {
      var current = state.valueOrNull;
      if (current == null) {
        try {
          current = await future;
        } catch (_) {
          return;
        }
      }
      if (current.loading) return;

      final health = ref.read(healthStateProvider).valueOrNull;
      if (health == null) {
        state = AsyncValue.data(
          current.copyWith(error: 'Сначала загрузи профиль здоровья'),
        );
        return;
      }
      final diary = ref.read(diaryProvider).valueOrNull ?? [];
      var medications = ref.read(medicationsProvider).valueOrNull;
      if (medications == null) {
        try {
          medications = await ref.read(medicationsProvider.future);
        } catch (_) {
          medications = const MedicationsState();
        }
      }
      final repo = ref.read(aiChatRepositoryProvider);
      final useCase = ref.read(sendAiMessageProvider);
      final client = ref.read(aiClientProvider);
      final activeToken = AiCancellationToken();
      token = activeToken;
      _activeToken = activeToken;

      final convId =
          current.conversationId ?? (await repo.createConversation()).id;
      conversationId = convId;
      await repo.touchConversation(convId, firstMessage: text);
      final userMessage = AiMessage(
        id: AiChatRepository.newId('u'),
        conversationId: convId,
        role: AiMessageRole.user,
        text: text,
        status: AiMessageStatus.sent,
        createdAt: DateTime.now(),
      );
      await repo.addMessage(userMessage);

      state = AsyncValue.data(
        current.copyWith(
          conversationId: convId,
          messages: [...current.messages, userMessage],
          loading: true,
          streamingText: null,
          error: null,
          usedLocalFallback: false,
          suggestions: const [],
          possibleDiseases: const [],
          medicationMarks: const [],
          applied: <String>{},
          lastUserText: text,
          cancelled: false,
        ),
      );

      AiContext? context;
      try {
        context = await useCase.buildContext(
          text: text,
          health: health,
          diary: diary,
          medicationCourses: medications?.courses ?? const [],
        );
        activeToken.throwIfCancelled();
        final result = await useCase.execute(
          context: context,
          client: client,
          cancellation: activeToken,
          onDelta: (cumulative) {
            if (activeToken.isCancelled) return;
            final latest = state.valueOrNull;
            if (latest == null || !latest.loading) return;
            state = AsyncValue.data(
              latest.copyWith(streamingText: cumulative),
            );
          },
        );
        activeToken.throwIfCancelled();
        await _finishWithResult(
          result,
          conversationId: convId,
          fallbackError: false,
          errorMessage: null,
        );
      } on AiException catch (error) {
        if (error.type == AiErrorType.cancelled || activeToken.isCancelled) {
          await _finishCancelled(convId);
          return;
        }
        if (context != null) {
          final fallback = useCase.localFallback(context: context);
          await _finishWithResult(
            fallback,
            conversationId: convId,
            fallbackError: true,
            errorMessage: error.message,
          );
        } else {
          await _finishError(
            conversationId: convId,
            message: error.message,
          );
        }
      } catch (error) {
        if (activeToken.isCancelled) {
          await _finishCancelled(convId);
          return;
        }
        final message = error.toString();
        if (context != null) {
          final fallback = useCase.localFallback(context: context);
          await _finishWithResult(
            fallback,
            conversationId: convId,
            fallbackError: true,
            errorMessage: message,
          );
        } else {
          await _finishError(conversationId: convId, message: message);
        }
      }
    } catch (error) {
      final latest = state.valueOrNull;
      final message = error.toString();
      if (conversationId != null && latest != null && latest.loading) {
        try {
          await _finishError(conversationId: conversationId, message: message);
        } catch (_) {
          state = AsyncValue.data(
            latest.copyWith(loading: false, streamingText: null, error: message),
          );
        }
      } else if (latest != null) {
        state = AsyncValue.data(
          latest.copyWith(loading: false, streamingText: null, error: message),
        );
      } else {
        state = AsyncValue.data(AiChatState(error: message));
      }
    } finally {
      _sending = false;
      if (token != null && identical(_activeToken, token)) {
        _activeToken = null;
      }
    }
  }

  Future<void> cancel() async {
    final token = _activeToken;
    if (token == null) return;
    token.cancel();
    try {
      await ref.read(aiClientProvider).cancel();
    } catch (_) {}
  }

  Future<void> retryLast() async {
    final text = state.valueOrNull?.lastUserText;
    if (text != null && text.trim().isNotEmpty) {
      await send(text);
    }
  }

  void markApplied(String id) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(
      current.copyWith(applied: {...current.applied, id}),
    );
  }

  Future<void> _finishWithResult(
    AiResult result, {
    required String conversationId,
    required bool fallbackError,
    required String? errorMessage,
  }) async {
    final repo = ref.read(aiChatRepositoryProvider);
    final assistantMessage = AiMessage(
      id: AiChatRepository.newId('a'),
      conversationId: conversationId,
      role: AiMessageRole.assistant,
      text: result.reply,
      status: AiMessageStatus.sent,
      createdAt: DateTime.now(),
      metaJson: jsonEncode(result.metaToJson()),
    );
    await repo.addMessage(assistantMessage);
    await repo.touchConversation(conversationId);
    final latest = state.valueOrNull;
    if (latest == null) return;
    state = AsyncValue.data(
      latest.copyWith(
        messages: [...latest.messages, assistantMessage],
        loading: false,
        streamingText: null,
        error: errorMessage,
        usedLocalFallback: fallbackError,
        suggestions: result.suggestions,
        possibleDiseases: result.possibleDiseases,
        medicationMarks: result.medicationMarks,
        applied: <String>{},
        cancelled: false,
      ),
    );
  }

  Future<void> _finishCancelled(String conversationId) async {
    final repo = ref.read(aiChatRepositoryProvider);
    final assistantMessage = AiMessage(
      id: AiChatRepository.newId('a'),
      conversationId: conversationId,
      role: AiMessageRole.assistant,
      text: 'Генерация остановлена.',
      status: AiMessageStatus.cancelled,
      createdAt: DateTime.now(),
    );
    await repo.addMessage(assistantMessage);
    await repo.touchConversation(conversationId);
    final latest = state.valueOrNull;
    if (latest == null) return;
    state = AsyncValue.data(
      latest.copyWith(
        messages: [...latest.messages, assistantMessage],
        loading: false,
        streamingText: null,
        error: null,
        usedLocalFallback: false,
        suggestions: const [],
        possibleDiseases: const [],
        medicationMarks: const [],
        applied: <String>{},
        cancelled: true,
      ),
    );
  }

  Future<void> _finishError({
    required String conversationId,
    required String message,
  }) async {
    final repo = ref.read(aiChatRepositoryProvider);
    final assistantMessage = AiMessage(
      id: AiChatRepository.newId('a'),
      conversationId: conversationId,
      role: AiMessageRole.assistant,
      text: 'Не удалось получить ответ AI: $message',
      status: AiMessageStatus.error,
      createdAt: DateTime.now(),
    );
    await repo.addMessage(assistantMessage);
    await repo.touchConversation(conversationId);
    final latest = state.valueOrNull;
    if (latest == null) return;
    state = AsyncValue.data(
      latest.copyWith(
        messages: [...latest.messages, assistantMessage],
        loading: false,
        streamingText: null,
        error: message,
        usedLocalFallback: false,
        suggestions: const [],
        possibleDiseases: const [],
        medicationMarks: const [],
        applied: <String>{},
        cancelled: false,
      ),
    );
  }
}
