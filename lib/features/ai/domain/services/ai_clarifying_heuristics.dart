import 'package:project_hp/features/ai/domain/services/safety_service.dart';

/// Локальные эвристики для уточняющих вопросов, когда AI недоступен.
class AiClarifyingHeuristics {
  static String? questionFor({
    required String text,
    List<String> previousAssistantTexts = const [],
  }) {
    if (SafetyService.hasEmergencySigns(text)) return null;
    final lower = text.toLowerCase().replaceAll('ё', 'е').trim();
    if (lower.isEmpty) return null;

    final hasDuration = RegExp(
      r'(\d+\s*(мин|час|дн|день|дня|дней|недел|месяц)|вчера|позавчера|давно|с утра|утром начал|неделю|месяц)',
    ).hasMatch(lower);

    String? question;
    final hasTemperature = RegExp(r'(температур|жар|лихорад)').hasMatch(lower);
    final hasTempNumber = RegExp(r'\b3[5-9]([.,]\d)?\b|\b4[0-2]([.,]\d)?\b')
        .hasMatch(lower);
    if (hasTemperature && !hasTempNumber) {
      question = 'Какая температура и как давно она держится?';
    }
    if (question == null &&
        RegExp(r'(болит|боль|боли)').hasMatch(lower) &&
        !hasDuration) {
      question = 'Сколько уже длится боль и где она локализуется?';
    }
    if (question == null &&
        RegExp(r'(кашел|насморк|горл|простуда)').hasMatch(lower) &&
        !hasDuration) {
      question = 'Как давно появились эти симптомы и есть ли температура?';
    }
    if (question == null &&
        RegExp(r'(тошн|рвот|головокруж|слабост|сып|зуд|бессонниц)')
            .hasMatch(lower) &&
        !hasDuration) {
      question = 'Как давно это началось и насколько сильно беспокоит?';
    }
    if (question == null) return null;
    final normalizedQuestion = question.toLowerCase();
    for (final previous in previousAssistantTexts) {
      if (previous.toLowerCase().contains(normalizedQuestion)) return null;
    }
    return question;
  }
}
