import '../models/ai_models.dart';
import '../models/disease.dart';

class CatalogCandidates {
  final List<Disease> diseases;
  final List<Map<String, dynamic>> traumas;
  final List<Map<String, dynamic>> activities;

  const CatalogCandidates({
    required this.diseases,
    required this.traumas,
    required this.activities,
  });
}

class CatalogMatcher {
  static const _stopWords = {
    'сегодня',
    'вчера',
    'был',
    'была',
    'было',
    'были',
    'есть',
    'очень',
    'сильно',
    'немного',
    'также',
    'после',
    'перед',
    'меня',
    'мне',
    'что',
    'как',
    'это',
    'для',
    'или',
    'при',
    'без',
    'на',
    'в',
    'и',
    'с',
    'у',
    'по',
    'не',
    'я',
    'мы',
  };

  static List<String> tokenize(String text) {
    return text
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.length > 2 && !_stopWords.contains(word))
        .map(_stem)
        .where((word) => word.isNotEmpty)
        .toList();
  }

  static const _synonyms = {
    'пробе': 'бег',
    'бежа': 'бег',
    'бегу': 'бег',
    'бега': 'бег',
    'бегал': 'бег',
    'болит': 'боль',
    'боля': 'боль',
    'болел': 'боль',
    'спал': 'сон',
    'сплю': 'сон',
    'спит': 'сон',
    'гулял': 'прогул',
    'гуляю': 'прогул',
    'воды': 'вода',
    'вод': 'вода',
    'попил': 'пить',
  };

  static String _stem(String word) {
    final stem = word.length <= 4 ? word : word.substring(0, 5);
    return _synonyms[stem] ?? stem;
  }

  static double _score(String query, String name) {
    final normalizedQuery = query
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final normalizedName = name
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalizedQuery.isEmpty || normalizedName.isEmpty) return 0;

    var score = 0.0;
    if (normalizedQuery.contains(normalizedName)) score += 14;
    if (normalizedName.contains(normalizedQuery)) score += 8;

    final queryTokens = tokenize(normalizedQuery);
    final nameTokens = tokenize(normalizedName);
    for (final q in queryTokens) {
      for (final n in nameTokens) {
        if (q == n) {
          score += 4;
        } else if (q.length >= 4 && n.length >= 4 && (q.contains(n) || n.contains(q))) {
          score += 1.5;
        }
      }
    }

    // Чем короче название, тем оно точнее при частичном совпадении.
    if (score > 0) score += 2 / (normalizedName.length + 2);
    return score;
  }

  static CatalogCandidates find({
    required String text,
    required List<Disease> diseases,
    required List<Map<String, dynamic>> traumas,
    required List<Map<String, dynamic>> activities,
    int diseaseLimit = 28,
  }) {
    final rankedDiseases = diseases
        .map((d) => (item: d, score: _score(text, d.name)))
        .where((e) => e.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final rankedTraumas = traumas
        .map((t) => (item: t, score: _score(text, t['name'] as String)))
        .where((e) => e.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final rankedActivities = activities
        .map((a) => (item: a, score: _score(text, a['name'] as String)))
        .where((e) => e.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return CatalogCandidates(
      diseases: rankedDiseases.take(diseaseLimit).map((e) => e.item).toList(),
      traumas: rankedTraumas.map((e) => e.item).toList(),
      activities: rankedActivities.map((e) => e.item).toList(),
    );
  }

  static List<AiSuggestion> localSuggestions({
    required String text,
    required List<Disease> diseases,
    required List<Map<String, dynamic>> traumas,
    required List<Map<String, dynamic>> activities,
  }) {
    final candidates = find(
      text: text,
      diseases: diseases,
      traumas: traumas,
      activities: activities,
    );

    final suggestions = <AiSuggestion>[];
    final lower = text.toLowerCase();

    for (final activity in candidates.activities.take(3)) {
      final name = activity['name'] as String;
      suggestions.add(
        AiSuggestion(
          type: AiSuggestionType.activity,
          id: activity['id'].toString(),
          name: name,
          param: _activityFrequency(lower, name),
          confidence: 0.55,
          reason: 'Найдено по словам в вашей записи',
          isLocal: true,
        ),
      );
    }

    for (final trauma in candidates.traumas.take(2)) {
      final name = trauma['name'] as String;
      suggestions.add(
        AiSuggestion(
          type: AiSuggestionType.trauma,
          id: trauma['id'].toString(),
          name: name,
          param: (trauma['scale_type'] as int? ?? 0) == 0 ? 1 : 3,
          confidence: 0.5,
          reason: 'Похоже на симптом из справочника',
          isLocal: true,
        ),
      );
    }

    if (lower.contains('диагноз') || lower.contains('диагностировали')) {
      for (final disease in candidates.diseases.take(2)) {
        suggestions.add(
          AiSuggestion(
            type: AiSuggestionType.disease,
            id: disease.id,
            name: disease.name,
            param: 1,
            confidence: 0.4,
            reason: 'Совпадение с названием болезни. Проверьте вручную',
            isLocal: true,
          ),
        );
      }
    }

    return suggestions;
  }

  static double _activityFrequency(String text, String name) {
    final match = RegExp(r'(\d+)\s*(раз|раза)').firstMatch(text);
    if (match != null) {
      final value = int.tryParse(match.group(1) ?? '');
      if (value != null) return value.clamp(1, 7).toDouble();
    }
    return 3;
  }
}
