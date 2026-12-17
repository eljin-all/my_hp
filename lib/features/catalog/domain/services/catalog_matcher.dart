import 'package:project_hp/features/ai/domain/entities/ai_models.dart';
import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';
import 'package:project_hp/features/hp/domain/services/hp_service.dart';

class CatalogCandidates {
  final List<Disease> diseases;
  final List<Trauma> traumas;
  final List<Activity> activities;

  const CatalogCandidates({
    required this.diseases,
    required this.traumas,
    required this.activities,
  });

  static const empty = CatalogCandidates(
    diseases: [],
    traumas: [],
    activities: [],
  );
}

class _PreparedName {
  final String normalized;
  final List<String> tokens;

  const _PreparedName(this.normalized, this.tokens);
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

  static final Map<String, _PreparedName> _nameCache = {};

  static String _normalize(String text) {
    return text
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^а-яa-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static _PreparedName _prepareName(String name) {
    return _nameCache.putIfAbsent(name, () {
      final normalized = _normalize(name);
      return _PreparedName(normalized, tokenize(normalized));
    });
  }

  static double _scorePrepared(
    String query,
    List<String> queryTokens,
    _PreparedName name,
  ) {
    if (query.isEmpty || name.normalized.isEmpty) return 0;

    var score = 0.0;
    if (query.contains(name.normalized)) score += 14;
    if (name.normalized.contains(query)) score += 8;

    for (final q in queryTokens) {
      for (final n in name.tokens) {
        if (q == n) {
          score += 4;
        } else if (q.length >= 4 &&
            n.length >= 4 &&
            (q.contains(n) || n.contains(q))) {
          score += 1.5;
        }
      }
    }

    // Чем короче название, тем оно точнее при частичном совпадении.
    if (score > 0) score += 2 / (name.normalized.length + 2);
    return score;
  }

  static CatalogCandidates find({
    required String text,
    required List<Disease> diseases,
    required List<Trauma> traumas,
    required List<Activity> activities,
    int diseaseLimit = 28,
  }) {
    final normalizedQuery = _normalize(text);
    final queryTokens = tokenize(normalizedQuery);

    double scoreFor(String name) {
      return _scorePrepared(normalizedQuery, queryTokens, _prepareName(name));
    }

    final rankedDiseases = diseases
        .map((d) => (item: d, score: scoreFor(d.name)))
        .where((e) => e.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final rankedTraumas = traumas
        .map((t) => (item: t, score: scoreFor(t.name)))
        .where((e) => e.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final rankedActivities = activities
        .map((a) => (item: a, score: scoreFor(a.name)))
        .where((e) => e.score > 0)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return CatalogCandidates(
      diseases: rankedDiseases.take(diseaseLimit).map((e) => e.item).toList(),
      traumas: rankedTraumas.map((e) => e.item).toList(),
      activities: rankedActivities.map((e) => e.item).toList(),
    );
  }

  /// Находит болезнь из каталога по коду МКБ-10 или названию.
  static Disease? resolveDisease({
    required String code,
    required String name,
    required List<Disease> diseases,
  }) {
    final rawCode = code.trim().toUpperCase().replaceAll(' ', '');
    if (rawCode.isNotEmpty) {
      for (final disease in diseases) {
        if (disease.id.toUpperCase() == rawCode) return disease;
      }
      for (final disease in diseases) {
        if (_baseCode(disease.id) == rawCode) return disease;
      }
    }

    final query = _normalize(name);
    if (query.isEmpty) return null;

    for (final disease in diseases) {
      if (_normalize(disease.name) == query) return disease;
    }

    final queryTokens = tokenize(query);
    Disease? best;
    var bestScore = 0.0;
    for (final disease in diseases) {
      final score =
          _scorePrepared(query, queryTokens, _prepareName(disease.name));
      if (score > bestScore) {
        bestScore = score;
        best = disease;
      }
    }
    // Одиночное совпадение токена даёт ~4 балла — этого мало,
    // чтобы не привязать гипотезу к случайной болезни.
    return bestScore >= 6.0 ? best : null;
  }

  static String _baseCode(String id) {
    return id.replaceFirst(RegExp(r'_[fmFM]$'), '').toUpperCase();
  }

  static List<AiSuggestion> localSuggestions({
    required String text,
    required List<Disease> diseases,
    required List<Trauma> traumas,
    required List<Activity> activities,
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
      final param = _activityFrequency(lower, activity.name);
      suggestions.add(
        AiSuggestion(
          type: AiSuggestionType.activity,
          id: activity.id.toString(),
          name: activity.name,
          param: param,
          confidence: 0.55,
          reason: 'Найдено по словам в вашей записи',
          isLocal: true,
          hpEffect: HpService.calculateActivityEffect(activity, param).round(),
        ),
      );
    }

    for (final trauma in candidates.traumas.take(2)) {
      final param = trauma.scaleType == 0 ? 1.0 : 3.0;
      suggestions.add(
        AiSuggestion(
          type: AiSuggestionType.trauma,
          id: trauma.id.toString(),
          name: trauma.name,
          param: param,
          confidence: 0.5,
          reason: 'Похоже на симптом из справочника',
          isLocal: true,
          hpEffect: -HpService.calculateTraumaEffect(trauma, param).round(),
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
            hpEffect: -HpService.calculateDiseaseEffect(disease, 1).round(),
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
