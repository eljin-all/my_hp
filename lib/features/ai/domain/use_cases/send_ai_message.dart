import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/services/ai_clarifying_heuristics.dart';
import 'package:project_hp/features/ai/domain/services/ai_context_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_prompt_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_response_validator.dart';
import 'package:project_hp/features/catalog/domain/entities/catalog_candidates.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_matcher.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/health_state.dart';
import 'package:project_hp/features/medications/domain/entities/medication_course.dart';

/// Use case одного AI-запроса: контекст → промпт → транспорт → валидация.
/// Локальный офлайн-фолбэк живёт рядом и использует те же кандидаты каталога.
class SendAiMessage {
  SendAiMessage({
    required AiContextBuilder contextBuilder,
    required AiResponseValidator validator,
    required AiPromptBuilder prompts,
  }) : _contextBuilder = contextBuilder,
       _validator = validator,
       _prompts = prompts;

  final AiContextBuilder _contextBuilder;
  final AiResponseValidator _validator;
  final AiPromptBuilder _prompts;

  Future<AiContext> buildContext({
    required String text,
    required HealthState health,
    required List<DiaryEntry> diary,
    List<MedicationCourse> medicationCourses = const [],
  }) {
    return _contextBuilder.build(
      text: text,
      health: health,
      diary: diary,
      medicationCourses: medicationCourses,
    );
  }

  Future<AiResult> execute({
    required AiContext context,
    required AiClient client,
    required AiCancellationToken cancellation,
    AiResponseMode mode = AiResponseMode.brief,
    List<AiRequestMessage> history = const [],
    void Function(String cumulativeText)? onDelta,
  }) async {
    final systemPrompt = _prompts.buildSystemPrompt(context, mode: mode);
    final request = AiChatRequest(
      messages: [
        AiRequestMessage(role: 'system', content: systemPrompt),
        for (final message in history)
          if ((message.role == 'user' || message.role == 'assistant') &&
              message.content.trim().isNotEmpty)
            AiRequestMessage(
              role: message.role,
              content: message.content.trim(),
            ),
        AiRequestMessage(role: 'user', content: context.userText.trim()),
      ],
    );
    final started = DateTime.now();
    final content = await client.complete(
      request,
      cancellation: cancellation,
      onDelta: onDelta,
    );
    final latencyMs = DateTime.now().difference(started).inMilliseconds;
    return _validator.validate(
      content: content,
      context: context,
      model: client.modelLabel,
      promptVersion: AiPromptBuilder.version,
      latencyMs: latencyMs,
    );
  }

  AiResult localFallback({
    required AiContext context,
    AiResponseMode mode = AiResponseMode.brief,
    List<String> previousAssistantTexts = const [],
  }) {
    final candidates = context.candidates;
    final suggestions = CatalogMatcher.localSuggestions(
      text: context.userText,
      diseases: candidates.diseases,
      traumas: candidates.traumas,
      activities: candidates.activities,
    ).map(_toAiSuggestion).toList();
    final marks = _localMedicationMarks(context);
    final question = AiClarifyingHeuristics.questionFor(
      text: context.userText,
      previousAssistantTexts: previousAssistantTexts,
    );
    final hasRecords = suggestions.isNotEmpty || marks.isNotEmpty;
    if (!hasRecords && marks.isEmpty && question == null) {
      return AiResult(
        reply: mode == AiResponseMode.recordsOnly
            ? 'В справочнике пока ничего не нашлось.'
            : 'Пока не нашёл подходящих записей в справочнике. '
                  'Попробуй описать подробнее или добавь запись вручную.',
        isLocal: true,
        promptVersion: AiPromptBuilder.version,
      );
    }
    String reply;
    if (mode == AiResponseMode.recordsOnly) {
      reply = hasRecords ? '' : 'Уточню детали, чтобы подобрать записи.';
    } else if (!hasRecords) {
      reply = mode == AiResponseMode.detailed
          ? 'AI сейчас недоступен. Чтобы точнее подобрать записи из '
                'справочника, уточните, пожалуйста, детали.'
          : 'Уточню пару деталей, чтобы подобрать записи.';
    } else if (suggestions.isEmpty) {
      reply = mode == AiResponseMode.detailed
          ? 'AI сейчас недоступен, но можно отметить приём лекарства из '
                'вашего активного курса. Это не назначение лечения.'
          : 'AI сейчас недоступен, но можно отметить приём лекарства из вашего курса.';
    } else {
      reply = mode == AiResponseMode.detailed
          ? 'AI сейчас недоступен, но локальный поиск по справочнику нашёл '
                'подходящие записи. Проверьте и добавьте только то, что подходит; '
                'это не диагноз.'
          : 'AI сейчас недоступен, но по справочнику нашлось вот это. '
                'Проверь и добавь только то, что подходит.';
    }
    return AiResult(
      reply: reply,
      suggestions: suggestions,
      medicationMarks: marks,
      clarifyingQuestion: question ?? '',
      isLocal: true,
      promptVersion: AiPromptBuilder.version,
    );
  }

  static AiSuggestion _toAiSuggestion(CatalogLocalSuggestion source) {
    return AiSuggestion(
      type: switch (source.type) {
        CatalogLocalSuggestionType.activity => AiSuggestionType.activity,
        CatalogLocalSuggestionType.trauma => AiSuggestionType.trauma,
        CatalogLocalSuggestionType.disease => AiSuggestionType.disease,
      },
      id: source.id,
      name: source.name,
      param: source.param,
      confidence: source.confidence,
      reason: source.reason,
      isLocal: true,
      hpEffect: source.hpEffect,
    );
  }

  List<AiMedicationMark> _localMedicationMarks(AiContext context) {
    final lower = context.userText.toLowerCase().replaceAll('ё', 'е');
    final marks = <AiMedicationMark>[];
    for (final course in context.medicationCourses) {
      final name = course.name.toLowerCase().replaceAll('ё', 'е').trim();
      if (name.length < 3 || !lower.contains(name)) continue;
      marks.add(
        AiMedicationMark(
          courseId: course.id,
          courseName: course.name,
          dosage: course.dosage,
          minutes: course.times.length == 1 ? course.times.first : null,
          reason: 'Упомянуто в вашей записи',
        ),
      );
      if (marks.length >= 3) break;
    }
    return marks;
  }
}
