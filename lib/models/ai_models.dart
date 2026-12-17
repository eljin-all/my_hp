enum AiSuggestionType { activity, trauma, disease }

class AiSuggestion {
  final AiSuggestionType type;
  final String id;
  final String name;
  final double param;
  final double confidence;
  final String reason;
  final bool isLocal;
  final bool isPossible;

  const AiSuggestion({
    required this.type,
    required this.id,
    required this.name,
    required this.param,
    required this.confidence,
    required this.reason,
    this.isLocal = false,
    this.isPossible = false,
  });

  String get typeLabel {
    switch (type) {
      case AiSuggestionType.activity:
        return 'Активность';
      case AiSuggestionType.trauma:
        return 'Симптом / травма';
      case AiSuggestionType.disease:
        return 'Болезнь';
    }
  }

  String get paramLabel {
    switch (type) {
      case AiSuggestionType.activity:
        return '${param.toInt()} раз в неделю';
      case AiSuggestionType.trauma:
        return 'интенсивность ${param.toInt()}';
      case AiSuggestionType.disease:
        return 'степень ${param.toInt()}';
    }
  }
}

class AiResult {
  final String reply;
  final String summary;
  final List<AiSuggestion> suggestions;
  final List<AiSuggestion> possibleDiseases;
  final List<String> unmatched;
  final bool isLocal;

  const AiResult({
    required this.reply,
    this.summary = '',
    this.suggestions = const [],
    this.possibleDiseases = const [],
    this.unmatched = const [],
    this.isLocal = false,
  });
}
