import 'package:project_hp/features/ai/domain/entities/ai_client.dart';
import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_composer.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_prompt_builder.dart';
import 'package:project_hp/features/weekly_summary/domain/services/weekly_summary_response_validator.dart';

class GenerateWeeklySummary {
  GenerateWeeklySummary({required WeeklySummaryPromptBuilder prompts})
      : _prompts = prompts;

  final WeeklySummaryPromptBuilder _prompts;

  Future<WeeklySummaryResult> execute({
    required WeeklySummaryInput input,
    required AiClient client,
    AiCancellationToken? cancellation,
  }) async {
    if (!input.hasAnyData) {
      return WeeklySummaryComposer.local(input);
    }
    bool configured = false;
    try {
      configured = await client.isConfigured();
    } catch (_) {
      configured = false;
    }
    if (!configured) return WeeklySummaryComposer.local(input);
    try {
      final request = AiChatRequest(
        messages: [
          AiRequestMessage(
            role: 'system',
            content: _prompts.buildSystemPrompt(),
          ),
          AiRequestMessage(
            role: 'user',
            content: _prompts.buildUserMessage(input),
          ),
        ],
        temperature: 0.3,
        maxTokens: 1000,
        jsonMode: true,
      );
      final content =
          await client.complete(request, cancellation: cancellation);
      cancellation?.throwIfCancelled();
      return WeeklySummaryResponseValidator.parse(
        content: content,
        input: input,
      );
    } on AiException catch (error) {
      if (error.type == AiErrorType.cancelled) rethrow;
      return WeeklySummaryComposer.local(
        input,
        aiStatus: WeeklySummaryAiStatus.fallback,
      );
    } catch (_) {
      return WeeklySummaryComposer.local(
        input,
        aiStatus: WeeklySummaryAiStatus.fallback,
      );
    }
  }
}
