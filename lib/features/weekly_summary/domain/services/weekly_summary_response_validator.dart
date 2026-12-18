import 'package:project_hp/features/ai/domain/entities/ai_exception.dart';
import 'package:project_hp/features/ai/domain/services/ai_json_extractor.dart';
import 'package:project_hp/features/weekly_summary/domain/entities/weekly_summary.dart';

class WeeklySummaryResponseValidator {
  static const int maxHighlights = 4;
  static const int maxPlanItems = 5;

  static WeeklySummaryResult parse({
    required String content,
    required WeeklySummaryInput input,
  }) {
    final json = AiJsonExtractor.extractObject(content);
    final titleRaw = AiJsonExtractor.collapseAndClip(
      _string(json['title']),
      80,
    );
    final summaryRaw = AiJsonExtractor.collapseAndClip(
      _string(json['summary']),
      1000,
    );
    if (summaryRaw.isEmpty) {
      throw const AiException(
        AiErrorType.badResponse,
        'AI вернул пустую сводку.',
      );
    }
    final highlights = <String>[];
    final rawHighlights = json['highlights'];
    if (rawHighlights is List) {
      for (final item in rawHighlights) {
        if (item is! String) continue;
        final cleaned = item.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (cleaned.isEmpty) continue;
        if (highlights.any((h) => h.toLowerCase() == cleaned.toLowerCase())) {
          continue;
        }
        highlights.add(_clip(cleaned, 180));
        if (highlights.length >= maxHighlights) break;
      }
    }
    final plan = <WeeklyPlanSuggestion>[];
    final seenTitles = <String>{};
    final rawPlan = json['plan'];
    if (rawPlan is List) {
      for (final raw in rawPlan) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final title = _string(
          item['title'],
        ).replaceAll(RegExp(r'\s+'), ' ').trim();
        if (title.isEmpty) continue;
        final key = title.toLowerCase();
        if (!seenTitles.add(key)) continue;
        final targetRaw = item['target_days'];
        final target = targetRaw is num
            ? targetRaw.toInt()
            : int.tryParse(targetRaw?.toString() ?? '') ?? 3;
        plan.add(
          WeeklyPlanSuggestion(
            title: _clip(title, 60),
            iconKey: _iconFor(title),
            targetDays: target.clamp(1, 7).toInt(),
          ),
        );
        if (plan.length >= maxPlanItems) break;
      }
    }
    if (plan.isEmpty) {
      final firstActivity = input.activities.isEmpty
          ? null
          : input.activities.first.activity.name;
      plan.addAll(defaultWeeklyPlan(activityName: firstActivity));
    }
    return WeeklySummaryResult(
      title: titleRaw.isEmpty ? 'Итоги недели' : titleRaw,
      text: summaryRaw,
      highlights: highlights,
      plan: plan,
      usedAi: true,
      aiStatus: WeeklySummaryAiStatus.used,
      generatedAt: input.generatedAt,
    );
  }

  static String _iconFor(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('спат') || lower.contains('сон')) return 'sleep';
    if (lower.contains('гул') ||
        lower.contains('шаг') ||
        lower.contains('прогул')) {
      return 'walk';
    }
    if (lower.contains('вод')) return 'water';
    if (lower.contains('бег') ||
        lower.contains('активн') ||
        lower.contains('спорт') ||
        lower.contains('заряд')) {
      return 'activity';
    }
    return 'check';
  }

  static String _string(dynamic value) => AiJsonExtractor.asString(value);

  static String _clip(String value, int maxLength) =>
      AiJsonExtractor.clip(value, maxLength);
}
