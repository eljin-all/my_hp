import 'package:project_hp/features/ai/domain/entities/ai_context.dart';
import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/services/ai_context_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_prompt_builder.dart';
import 'package:project_hp/features/ai/domain/services/ai_response_validator.dart';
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
  })  : _contextBuilder = contextBuilder,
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
    void Function(String cumulativeText)? onDelta,
  }) async {
    final systemPrompt = _prompts.buildSystemPrompt(context);
    final request = AiChatRequest(
      messages: [
        AiRequestMessage(role: 'system', content: systemPrompt),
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

  AiResult localFallback({required AiContext context}) {
    final candidates = context.candidates;
    final suggestions = CatalogMatcher.localSuggestions(
      text: context.userText,
      diseases: candidates.diseases,
      traumas: candidates.traumas,
      activities: candidates.activities,
    );
    final marks = _localMedicationMarks(context);
    if (suggestions.isEmpty && marks.isEmpty) {
      return AiResult(
        reply: 'Пока не нашёл подходящих записей в справочнике. '
            'Попробуй описать подробнее или добавь запись вручную.',
        isLocal: true,
        promptVersion: AiPromptBuilder.version,
      );
    }
    final reply = suggestions.isEmpty
        ? 'AI сейчас недоступен, но можно отметить приём лекарства из вашего курса.'
        : 'AI сейчас недоступен, но по справочнику нашлось вот это. '
            'Проверь и добавь только то, что подходит.';
    return AiResult(
      reply: reply,
      suggestions: suggestions,
      medicationMarks: marks,
      isLocal: true,
      promptVersion: AiPromptBuilder.version,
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
